#!/usr/bin/env bash
# One-time setup of the GCP project the testnet runs in. Run it once, as the
# project's owner, in Cloud Shell (it has gcloud and python3):
#
#   git clone https://github.com/BQPCoin/testnet && cd testnet
#   setup/bootstrap.sh PROJECT_ID
#
# The project must exist and have billing enabled. Safe to re-run: every
# step checks first. It sets up, and nothing else:
# * the APIs: Compute Engine, IAP, IAM, IAM credentials, STS, Storage;
# * two service accounts:
#   * testnet-ops: what the workflows act as. Roles: Compute instance
#     admin (VMs, their metadata and disks), OS admin login and IAP tunnel
#     access (SSH to the VMs through IAP only), service account user on
#     testnet-node only, and object admin on the bucket only;
#   * testnet-node: what the VMs run as. No project role; object viewer on
#     the bucket, to fetch builds;
# * the bucket gs://PROJECT_ID-testnet (builds; uniform access, no public
#   access);
# * a dedicated VPC network, bqpcoin-testnet, with a subnet in each region
#   testnet.json uses. Its only ingress rules are this script's: TCP 19333
#   (the testnet's P2P port) from the five hosts only, and SSH only from
#   IAP's range 35.235.240.0/20. (Not the default network, whose
#   default-allow-ssh rule admits SSH from anywhere.) Two egress rules let
#   the hosts reach TCP 19333 on each other and nowhere else. The permanent
#   testnet (permanent/) is the same network to a node: a rehearsal that met
#   it would take over its chain, and no longer start from block 0;
# * a static external address per host (from testnet.json), so the seeds'
#   addresses are fixed before the nodes start, each in a different IPv4
#   /16 (the testnet allows one outbound peer per network group): an
#   address sharing a /16 with another is released and reserved again;
# * project-wide OS Login;
# * GitHub's OIDC as a workload identity provider, accepting only tokens of
#   this repository (by ID, so a rename or a same-named repository can't
#   use it) on its main branch, allowed to act as testnet-ops. No key is
#   created, stored or downloaded.
#
# It prints the four repository variables to set (GCP_PROJECT,
# GCP_WIF_PROVIDER, GCP_SA, GCP_BUCKET), and a command that sets them.
set -euo pipefail

project=${1:?usage: setup/bootstrap.sh PROJECT_ID}
repo=BQPCoin/testnet
repo_id=1505204822
owner_id=365094732
here=$(cd "$(dirname "$0")/.." && pwd)
config=$here/testnet.json
g() { gcloud --project "$project" --quiet "$@"; }
exists() { "$@" >/dev/null 2>&1; }
say() { printf '\n== %s\n' "$*"; }

number=$(gcloud projects describe "$project" --format='value(projectNumber)')
ops=testnet-ops@$project.iam.gserviceaccount.com
node=testnet-node@$project.iam.gserviceaccount.com
bucket=gs://$project-testnet

say "APIs"
g services enable compute.googleapis.com iap.googleapis.com iam.googleapis.com \
    iamcredentials.googleapis.com sts.googleapis.com storage.googleapis.com

say "service accounts"
for sa in testnet-ops testnet-node; do
    exists g iam service-accounts describe "$sa@$project.iam.gserviceaccount.com" \
        || g iam service-accounts create "$sa" --display-name "BQPCoin $sa"
done
for role in roles/compute.instanceAdmin.v1 roles/compute.osAdminLogin roles/iap.tunnelResourceAccessor; do
    g projects add-iam-policy-binding "$project" --member "serviceAccount:$ops" --role "$role" \
        --condition=None >/dev/null
done
g iam service-accounts add-iam-policy-binding "$node" --member "serviceAccount:$ops" \
    --role roles/iam.serviceAccountUser >/dev/null
# OS Login as a service account also needs acting as itself.
g iam service-accounts add-iam-policy-binding "$ops" --member "serviceAccount:$ops" \
    --role roles/iam.serviceAccountUser >/dev/null

say "bucket $bucket"
exists gcloud storage buckets describe "$bucket" \
    || gcloud storage buckets create "$bucket" --project "$project" --location US \
        --uniform-bucket-level-access --public-access-prevention
gcloud storage buckets add-iam-policy-binding "$bucket" --member "serviceAccount:$ops" \
    --role roles/storage.objectAdmin >/dev/null
gcloud storage buckets add-iam-policy-binding "$bucket" --member "serviceAccount:$node" \
    --role roles/storage.objectViewer >/dev/null

say "network: bqpcoin-testnet, its subnets and firewall rules"
exists g compute networks describe bqpcoin-testnet \
    || g compute networks create bqpcoin-testnet --subnet-mode custom
