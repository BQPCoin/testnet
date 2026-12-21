#!/usr/bin/env bash
# One testnet step at a time. Fails if any other run of this repository's
# testnet workflows (the safeguard included) is queued, waiting or in
# progress, and fails if any lookup fails: an unanswered query is never
# taken for "nothing active". GitHub's concurrency groups keep only one
# pending run and cancel the others, which could silently drop or reorder
# steps; this refuses overlap loudly instead, so the operator starts each
# step after the previous one has finished.
# Exits 1 if another run is active, 2 if a lookup failed.
# Needs GH_TOKEN (actions: read), GITHUB_REPOSITORY and GITHUB_RUN_ID.
set -euo pipefail
workflows='\.github/workflows/(build|deploy|run|collect|qualify|teardown|safeguard)\.yml'
active=""
for status in queued in_progress waiting pending requested; do
    if ! page=$(gh api "repos/$GITHUB_REPOSITORY/actions/runs?status=$status&per_page=100" \
            --jq '.workflow_runs[] | "\(.id) \(.path) \(.status) \(.html_url)"'); then
        echo "guard: couldn't list $status runs; not starting (the lookup must answer)" >&2
        exit 2
    fi
    active+=$(RE="^$workflows\$" awk -v me="$GITHUB_RUN_ID" '$1 != me && $2 ~ ENVIRON["RE"]' <<<"$page")
    active+=$'\n'
done
active=$(grep -v '^$' <<<"$active" || true)
if [ -n "$active" ]; then
    echo "guard: another testnet run is active; start this one after it finishes:" >&2
    echo "$active" >&2
    exit 1
fi
echo "guard: no other testnet run active"
