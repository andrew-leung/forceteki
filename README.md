# forceteki fork

A fork of [SWU-Karabast/forceteki](https://github.com/SWU-Karabast/forceteki), the Star Wars: Unlimited rules engine behind Karabast, used as the engine of a private project. Upstream stays the source of truth. This fork is a thin patch layer, kept easy to sync. Generic patches (seeded randomness, a headless runner) are offered upstream when they'd help Karabast too.

You're on the `ci` branch, which holds only this README and the sync automation. The engine code is on `main` and `swu`.

## Branches and tags

| Ref | What it is |
|---|---|
| `main` | Mirrors upstream `main` exactly. Never commit here. |
| `swu` | Upstream plus our patches: a short stack of commits, rebased onto upstream. Prefer new files and one-line hooks over editing upstream files. |
| `ci` (default) | This README and the automation. GitHub runs scheduled workflows only from the default branch, and this keeps automation out of the rebased patch stack. |
| `sync/<upstream sha>` | A candidate rebase of `swu`, opened as a PR into `swu`. |
| `archive/swu/<date>-<sha>` tags | Old `swu` heads replaced by a rebase. Consumers pin engine commits, and these tags keep those commits fetchable. Never delete them. |

## Syncing with upstream

The **Upstream sync** workflow runs daily, or by hand (`gh workflow run upstream-sync.yml -R andrew-leung/forceteki`). It:
1. fast-forwards `main` to upstream;
2. rebases `swu` onto it (patches that upstream has merged drop out);
3. runs forceteki's test suite, normally and in undo mode;
4. pushes `sync/<sha>` and opens a PR into `swu`, closing older sync PRs.

A conflict, failing tests, or a `main` that has drifted from upstream opens an issue labelled `upstream-sync` instead. The next green sync closes it.

**To accept a sync PR**, run **Promote sync** with its branch:

```
gh workflow run promote.yml -R andrew-leung/forceteki -f branch=sync/<sha>
```

Don't use the merge button: it would merge instead of replacing the stack. Promote tags the old `swu` head, moves `swu` to the sync branch, and the PR then shows as merged.

## Changing patches

- **Adding a patch:** branch from `swu`, open a PR into `swu`, and rebase-merge it.
- **Rewriting existing patches** (reorder, squash, edit) needs a force-push to `swu`. Tag the old head first: `git tag archive/swu/$(date -u +%F)-$(git rev-parse --short=12 origin/swu) origin/swu && git push origin --tags`.

## Settings this relies on

- Actions are enabled. forceteki's own workflows (`pullrequest.yml`, `update-cache.yml`) are disabled here, because they expect upstream's setup.
- Settings → Actions → General: "Allow GitHub Actions to create and approve pull requests" is on.
- Issues are enabled.
- **Secret `SYNC_DEPLOY_KEY`:** the private half of this repository's write deploy key "upstream sync". The workflows push with it, because GitHub refuses pushes from the default Actions token that change `.github/workflows` files, and upstream changes those whenever it edits its CI. To rotate it: generate a new ed25519 key, replace the deploy key (write access) and the secret, and delete the old key.

## Testing the automation

`scripts/test.sh` runs the sync and promote scripts against throwaway local repos, covering clean rebases, conflicts, patches merged upstream, a diverged `main`, archive tags and stale branches. The **Self-test** workflow runs it, plus shellcheck, on every change to `ci`.
