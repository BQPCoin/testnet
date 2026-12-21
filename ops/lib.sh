# Shared helpers for the workflows (sourced). Reads testnet.json; needs an
# authenticated gcloud and GCP_PROJECT set.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
config=$here/testnet.json
cfg() { python3 -c "import json,sys; d=json.load(open(sys.argv[1])); exec('v=d' + sys.argv[2]); print(v)" "$config" "$1"; }
hosts() { python3 -c "import json,sys; print(' '.join(json.load(open(sys.argv[1]))['hosts']))" "$config"; }
vm() { echo "bqpcoin-test-$(echo "$1" | tr '[:upper:]' '[:lower:]')"; }
# The VM of a host letter; Q is the qualification VM.
vmname() { if [ "$1" = Q ]; then echo bqpcoin-qualify; else vm "$1"; fi; }
zone() { if [ "$1" = Q ]; then cfg "['qualify']['zone']"; else cfg "['hosts']['$1']['zone']"; fi; }
region() { local z; z=$(zone "$1"); echo "${z%-*}"; }
# The host letters in a list like "A", "S,A,B,C" or "all".
expand() {
    if [ "$1" = all ]; then hosts; else echo "$1" | tr ',' ' '; fi
}
# The remote command that runs COMMAND: as the node's user ("bqpcoin")
# through /opt/bqpcoin/run-step, which refuses commands that print secrets
# and redacts secrets from the output before it leaves the VM; or as root
# ("root") with bash, for this repository's own commands only. COMMAND
# travels base64-encoded on standard input: `sudo -i` re-parses its
# arguments and leaves `$` unescaped, so a command passed as an argument
# would expand its variables too early.
remote() {
    local user=$1 cmd=$2 b64 shell=bash
    b64=$(printf '%s\n' "$cmd" | base64 -w0)
    [ "$user" = bqpcoin ] && shell=/opt/bqpcoin/run-step
    echo "echo $b64 | base64 -d | sudo -iu $user $shell"
}
# The job's SSH key, made once and quietly (gcloud would otherwise print
# ssh-keygen's fingerprint and art on the first connection).
ssh_key() {
    local key=$HOME/.ssh/google_compute_engine
    [ -f "$key" ] && return 0
    mkdir -p "$HOME/.ssh"
    ssh-keygen -q -t rsa -b 3072 -N '' -C bqpcoin-testnet-ops -f "$key"
}
# ssh_to HOST ARGS...: gcloud's own messages (OS Login certificates, the
# IAP tunnel's hints) are kept down with --verbosity=error and ssh -q, and
# whatever remains goes to standard error; the remote command's output is
# standard output.
ssh_to() {
    local h=$1
    shift
    ssh_key
    gcloud compute ssh "$(vmname "$h")" --project "$GCP_PROJECT" --zone "$(zone "$h")" --tunnel-through-iap \
        --quiet --verbosity=error --ssh-flag=-q \
        --ssh-flag=-oServerAliveInterval=30 --ssh-flag=-oStrictHostKeyChecking=no "$@"
}
# on HOST COMMAND: run COMMAND as the node's user (a login shell, so NODE,
# BQPCOIN_PASSPHRASE and PATH are set), over IAP.
on() { ssh_to "$1" --command "$(remote bqpcoin "$2")"; }
# as_root HOST COMMAND: the same, as root.
as_root() { ssh_to "$1" --command "$(remote root "$2")"; }
# The record directory name for this workflow run: run number, LABEL, run ID
# and attempt, so no two runs (or attempts) share one.
run_dir() { echo "$(printf '%05d' "$GITHUB_RUN_NUMBER")-$1-r$GITHUB_RUN_ID-a$GITHUB_RUN_ATTEMPT"; }
# run.json for a record: what produced it.
run_json() { # COMMIT REHEARSAL HOSTS
    python3 -c 'import json,os,sys,time; print(json.dumps({"workflow": os.environ["GITHUB_WORKFLOW"],
        "run_id": os.environ["GITHUB_RUN_ID"], "run_attempt": os.environ["GITHUB_RUN_ATTEMPT"],
        "testnet_commit": os.environ["GITHUB_SHA"], "build_commit": sys.argv[1], "rehearsal": sys.argv[2],
        "hosts": sys.argv[3], "recorded_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())}, indent=2))' "$@"
}
# subnet ZONE: the testnet network's subnet in ZONE's region.
subnet() { echo "bqpcoin-testnet-${1%-*}"; }
