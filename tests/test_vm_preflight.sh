#!/usr/bin/env bash
# test_vm.sh's own safety: without BQPCOIN_VM_TEST=1 it refuses; and when
# any path it could change already exists (here a sentinel in
# /var/lib/bqpcoin-evidence), it refuses and leaves it as it was. Same
# conditions as test_vm.sh: a disposable machine, as root.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
echo "test_vm.sh's preflight"
refuses "without BQPCOIN_VM_TEST=1: refused" env -u BQPCOIN_VM_TEST bash "$root/tests/test_vm.sh"
if [ "${BQPCOIN_VM_TEST:-}" != 1 ]; then echo "  (the rest needs BQPCOIN_VM_TEST=1)"; finish; exit; fi
if [ "$(id -u)" != 0 ]; then exec sudo -E bash "$0" "$@"; fi
d=/var/lib/bqpcoin-evidence
if [ -e "$d" ] || [ -L "$d" ]; then echo "  $d exists already: not touching it"; exit 1; fi
mkdir "$d"
echo keep > "$d/sentinel"
refuses "an existing data directory: refused" bash "$root/tests/test_vm.sh"
contains "  ...and its file survives" "$(cat "$d/sentinel" 2>/dev/null)" keep
rm -rf "$d"
ln -s /nonexistent /etc/profile.d/bqpcoin.sh
refuses "a dangling symlink in its way: refused" bash "$root/tests/test_vm.sh"
[ -L /etc/profile.d/bqpcoin.sh ] && ok "  ...and the symlink survives" || bad "  ...the symlink was removed"
rm -f /etc/profile.d/bqpcoin.sh
finish
