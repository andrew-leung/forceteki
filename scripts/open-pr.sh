#!/usr/bin/env bash
# Pushes the rebased sync branch and opens (or refreshes) its PR into swu. Closes
# older sync PRs it supersedes and any open sync-problem issues.
# Env: SYNC_BRANCH, UPSTREAM_SHA, BASE_SHA, RUN_URL; GH_TOKEN and GH_REPO for gh.
set -euo pipefail

label=upstream-sync
gh label create "$label" --color 0E8A16 --description "Opened by the upstream sync workflow" --force > /dev/null

git push --force origin "HEAD:refs/heads/$SYNC_BRANCH"

upstream_count=$(git rev-list --count "$BASE_SHA..$UPSTREAM_SHA")
patch_count=$(git rev-list --count "$UPSTREAM_SHA..HEAD")
body=$(cat <<BODY
Rebases \`swu\` onto upstream \`${UPSTREAM_SHA:0:12}\`: ${upstream_count} new upstream commit(s), ${patch_count} patch(es) carried. forceteki's test suite passed, normally and in undo mode ([run]($RUN_URL)).

**Don't use the merge button.** It would merge rather than replace the rebased stack. To accept, run the **Promote sync** workflow with \`branch=$SYNC_BRANCH\`:

\`\`\`
gh workflow run promote.yml -R $GH_REPO -f branch=$SYNC_BRANCH
\`\`\`

That archives the current \`swu\` head under a tag, so pinned commits stay fetchable, and moves \`swu\` here; this PR then shows as merged. Then bump the pinned engine commit where it is consumed.

### Upstream commits
$(git log --format='- %h %s' "$BASE_SHA..$UPSTREAM_SHA" | head -50)
$( ((upstream_count > 50)) && echo "- … and $((upstream_count - 50)) more")

### Patches carried
$(git log --reverse --format='- %h %s' "$UPSTREAM_SHA..HEAD")
$( ((patch_count == 0)) && echo "_None._")
BODY
)

title="Sync swu onto upstream ${UPSTREAM_SHA:0:12}"
existing=$(gh pr list --head "$SYNC_BRANCH" --state open --json number --jq '.[0].number // empty')
if [[ -n "$existing" ]]; then
  gh pr edit "$existing" --title "$title" --body "$body" > /dev/null
  pr=$existing
else
  url=$(gh pr create --base swu --head "$SYNC_BRANCH" --title "$title" --body "$body" --label "$label")
  pr=${url##*/}
fi
echo "PR #$pr"

# Older sync PRs are superseded by this one.
gh pr list --label "$label" --state open --json number,headRefName \
  --jq ".[] | select(.headRefName != \"$SYNC_BRANCH\") | .number" |
  while read -r old; do
    gh pr close "$old" --delete-branch --comment "Superseded by #$pr." > /dev/null
    echo "closed superseded PR #$old"
  done

# A green sync resolves any open problem report.
gh issue list --label "$label" --state open --json number --jq '.[].number' |
  while read -r issue; do
    gh issue close "$issue" --comment "Resolved: sync succeeded in #$pr." > /dev/null
    echo "closed issue #$issue"
  done
