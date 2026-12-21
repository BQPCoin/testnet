#!/usr/bin/env bash
# The safeguard workflow's work: delete the testnet's VMs past their lease.
#
# * Only the testnet's own VMs: the five hosts of testnet.json and
#   bqpcoin-qualify, each by name *and* its configured zone (a VM of the
#   same name in another zone is someone else's).
# * Coordinated: it skips this hour if any other testnet run is active
#   (ops/guard.sh exit 1), and fails if that can't be checked (exit 2); the
#   other workflows' guards refuse to start while it runs.
# * Each candidate is read again just before it is deleted: a VM whose
#   lease was renewed, or that was replaced by another instance of the same
#   name, since the listing is kept.
#
# Prints "deleted NAME ZONE" for each VM as soon as its deletion is
# confirmed (and records nothing itself; ops/safeguard-run.sh does, even
# after a failure). Fails if a lookup fails, a deletion fails, or a
# deleted VM is still there. GUARD overrides the guard (tests).
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
. "$here/ops/lib.sh"
rc=0
"${GUARD:-$here/ops/guard.sh}" >&2 || rc=$?
case $rc in
    0) ;;
    1) echo "safeguard: another testnet run is active; skipped this hour" >&2; exit 0;;
    *) echo "safeguard: couldn't check for other runs" >&2; exit 1;;
esac
allow=$( (for h in $(hosts) Q; do echo "$(vmname "$h")@$(zone "$h")"; done) | paste -sd, -)
hours=$(cfg "['lease_hours']")
list=$(gcloud compute instances list --project "$GCP_PROJECT" --filter "name~^bqpcoin-" --format json)
candidates=$("$here/ops/expired.py" --lease-hours "$hours" --allow "$allow" <<<"$list")
while read -r name zone id <&3; do
    [ -n "$name" ] || continue
    now=$(gcloud compute instances describe "$name" --project "$GCP_PROJECT" --zone "$zone" --format json)
    if ! "$here/ops/expired.py" --lease-hours "$hours" --recheck "$id" <<<"$now" >&2; then
        continue
    fi
    gcloud compute instances delete "$name" --project "$GCP_PROJECT" --zone "$zone" --quiet >&2
    left=$(gcloud compute instances list --project "$GCP_PROJECT" --zones "$zone" --filter "name=$name" --format 'value(name)')
    [ -z "$left" ] || { echo "safeguard: $name still exists after deleting it" >&2; exit 1; }
    echo "deleted $name $zone"
done 3<<<"$candidates"
