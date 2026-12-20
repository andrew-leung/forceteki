#!/usr/bin/env bash
# Opens an issue (or comments on the open one) describing why the sync needs a
# human, then exits 1 so the run shows as failed.
# Env: MAIN_STATUS, SWU_STATUS, UPSTREAM_SHA, CONFLICT_FILE, RUN_URL; GH_TOKEN, GH_REPO.
set -euo pipefail

label=upstream-sync
short=${UPSTREAM_SHA:0:12}

if [[ "${MAIN_STATUS:-}" == diverged ]]; then
  reason="\`main\` has commits that upstream doesn't. \`main\` must mirror upstream exactly: move those commits to \`swu\`, then reset \`main\` to upstream."
elif [[ "${SWU_STATUS:-}" == conflict ]]; then
  reason=$(cat <<TEXT
Rebasing \`swu\` onto upstream \`$short\` conflicts.

\`\`\`
$(cat "$CONFLICT_FILE" 2> /dev/null || echo "(no conflict details)")
\`\`\`

Resolve it locally, then promote the result:

\`\`\`
git clone git@github.com:$GH_REPO.git forceteki && cd forceteki
git remote add upstream https://github.com/SWU-Karabast/forceteki.git && git fetch upstream
git switch -c sync/$short origin/swu
git rebase upstream/main        # fix conflicts, git rebase --continue
npm ci && npm run test-parallel && npm run test-parallel-undo
git push origin sync/$short
gh workflow run promote.yml -R $GH_REPO -f branch=sync/$short
\`\`\`
TEXT
)
else
  reason="A step failed (tests, install or a push) while syncing to upstream \`$short\`. See the run log. If a push was refused for changing \`.github/workflows\` files, check the \`SYNC_DEPLOY_KEY\` secret described in the README."
fi

body="$reason

Run: $RUN_URL"

gh label create "$label" --color 0E8A16 --description "Opened by the upstream sync workflow" --force > /dev/null
open_issue=$(gh issue list --label "$label" --state open --json number --jq '.[0].number // empty')
if [[ -n "$open_issue" ]]; then
  gh issue comment "$open_issue" --body "$body" > /dev/null
  echo "commented on issue #$open_issue"
else
  gh issue create --title "Upstream sync needs attention" --label "$label" --body "$body"
fi
exit 1
