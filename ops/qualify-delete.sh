#!/usr/bin/env bash
# qualify's Delete step: deletes the qualification VM if it exists, then
# checks it is gone. Fails if the deletion fails or the VM remains: a VM
# left running costs money, and the run must say so.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
. "$here/ops/lib.sh"
z=$(zone Q)
exists() { gcloud compute instances describe bqpcoin-qualify --project "$GCP_PROJECT" --zone "$z" >/dev/null 2>&1; }
if exists; then
    gcloud compute instances delete bqpcoin-qualify --project "$GCP_PROJECT" --zone "$z" --quiet
fi
if exists; then
    echo "qualify: bqpcoin-qualify still exists: delete it by hand (it costs money while it runs)" >&2
    exit 1
fi
echo "bqpcoin-qualify deleted"
