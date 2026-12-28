# Test helpers (sourced by tests/*.sh).
set -euo pipefail
# shellcheck disable=SC2034 # used by the tests that source this
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fails=0
ok() { printf '  ok: %s\n' "$*"; }
bad() { printf '  FAIL: %s\n' "$*"; fails=$((fails + 1)); }
# check DESCRIPTION COMMAND...: the command must succeed.
check() { local d=$1; shift; if "$@" >"$tmp/out" 2>&1; then ok "$d"; else bad "$d"; sed 's/^/    | /' "$tmp/out"; fi; }
# refuses DESCRIPTION COMMAND...: the command must fail.
refuses() { local d=$1; shift; if "$@" >"$tmp/out" 2>&1; then bad "$d (it succeeded)"; sed 's/^/    | /' "$tmp/out"; else ok "$d"; fi; }
# contains DESCRIPTION TEXT NEEDLE / lacks DESCRIPTION TEXT NEEDLE
contains() { if grep -qF -- "$3" <<<"$2"; then ok "$1"; else bad "$1: no '$3' in:"; sed 's/^/    | /' <<<"$2"; fi; }
lacks() { if grep -qF -- "$3" <<<"$2"; then bad "$1: '$3' found in:"; sed 's/^/    | /' <<<"$2"; else ok "$1"; fi; }
# state DIR: what is in it (names, modes, times, contents), to compare before and after.
state() { ls -lA --time-style=full-iso "$1"; find "$1" -type f -exec cksum {} +; }
finish() { if [ "$fails" = 0 ]; then echo "  all passed"; else echo "  $fails failed"; exit 1; fi; }