n=0
for region in $(python3 -c "import json,sys; d=json.load(open(sys.argv[1]))
zs=[v['zone'] for v in d['hosts'].values()] + [d['qualify']['zone']]
print(' '.join(dict.fromkeys(z.rsplit('-', 1)[0] for z in zs)))" "$config"); do
    n=$((n + 1))
    exists g compute networks subnets describe "bqpcoin-testnet-$region" --region "$region" \
        || g compute networks subnets create "bqpcoin-testnet-$region" --network bqpcoin-testnet \
            --region "$region" --range "10.20.$n.0/24"
done
exists g compute firewall-rules describe bqpcoin-testnet-iap-ssh \
    || g compute firewall-rules create bqpcoin-testnet-iap-ssh --network bqpcoin-testnet --direction INGRESS \
        --allow tcp:22 --source-ranges 35.235.240.0/20 --target-tags bqpcoin-test
others=$(g compute firewall-rules list --filter "network~/bqpcoin-testnet$ AND direction=INGRESS" \
    --format 'value(name)' | grep -vxE 'bqpcoin-testnet-(p2p|iap-ssh)' || true)
if [ -n "$others" ]; then
    echo "bootstrap: the bqpcoin-testnet network has other ingress rules: $others" >&2
    exit 1
fi

say "static addresses, one per host, in distinct /16s"
address() { g compute addresses describe "$1" --region "$2" --format='value(address)'; }
python3 -c "import json,sys; [print(h, z['zone']) for h, z in json.load(open(sys.argv[1]))['hosts'].items()]" "$config" > "$HOME/.bqpcoin-hosts"
declare -A taken
ranges=""
while read -r host zone <&3; do
    name=bqpcoin-test-$(echo "$host" | tr '[:upper:]' '[:lower:]') region=${zone%-*}
    for attempt in 1 2 3 4 5 6; do
        exists g compute addresses describe "$name" --region "$region" \
            || g compute addresses create "$name" --region "$region"
        ip=$(address "$name" "$region")
        net16=$(echo "$ip" | cut -d. -f1-2)
        if [ -z "${taken[$net16]:-}" ]; then
            taken[$net16]=$host
            ranges+=${ranges:+,}$ip/32
            echo "$host $ip"
            break
        fi
        [ "$attempt" = 6 ] && { echo "bootstrap: $host keeps getting an address in ${taken[$net16]}'s /16" >&2; exit 1; }
        echo "$host $ip shares ${taken[$net16]}'s /16: reserving another"
        g compute addresses delete "$name" --region "$region"
    done
done 3< "$HOME/.bqpcoin-hosts"
rm -f "$HOME/.bqpcoin-hosts"

say "firewall: TCP 19333 between the hosts only"
# rule NAME DIRECTION ACTION ARGS...: makes the rule, or brings an old one up
# to date (its direction and action can't change, and `update` refuses them).
rule() {
    local name=$1 direction=$2 action=$3
    shift 3
    if exists g compute firewall-rules describe "$name"; then
        g compute firewall-rules update "$name" --rules tcp:19333 --target-tags bqpcoin-test "$@"
    else
        g compute firewall-rules create "$name" --network bqpcoin-testnet --direction "$direction" \
            --action "$action" --rules tcp:19333 --target-tags bqpcoin-test "$@"
    fi
}
rule bqpcoin-testnet-p2p INGRESS ALLOW --source-ranges "$ranges"
rule bqpcoin-testnet-p2p-out EGRESS ALLOW --destination-ranges "$ranges" --priority 900
rule bqpcoin-testnet-p2p-out-else EGRESS DENY --destination-ranges 0.0.0.0/0 --priority 1000

say "OS Login"
g compute project-info add-metadata --metadata enable-oslogin=TRUE

say "GitHub workload identity"
exists g iam workload-identity-pools describe github --location global \
    || g iam workload-identity-pools create github --location global --display-name "GitHub Actions"
exists g iam workload-identity-pools providers describe bqpcoin-testnet --location global --workload-identity-pool github \
    || g iam workload-identity-pools providers create-oidc bqpcoin-testnet --location global \
        --workload-identity-pool github --issuer-uri https://token.actions.githubusercontent.com \
        --attribute-mapping "google.subject=assertion.sub,attribute.repository_id=assertion.repository_id,attribute.ref=assertion.ref" \
        --attribute-condition "assertion.repository_id == '$repo_id' && assertion.repository_owner_id == '$owner_id' && assertion.ref == 'refs/heads/main'"
g iam service-accounts add-iam-policy-binding "$ops" --role roles/iam.workloadIdentityUser \
    --member "principalSet://iam.googleapis.com/projects/$number/locations/global/workloadIdentityPools/github/attribute.repository_id/$repo_id" >/dev/null

provider=projects/$number/locations/global/workloadIdentityPools/github/providers/bqpcoin-testnet
say "done: set these repository variables on $repo (Settings → Secrets and variables → Actions → Variables)"
cat <<VARS
GCP_PROJECT=$project
GCP_WIF_PROVIDER=$provider
GCP_SA=$ops
GCP_BUCKET=$bucket

Or, with the GitHub CLI:
  gh variable set GCP_PROJECT --repo $repo --body $project
  gh variable set GCP_WIF_PROVIDER --repo $repo --body $provider
  gh variable set GCP_SA --repo $repo --body $ops
  gh variable set GCP_BUCKET --repo $repo --body $bucket
VARS
