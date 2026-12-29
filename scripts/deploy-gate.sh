#!/usr/bin/env bash
# Wait without rebuilding; only successful push runs for this SHA qualify.
set -euo pipefail
commit=$(git rev-parse HEAD)
attempts=1
if [[ "${1:-}" == --wait ]]; then attempts=180; fi
for ((attempt=0; attempt<attempts; attempt++)); do
  main=$(gh api "repos/$REPOSITORY/commits/main" --jq .sha)
  if [[ "$commit" != "$main" ]]; then
    echo 'Skipping superseded commit.'
    if [[ "${1:-}" == --require-ready ]]; then exit 1; fi
    exit 0
  fi
  run=$(gh api "repos/$REPOSITORY/actions/workflows/fork-images.yml/runs?head_sha=$commit&branch=main&event=push&per_page=1" \
    --jq '.workflow_runs[0] | [.conclusion // "pending", .id] | @tsv')
  read -r conclusion order <<< "$run"
  case "$conclusion" in
    pending) ;;
    success) [[ "$order" =~ ^[1-9][0-9]{0,17}$ ]] ;;
    *) echo "ERROR: Fork Images concluded $conclusion for $commit" >&2; exit 1 ;;
  esac
  if [[ "$conclusion" == success ]]; then
    printf 'ready=true\ncommit=%s\norder=%s\n' "$commit" "$order" >> "$GITHUB_OUTPUT"
    exit 0
  fi
  if (( attempts == 1 )); then
    if [[ "${1:-}" == --require-ready ]]; then exit 1; fi
    exit 0
  fi
  echo "Waiting for images ($((attempt + 1))/$attempts)."
  sleep 30
done
echo 'ERROR: Timed out waiting for images' >&2
exit 1
