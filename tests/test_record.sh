#!/usr/bin/env bash
# ops/record.sh against a local bare remote, from a checkout with files of
# its own (as in CI): the evidence branch starts as an empty-tree orphan
# holding exactly the first record; records are appended; an existing one
# is never replaced; and a commit that fails (a pre-commit hook) fails the
# recorder, and qualify-record.sh with it, leaving no branch.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
echo "record.sh"
seed_repo() { # DIR: a bare remote DIR.git and a checkout DIR with a README and a workflow
    git init -q --bare "$1.git"
    git clone -q "$1.git" "$1" 2>/dev/null
    mkdir -p "$1/.github/workflows"
    echo readme > "$1/README.md"
    echo "name: x" > "$1/.github/workflows/x.yml"
    git -C "$1" add -A
    git -C "$1" -c user.name=t -c user.email=t@invalid commit -q -m init
    git -C "$1" push -q origin HEAD:main 2>/dev/null
}
# An isolated HOME with the developer's own identity, which the recorder
# must leave as it was.
export HOME="$tmp/home"
mkdir -p "$HOME"
git config --global user.name "Dev Eloper"
git config --global user.email "dev@example.invalid"
seed_repo "$tmp/work"
cd "$tmp/work" || exit 1
mkdir -p "$tmp/a" "$tmp/b"
echo one > "$tmp/a/report.md"
echo two > "$tmp/b/report.md"
check "the first record creates the branch" "$root/ops/record.sh" "$tmp/a" runs/00001-x-r1-a1 first
git clone -q -b evidence "$tmp/work.git" "$tmp/check1" 2>/dev/null
contains "the first tree is exactly the record (no checkout files)" "$(git -C "$tmp/check1" ls-files)" "runs/00001-x-r1-a1/report.md"
[ "$(git -C "$tmp/check1" ls-files | wc -l)" = 1 ] && ok "one file in the first tree" || bad "first tree: $(git -C "$tmp/check1" ls-files | tr '\n' ' ')"
[ "$(git -C "$tmp/check1" rev-list --count HEAD)" = 1 ] && ok "an orphan (no history of main)" || bad "the branch has main's history"
check "a second record is appended" "$root/ops/record.sh" "$tmp/b" runs/00002-y-r2-a1 second
refuses "an existing record is never replaced" "$root/ops/record.sh" "$tmp/b" runs/00001-x-r1-a1 again
git clone -q -b evidence "$tmp/work.git" "$tmp/check2" 2>/dev/null
contains "both records on the branch" "$(git -C "$tmp/check2" ls-files)" "runs/00002-y-r2-a1/report.md"
contains "the first record unchanged" "$(cat "$tmp/check2/runs/00001-x-r1-a1/report.md")" "one"

# A commit that fails: through the real recorder, from qualify's record step.
seed_repo "$tmp/hooked"
printf '#!/bin/sh\nexit 1\n' > "$tmp/hooked/.git/hooks/pre-commit"
chmod +x "$tmp/hooked/.git/hooks/pre-commit"
cd "$tmp/hooked" || exit 1
mkdir rec
echo 0 > rec/qualify.exit
refuses "a failing commit fails qualify's record step" env COMMIT=1111111111111111111111111111111111111111 \
    MACHINE=c3-standard-4 GITHUB_RUN_NUMBER=1 GITHUB_RUN_ID=2 GITHUB_RUN_ATTEMPT=1 GITHUB_WORKFLOW=qualify \
    GITHUB_SHA=abc "$root/ops/qualify-record.sh"
if git ls-remote --exit-code "$tmp/hooked.git" refs/heads/evidence >/dev/null 2>&1; then
    bad "an evidence branch was pushed anyway"
else
    ok "no evidence branch was pushed"
fi
[ "$(git config --global user.name) <$(git config --global user.email)>" = "Dev Eloper <dev@example.invalid>" ] \
    && ok "the developer's git identity is unchanged" \
    || bad "the global identity is now: $(git config --global user.name) <$(git config --global user.email)>"
contains "the records carry the recorder's identity" "$(git -C "$tmp/check2" log -1 --format='%an <%ae>')" "testnet ops"
finish
