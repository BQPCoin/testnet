#!/usr/bin/env bash
# collect's precondition, before any archive is copied:
#
#   ops/collect-check.sh COMMIT HOSTS
#
# Every host must run build COMMIT and have a rehearsal ID (deploy's):
# read with `set -e` on the VM, so a missing file is a failed read, not an
# empty value; nonempty, well formed; and the same on every host. Prints
# that ID. AS_ROOT overrides how a host is reached (tests).
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
. "$here/ops/lib.sh"
commit=$1 hosts=$2
reach=${AS_ROOT:-as_root}
fail() { echo "collect: $*" >&2; exit 1; }
rehearsal=
for h in $(expand "$hosts"); do
    if ! out=$("$reach" "$h" 'set -e; cat /opt/bqpcoin/READY; cat /var/lib/bqpcoin-evidence/REHEARSAL'); then
        fail "$h: couldn't read its build and rehearsal ID (deploy it first)"
    fi
    built=$(sed -n 1p <<<"$out")
    r=$(sed -n 2p <<<"$out")
    [ "$built" = "$commit" ] || fail "$h runs build '$built', not $commit"
    [[ $r =~ ^[A-Za-z0-9-]+$ ]] || fail "$h has no valid rehearsal ID ('$r')"
    if [ -z "$rehearsal" ]; then
        rehearsal=$r
    elif [ "$r" != "$rehearsal" ]; then
        fail "$h is in rehearsal $r, not $rehearsal"
    fi
done
[ -n "$rehearsal" ] || fail "no host to collect from"
echo "$rehearsal"
