#!/usr/bin/env bash
# One testnet step at a time. Fails if any other run of this repository's
# testnet workflows is queued, waiting or in progress. GitHub's concurrency
# groups keep only one pending run and cancel the others, which could
# silently drop or reorder steps; this refuses overlap loudly instead, so
# the operator starts each step after the previous one finished.
# Needs GH_TOKEN (actions: read), GITHUB_REPOSITORY and GITHUB_RUN_ID.
set -euo pipefail
active=$(
    for status in queued in_progress waiting pending requested; do
        gh api "repos/$GITHUB_REPOSITORY/actions/runs?status=$status&per_page=100" \
            --jq '.workflow_runs[] | "\(.id) \(.path) \(.status) \(.html_url)"'
    done | awk -v me="$GITHUB_RUN_ID" '$1 != me' \
        | grep -E ' \.github/workflows/(build|deploy|run|collect|qualify|teardown)\.yml ' || true
)
if [ -n "$active" ]; then
    echo "guard: another testnet run is active; start this one after it finishes:" >&2
    echo "$active" >&2
    exit 1
fi
echo "guard: no other testnet run active"
