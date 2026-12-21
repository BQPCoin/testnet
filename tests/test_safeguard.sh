#!/usr/bin/env bash
# The safeguard: ops/expired.py's lease rule, and ops/safeguard.sh with a
# stub gcloud and guard: only the testnet's VMs; a lease renewed, or a VM
# replaced, between the listing and the deletion is kept; a busy testnet
# skips the hour; a failed check or lookup fails.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
echo "safeguard"
now=$(date +%s)
iso() { date -u -d "@$1" +%Y-%m-%dT%H:%M:%S+00:00; }
vmjson() { # NAME ZONE ID CREATED [LEASE]
    local labels='{}'
    [ -z "${5:-}" ] || labels="{\"bqpcoin-lease\": \"$5\"}"
    printf '{"name": "%s", "zone": "projects/p/zones/%s", "id": "%s", "creationTimestamp": "%s", "labels": %s}' \
        "$1" "$2" "$3" "$(iso "$4")" "$labels"
}

# The rule.
{
    echo "["
    vmjson bqpcoin-test-a us-east1-b 1 $((now - 100)) $((now - 1)); echo ","
    vmjson bqpcoin-test-b europe-west1-b 2 $((now - 100)) $((now + 3600)); echo ","
    vmjson bqpcoin-test-c asia-east1-a 3 $((now - 73 * 3600)); echo ","
    vmjson bqpcoin-test-d australia-southeast1-a 4 $((now - 71 * 3600)); echo ","
    vmjson bqpcoin-qualify us-central1-a 5 $((now - 3600)) soon; echo ","
    vmjson bqpcoin-test-z us-central1-a 6 $((now - 99 * 3600)); echo ","
    vmjson unrelated-vm us-central1-a 7 $((now - 99 * 3600))
    echo "]"
} > "$tmp/vms.json"
out=$("$root/ops/expired.py" --now "$now" --lease-hours 72 < "$tmp/vms.json")
contains "a lease that has run out: deleted (with its instance ID)" "$out" "bqpcoin-test-a us-east1-b 1"
lacks "a lease still running: kept" "$out" "bqpcoin-test-b"
contains "no lease, created 73 h ago: deleted" "$out" "bqpcoin-test-c asia-east1-a 3"
lacks "no lease, created 71 h ago: kept" "$out" "bqpcoin-test-d"
lacks "an invalid lease falls back to the creation time (1 h ago): kept" "$out" "bqpcoin-qualify"
lacks "a VM that isn't the testnet's: ignored" "$out" "unrelated-vm"
out=$("$root/ops/expired.py" --now "$now" --lease-hours 72 --names bqpcoin-test-a,bqpcoin-test-c < "$tmp/vms.json")
lacks "--names: a bqpcoin- VM outside the testnet's hosts is ignored" "$out" "bqpcoin-test-z"

# The workflow's script, with a stub gcloud whose answers change between
# the listing and the re-read, to stand in for a deploy renewing a lease or
# replacing a VM meanwhile.
mkdir -p "$tmp/bin" "$tmp/state"
cat > "$tmp/bin/gcloud" <<STUB
#!/bin/bash
args=" \$* "
case "\$args" in
  *" instances list "*"--format json"*) [ -z "\$LIST_FAILS" ] || exit 1; cat "$tmp/state/list.json";;
  *" instances describe "*) name=\$(echo "\$args" | sed -E 's/.* describe ([^ ]+) .*/\1/'); cat "$tmp/state/\$name.now";;
  *" instances delete "*) name=\$(echo "\$args" | sed -E 's/.* delete ([^ ]+) .*/\1/'); echo "\$name" >> "$tmp/state/deleted"; rm -f "$tmp/state/\$name.alive";;
  *" instances list "*"value(name)"*) name=\$(echo "\$args" | sed -E 's/.*name=([^ ]+).*/\1/'); [ -f "$tmp/state/\$name.alive" ] && echo "\$name"; exit 0;;
  *) exit 2;;
esac
STUB
chmod +x "$tmp/bin/gcloud"
printf '#!/bin/bash\nexit "${GUARD_EXIT:-0}"\n' > "$tmp/bin/guard"
chmod +x "$tmp/bin/guard"
expired_a=$(vmjson bqpcoin-test-a us-east1-b 1 $((now - 100)) $((now - 1)))
setup() { # the listing: A past its lease
    rm -f "$tmp/state/"*
    echo "[$expired_a]" > "$tmp/state/list.json"
    touch "$tmp/state/bqpcoin-test-a.alive"
}
sg() { GCP_PROJECT=p GUARD="$tmp/bin/guard" PATH="$tmp/bin:$PATH" "$root/ops/safeguard.sh"; }
setup; echo "$expired_a" > "$tmp/state/bqpcoin-test-a.now"
check "still past its lease: deleted" sg
contains "  ...A deleted" "$(cat "$tmp/state/deleted" 2>/dev/null)" bqpcoin-test-a
setup; vmjson bqpcoin-test-a us-east1-b 1 $((now - 100)) $((now + 72 * 3600)) > "$tmp/state/bqpcoin-test-a.now"
check "lease renewed between listing and deletion: runs" sg
[ ! -f "$tmp/state/deleted" ] && ok "  ...and the renewed VM is kept" || bad "  ...the renewed VM was deleted"
setup; vmjson bqpcoin-test-a us-east1-b 99 $((now - 10)) > "$tmp/state/bqpcoin-test-a.now"
check "replaced by a new instance between listing and deletion: runs" sg
[ ! -f "$tmp/state/deleted" ] && ok "  ...and the new instance is kept" || bad "  ...the new instance was deleted"
setup; echo "$expired_a" > "$tmp/state/bqpcoin-test-a.now"
GUARD_EXIT=1 check "another testnet run active: skips the hour" sg
[ ! -f "$tmp/state/deleted" ] && ok "  ...deleting nothing" || bad "  ...deleted while another run was active"
GUARD_EXIT=2 refuses "the guard couldn't check: fails" sg
setup; LIST_FAILS=1 refuses "a failed listing fails" sg
finish
