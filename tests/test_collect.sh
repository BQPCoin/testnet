#!/usr/bin/env bash
# ops/collect-check.sh, collect's precondition, with a stub host reader:
# every host must run the commit and have the same valid rehearsal ID, or
# collection stops before any archive is copied.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
echo "collect precondition"
c=1111111111111111111111111111111111111111
mkdir -p "$tmp/hosts"
# A stub reach HOST CMD: runs CMD (`set -e; cat READY; cat REHEARSAL`)
# against the host's files in $tmp/hosts/HOST/.
cat > "$tmp/reach" <<STUB
#!/bin/bash
d="$tmp/hosts/\$1"
bash -c "set -e; cat '\$d/READY'; cat '\$d/REHEARSAL'"
STUB
chmod +x "$tmp/reach"
host() { mkdir -p "$tmp/hosts/$1"; echo "$2" > "$tmp/hosts/$1/READY"; rm -f "$tmp/hosts/$1/REHEARSAL"; [ -z "${3:-}" ] || echo "$3" > "$tmp/hosts/$1/REHEARSAL"; }
cc() { AS_ROOT="$tmp/reach" "$root/ops/collect-check.sh" "$c" "$1"; }
host A $c 123; host B $c 123
check "every host on the commit, one rehearsal" cc A,B
contains "  ...and it is printed" "$(cc A,B)" 123
host A $c; host B $c 123
refuses "the first host without a rehearsal ID" cc A,B
host A $c 123; host B $c
refuses "a later host without a rehearsal ID" cc A,B
host A $c; host B $c
refuses "no host with a rehearsal ID" cc A,B
host A $c 123; host B $c 124
refuses "two rehearsals" cc A,B
host A $c 123; host B 2222222222222222222222222222222222222222 123
refuses "another build" cc A,B
host A $c 'bad id!'; host B $c 'bad id!'
refuses "a malformed rehearsal ID" cc A,B
finish
