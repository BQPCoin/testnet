#!/usr/bin/env bash
# ops/guard.sh with a stub GitHub API: it passes when no other testnet run
# is active, and fails when one is.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
echo "guard.sh"
mkdir -p "$tmp/bin"
cat > "$tmp/bin/gh" <<'STUB'
#!/bin/bash
case "$2" in *status=in_progress*) ;; *) exit 0;; esac
echo "100 .github/workflows/run.yml in_progress https://x/100"
case "$SCENARIO" in
  other) echo "200 .github/workflows/qualify.yml in_progress https://x/200";;
  unrelated) echo "300 .github/workflows/ci.yml in_progress https://x/300";;
esac
STUB
chmod +x "$tmp/bin/gh"
guard() { SCENARIO=$1 PATH="$tmp/bin:$PATH" GITHUB_RUN_ID=100 GITHUB_REPOSITORY=BQPCoin/testnet GH_TOKEN=x "$root/ops/guard.sh"; }
check "only itself active: passes" guard self
refuses "another testnet run active: fails" guard other
check "an unrelated workflow active: passes" guard unrelated
finish
