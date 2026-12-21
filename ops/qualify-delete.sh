#!/usr/bin/env bash
# qualify's Delete step: deletes the qualification VM if it exists, then
# checks it is gone. Every lookup is a scoped `instances list` whose exit
# status is checked apart from its output: a failed lookup (credentials,
# the API) is an error, never taken for "no VM". Fails if a lookup fails,
# the deletion fails, or the VM remains: a VM left running costs money,
# and the run must say so.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
. "$here/ops/lib.sh"
z=$(zone Q)
# present: prints yes or no; fails if the lookup fails.
present() {
    local out
    if ! out=$(gcloud compute instances list --project "$GCP_PROJECT" --zones "$z" \
            --filter "name=bqpcoin-qualify" --format 'value(name)'); then
        echo "qualify: couldn't look up bqpcoin-qualify; it may still be running" >&2
        return 1
    fi
    if [ "$out" = bqpcoin-qualify ]; then echo yes; elif [ -z "$out" ]; then echo no; else
        echo "qualify: unexpected lookup result: $out" >&2
        return 1
    fi
}
before=$(present)
if [ "$before" = yes ]; then
    gcloud compute instances delete bqpcoin-qualify --project "$GCP_PROJECT" --zone "$z" --quiet
fi
after=$(present)
if [ "$after" != no ]; then
    echo "qualify: bqpcoin-qualify still exists: delete it by hand (it costs money while it runs)" >&2
    exit 1
fi
echo "bqpcoin-qualify $( [ "$before" = yes ] && echo deleted || echo "was already gone"), confirmed absent"
