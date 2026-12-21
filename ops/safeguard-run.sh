#!/usr/bin/env bash
# The safeguard workflow's step: runs ops/safeguard.sh and records what it
# deleted on the evidence branch, also when it failed partway (a VM deleted
# and confirmed, then another's lookup failing): the record says the run
# was partial, and the failure is then passed on. An audit of a deletion is
# never lost to a later error. RECORD overrides the recorder (tests).
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
. "$here/ops/lib.sh"
set +e
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"$here/ops/safeguard.sh" > "$work/deleted.txt"
status=$?
set -e
cat "$work/deleted.txt"
if [ -s "$work/deleted.txt" ]; then
    mkdir -p "$work/rec"
    cp "$work/deleted.txt" "$work/rec/"
    if [ "$status" = 0 ]; then echo complete > "$work/rec/status"; else
        echo "partial: the safeguard failed (exit $status) after these deletions" > "$work/rec/status"
    fi
    run_json "" "" "$(cut -d' ' -f2 "$work/deleted.txt" | paste -sd' ' -)" > "$work/rec/run.json"
    "${RECORD:-$here/ops/record.sh}" "$work/rec" "safeguard/$(run_dir expired)" "safeguard: deleted VMs past their lease"
elif [ "$status" = 0 ]; then
    echo "nothing deleted"
fi
exit "$status"
