#!/usr/bin/env bash
# Every offline test (no Google Cloud): tests/test_*.sh. test_vm.sh needs
# root (CI runs it with sudo).
set -uo pipefail
cd "$(dirname "$0")" || exit 1
status=0
for t in test_*.sh; do
    bash "$t" || status=1
done
[ $status = 0 ] && echo "ALL TESTS PASSED" || echo "TESTS FAILED"
exit $status
