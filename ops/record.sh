#!/usr/bin/env bash
# Commits files to the `evidence` branch, where the operator reads them:
#
#   ops/record.sh SRC_DIR DEST_DIR "message"
#
# Copies SRC_DIR's contents to DEST_DIR on the branch and pushes, retrying
# if another run pushed meanwhile. The first record starts the branch with
# an empty tree (an orphan holding records only), checked. Records are
# immutable: if DEST_DIR already exists on the branch, nothing is written
# and it fails (every workflow names its records by run ID and attempt, so
# this only happens on a mistake). Every failure is the script's: a commit
# that fails (a hook, an empty change) or a push that can't be made fails
# it, so a caller never takes a missing record for a recorded one. It
# changes no git configuration: its identity is given to its commit alone.
set -euo pipefail
src=$(realpath "$1") dest=$2 msg=$3
work=$(mktemp -d)
trap 'git worktree remove --force "$work/ev" 2>/dev/null || true; rm -rf "$work"' EXIT
for attempt in 1 2 3 4 5; do
    if git fetch -q origin evidence 2>/dev/null; then
        git worktree add -q --detach "$work/ev" FETCH_HEAD
    else
        git worktree add -q --detach "$work/ev"
        git -C "$work/ev" switch -q --orphan evidence-new
        if [ -n "$(git -C "$work/ev" ls-files)" ]; then
            echo "record: the new evidence branch isn't empty" >&2
            exit 1
        fi
    fi
    if [ -e "$work/ev/$dest" ]; then
        echo "record: $dest already exists on the evidence branch; records are never replaced" >&2
        exit 1
    fi
    mkdir -p "$work/ev/$dest"
    cp -R "$src/." "$work/ev/$dest/"
    git -C "$work/ev" add -A
    # A new destination is always a change; a commit failing (or finding
    # nothing to commit) is an error, never "already recorded".
    # The recorder's identity for this commit only: no git config is
    # written, so a developer running the tests keeps theirs.
    git -C "$work/ev" -c user.name="testnet ops" -c user.email="testnet-ops@users.noreply.github.com" \
        commit -q -m "$msg"
    if git -C "$work/ev" push -q origin HEAD:refs/heads/evidence; then
        echo "recorded $dest on the evidence branch"
        exit 0
    fi
    git worktree remove --force "$work/ev"
    sleep $((attempt * 3))
done
echo "record: could not push" >&2
exit 1
