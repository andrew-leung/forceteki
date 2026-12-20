#!/usr/bin/env bash
# Moves swu to a sync branch's head: the "merge" for a sync PR. When the old swu
# head isn't contained in the new one (the usual case after a rebase), it is
# tagged archive/swu/<date>-<sha> first, so the engine commits that consumers and
# their stored game records pin stay fetchable.
# Run it in a clone of the fork. Usage: promote.sh sync/<sha>
set -euo pipefail

branch=${1:?usage: promote.sh sync/<sha>}
if [[ "$branch" != sync/* ]]; then
  echo "not a sync branch: $branch" >&2
  exit 1
fi

git fetch --quiet --no-tags origin \
  "+refs/heads/main:refs/remotes/origin/main" \
  "+refs/heads/swu:refs/remotes/origin/swu" \
  "+refs/heads/$branch:refs/remotes/origin/$branch"
old=$(git rev-parse origin/swu)
new=$(git rev-parse "origin/$branch")

# Refuse a stale sync branch that would move swu back to an older upstream.
if ! git merge-base --is-ancestor "$(git merge-base "$old" origin/main)" "$new"; then
  echo "$branch is built on an older upstream than swu; refusing" >&2
  exit 1
fi

if git merge-base --is-ancestor "$old" "$new"; then
  echo "swu ${old:0:12} is contained in $branch; no archive tag needed"
else
  tag="archive/swu/$(date -u +%Y-%m-%d)-${old:0:12}"
  git tag "$tag" "$old"
  git push --quiet origin "refs/tags/$tag"
  echo "archived the old swu head as $tag"
fi
git push --quiet --force-with-lease="refs/heads/swu:$old" origin "$new:refs/heads/swu"
echo "swu: ${old:0:12} -> ${new:0:12}"
