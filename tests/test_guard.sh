#!/usr/bin/env bash
# ops/guard.sh with a stub GitHub API: it passes only when every lookup
# answers and no other testnet run is active; a failed lookup (one or all)
# fails it (exit 2), another run active fails it (exit 1).
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
echo "guard.sh"
mkdir -p "$tmp/bin"
cat > "$tmp/bin/gh" <<'STUB'
#!/bin/bash
status=$(echo "$2" | sed -E 's/.*status=([a-z_]+).*/\1/')
case " $FAIL " in *" $status "*|*" all "*) echo "HTTP 502" >&2; exit 1;; esac
[ "$status" = in_progress ] || exit 0
echo "100 .github/workflows/run.yml in_progress https://x/100"
case "$SCENARIO" in
  other) echo "200 .github/workflows/qualify.yml in_progress https://x/200";;
  safeguard) echo "201 .github/workflows/safeguard.yml in_progress https://x/201";;
  unrelated) echo "300 .github/workflows/ci.yml in_progress https://x/300";;
esac
STUB
chmod +x "$tmp/bin/gh"
guard() { SCENARIO=$1 FAIL=${2:-} PATH="$tmp/bin:$PATH" GITHUB_RUN_ID=100 GITHUB_REPOSITORY=BQPCoin/testnet GH_TOKEN=x "$root/ops/guard.sh"; }
code() { set +e; guard "$@" >/dev/null 2>&1; echo $?; set -e; }
check "only itself active: passes" guard self
check "an unrelated workflow active: passes" guard unrelated
[ "$(code other)" = 1 ] && ok "another testnet run active: exit 1" || bad "another run active: exit $(code other)"
[ "$(code safeguard)" = 1 ] && ok "the safeguard active: exit 1" || bad "the safeguard active: exit $(code safeguard)"
[ "$(code self waiting)" = 2 ] && ok "one failed lookup among answers: exit 2" || bad "one failed lookup: exit $(code self waiting)"
[ "$(code self in_progress)" = 2 ] && ok "a failed lookup hiding an active run: exit 2" || bad "exit $(code self in_progress)"
[ "$(code self all)" = 2 ] && ok "a full outage: exit 2" || bad "a full outage: exit $(code self all)"
finish
