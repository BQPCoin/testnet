#!/usr/bin/env bash
# ops/record.sh against a local bare remote: an orphan evidence branch,
# records appended, an existing record never replaced.
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
echo "record.sh"
git init -q --bare "$tmp/remote.git"
git clone -q "$tmp/remote.git" "$tmp/work" 2>/dev/null
cd "$tmp/work" || exit 1
git -c user.name=t -c user.email=t@invalid commit -q --allow-empty -m init
git push -q origin HEAD:main 2>/dev/null
mkdir -p a b
echo one > a/report.md
echo two > b/report.md
check "the first record creates the branch" "$root/ops/record.sh" a runs/00001-x-r1-a1 first
check "a second record is appended" "$root/ops/record.sh" b runs/00002-y-r2-a1 second
refuses "an existing record is never replaced" "$root/ops/record.sh" b runs/00001-x-r1-a1 again
git clone -q -b evidence "$tmp/remote.git" "$tmp/check" 2>/dev/null
files=$(git -C "$tmp/check" ls-files)
contains "both records on the branch" "$files" "runs/00002-y-r2-a1/report.md"
lacks "the branch holds records only (an orphan)" "$files" "README"
contains "the first record unchanged" "$(cat "$tmp/check/runs/00001-x-r1-a1/report.md")" "one"
finish
