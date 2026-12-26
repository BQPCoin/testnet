#!/usr/bin/env bash
# teardown's Delete step: deletes the five hosts and a leftover
# qualification VM, each in its configured zone, then checks that the
# project has no bqpcoin- VM left.
#
# A lookup that fails is tried again, twice, and is then an error: never
# taken for "already deleted" (one was once, and a VM kept running). What
# goes wrong with one VM doesn't keep the others from being deleted, but the
# step then fails and names it. RETRY_SECONDS overrides the wait (tests).
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
. "$here/ops/lib.sh"
# vms ARGS...: the names of the VMs an `instances list` with ARGS finds.
vms() {
    local out attempt
    for attempt in 1 2 3; do
        [ "$attempt" = 1 ] || sleep "${RETRY_SECONDS:-15}"
        if out=$(gcloud compute instances list --project "$GCP_PROJECT" "$@" --format 'value(name)'); then
            echo "$out"
            return 0
        fi
    done
    return 1
}
failed=""
for h in $(hosts) Q; do
    name=$(vmname "$h") z=$(zone "$h")
    if ! found=$(vms --zones "$z" --filter "name=$name"); then
        echo "teardown: couldn't look up $name" >&2
        failed+=" $name"
    elif [ -z "$found" ]; then
        echo "$name: not there"
    elif gcloud compute instances delete "$name" --project "$GCP_PROJECT" --zone "$z" --quiet; then
        echo "$name: deleted"
    else
        echo "teardown: couldn't delete $name" >&2
        failed+=" $name"
    fi
done
left=$(vms --filter "name~^bqpcoin-") || { echo "teardown: couldn't check what is left" >&2; exit 1; }
if [ -n "$failed$left" ]; then
    echo "teardown: run it again: a VM costs money while it runs. Failed:${failed:- none}. Still there: ${left:-none}" >&2
    exit 1
fi
echo "no testnet VM left"
