#!/usr/bin/env bash
# Rebases the `swu` patch branch onto upstream main, locally. It pushes nothing.
#
# Run it inside a clone of the fork whose `origin` is the fork, with a committer
# identity configured. It prints key=value results, and also appends them to
# $GITHUB_OUTPUT when that is set:
#   upstream_sha  upstream main's head
#   base_sha      where swu currently forks from main (the last synced upstream)
#   main_status   current | ff | diverged    (diverged: fork main has commits upstream lacks)
#   swu_status    current | rebased | conflict
#   sync_branch   sync/<upstream short sha>, checked out (when rebased)
#   patches       swu patches carried after the rebase (when rebased)
#   conflict_file a description of the conflict (when conflict; the rebase is aborted)
set -euo pipefail

upstream_url="${UPSTREAM_URL:-https://github.com/SWU-Karabast/forceteki.git}"
upstream_branch="${UPSTREAM_BRANCH:-main}"
conflict_file="${CONFLICT_FILE:-${RUNNER_TEMP:-${TMPDIR:-/tmp}}/sync-conflict.txt}"

out() {
  echo "$1=$2"
  if [[ -n "${GITHUB_OUTPUT:-}" ]]; then echo "$1=$2" >> "$GITHUB_OUTPUT"; fi
}

if git remote get-url upstream > /dev/null 2>&1; then
  git remote set-url upstream "$upstream_url"
else
  git remote add upstream "$upstream_url"
fi
git fetch --quiet --no-tags upstream "+refs/heads/$upstream_branch:refs/remotes/upstream/main"
git fetch --quiet --no-tags origin \
  "+refs/heads/main:refs/remotes/origin/main" \
  "+refs/heads/swu:refs/remotes/origin/swu"

upstream=$(git rev-parse upstream/main)
out upstream_sha "$upstream"
out base_sha "$(git merge-base origin/swu upstream/main)"

# 1. main mirrors upstream exactly.
if [[ "$(git rev-parse origin/main)" == "$upstream" ]]; then
  out main_status current
elif git merge-base --is-ancestor origin/main upstream/main; then
  out main_status ff
else
  out main_status diverged
fi

# 2. swu is upstream plus our patches, rebased.
if git merge-base --is-ancestor upstream/main origin/swu; then
  out swu_status current
  exit 0
fi

branch="sync/${upstream:0:12}"
git checkout --quiet -B "$branch" origin/swu
# A plain rebase also drops patches that upstream has since merged.
if git rebase --quiet upstream/main > /dev/null 2>&1; then
  out swu_status rebased
  out sync_branch "$branch"
  out patches "$(git rev-list --count upstream/main..HEAD)"
else
  {
    echo "Rebasing swu onto upstream ${upstream:0:12} stopped at:"
    echo
    git log -1 --format='    %h %s' REBASE_HEAD 2> /dev/null || true
    echo
    echo "Conflicting files:"
    git diff --name-only --diff-filter=U | sed 's/^/    /'
  } > "$conflict_file"
  git rebase --abort
  out swu_status conflict
  out conflict_file "$conflict_file"
fi
