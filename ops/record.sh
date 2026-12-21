#!/usr/bin/env bash
# Commits files to the `evidence` branch, where the operator reads them:
#
#   ops/record.sh SRC_DIR DEST_DIR "message"
#
# Copies SRC_DIR's contents to DEST_DIR on the branch (created as an orphan
# the first time) and pushes, retrying if another run pushed meanwhile.
# Records are immutable: if DEST_DIR already exists on the branch, nothing
# is written and it fails (every workflow names its records by run ID and
# attempt, so this only happens on a mistake).
set -euo pipefail
src=$(realpath "$1") dest=$2 msg=$3
work=$(mktemp -d)
trap 'git worktree remove --force "$work/ev" 2>/dev/null || true; rm -rf "$work"' EXIT
git config --global user.name "testnet ops"
git config --global user.email "testnet-ops@users.noreply.github.com"
for attempt in 1 2 3 4 5; do
    if git fetch -q origin evidence 2>/dev/null; then
        git worktree add -q --detach "$work/ev" FETCH_HEAD
    else
        git worktree add -q --detach "$work/ev"
        git -C "$work/ev" checkout -q --orphan evidence-new
        git -C "$work/ev" rm -rq . 2>/dev/null || true
    fi
    if [ -e "$work/ev/$dest" ]; then
        echo "record: $dest already exists on the evidence branch; records are never replaced" >&2
        exit 1
    fi
    mkdir -p "$work/ev/$dest"
    cp -R "$src/." "$work/ev/$dest/"
    git -C "$work/ev" add -A
    git -C "$work/ev" commit -q -m "$msg" || { echo "record: nothing new"; exit 0; }
    if git -C "$work/ev" push -q origin HEAD:refs/heads/evidence; then
        echo "recorded $dest on the evidence branch"
        exit 0
    fi
    git worktree remove --force "$work/ev"
    sleep $((attempt * 3))
done
echo "record: could not push" >&2
exit 1
