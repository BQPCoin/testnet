#!/usr/bin/env bash
# ops/expired.py: which VMs the hourly safeguard deletes.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
echo "safeguard (expired.py)"
now=1800000000
cat > "$tmp/vms.json" <<JSON
[
 {"name": "bqpcoin-test-a", "zone": "projects/p/zones/us-east1-b", "creationTimestamp": "2026-01-01T00:00:00-08:00", "labels": {"bqpcoin-lease": "$((now - 1))"}},
 {"name": "bqpcoin-test-b", "zone": "projects/p/zones/europe-west1-b", "creationTimestamp": "2026-01-01T00:00:00-08:00", "labels": {"bqpcoin-lease": "$((now + 3600))"}},
 {"name": "bqpcoin-test-c", "zone": "projects/p/zones/asia-east1-a", "creationTimestamp": "$(date -u -d @$((now - 73 * 3600)) +%Y-%m-%dT%H:%M:%S+00:00)"},
 {"name": "bqpcoin-test-d", "zone": "projects/p/zones/australia-southeast1-a", "creationTimestamp": "$(date -u -d @$((now - 71 * 3600)) +%Y-%m-%dT%H:%M:%S+00:00)"},
 {"name": "bqpcoin-qualify", "zone": "projects/p/zones/us-central1-a", "creationTimestamp": "$(date -u -d @$((now - 3600)) +%Y-%m-%dT%H:%M:%S+00:00)", "labels": {"bqpcoin-lease": "soon"}},
 {"name": "unrelated-vm", "zone": "projects/p/zones/us-central1-a", "creationTimestamp": "2020-01-01T00:00:00+00:00"}
]
JSON
out=$("$root/ops/expired.py" --now $now --lease-hours 72 < "$tmp/vms.json")
contains "a lease that has run out: deleted" "$out" "bqpcoin-test-a us-east1-b"
lacks "a lease still running: kept" "$out" "bqpcoin-test-b"
contains "no lease, created 73 h ago: deleted" "$out" "bqpcoin-test-c asia-east1-a"
lacks "no lease, created 71 h ago: kept" "$out" "bqpcoin-test-d"
lacks "an invalid lease falls back to the creation time (1 h ago): kept" "$out" "bqpcoin-qualify"
lacks "a VM that isn't the testnet's: ignored" "$out" "unrelated-vm"
finish
