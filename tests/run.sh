#!/usr/bin/env bash
# Every offline test (no Google Cloud): tests/test_*.sh. test_vm.sh,
# test_node_vm.sh and the second half of test_vm_preflight.sh change the
# machine (a user, services, /opt, /var/lib, /etc) and need root: they run
# only on a disposable machine, with BQPCOIN_VM_TEST=1 (CI sets it), and
# refuse otherwise.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
status=0
for t in test_*.sh; do
    if [[ $t == test_vm.sh || $t == test_node_vm.sh ]] && [ "${BQPCOIN_VM_TEST:-}" != 1 ]; then
        echo "$t: skipped (it changes the machine; set BQPCOIN_VM_TEST=1 on a disposable one)"
        continue
    fi
    bash "$t" || status=1
done
[ $status = 0 ] && echo "ALL TESTS PASSED" || echo "TESTS FAILED"
exit $status
