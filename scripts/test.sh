#!/usr/bin/env bash
# Tests sync.sh and promote.sh against throwaway local repos: an "upstream" and
# a "fork" with a `main` mirror and a `swu` patch branch. Run: scripts/test.sh
set -euo pipefail

sync="$(cd "$(dirname "$0")" && pwd)/sync.sh"
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export UPSTREAM_URL="$root/upstream.git" CONFLICT_FILE="$root/conflict.txt"
unset GITHUB_OUTPUT
failures=0

commit() { # commit <repo dir> <file> <content> <message>
  printf '%s\n' "$3" > "$1/$2"
  git -C "$1" add "$2"
  git -C "$1" commit --quiet -m "$4"
}

# A fresh upstream (one commit) and a fork whose swu carries one patch.
setup() {
  rm -rf "${root:?}"/*
  git init --quiet --bare -b main "$root/upstream.git"
  git clone --quiet "$root/upstream.git" "$root/up" 2> /dev/null
  commit "$root/up" rules.txt "base rules" "upstream: base"
  git -C "$root/up" push --quiet origin main
  git clone --quiet --bare "$root/upstream.git" "$root/fork.git"
  git clone --quiet "$root/fork.git" "$root/dev"
  git -C "$root/dev" switch --quiet -c swu
  commit "$root/dev" seed.txt "injectable rng" "swu: seeded randomness"
  git -C "$root/dev" push --quiet origin swu
}

# Runs sync.sh in a fresh clone of the fork; prints its key=value output.
run_sync() {
  rm -rf "$root/work"
  git clone --quiet "$root/fork.git" "$root/work"
  (cd "$root/work" && "$sync")
}

expect() { # expect <case> <output> <key=value>...
  local name=$1 output=$2
  shift 2
  for kv in "$@"; do
    if ! grep -qx -- "$kv" <<< "$output"; then
      echo "FAIL $name: expected $kv, got:"
      # shellcheck disable=SC2001
      sed 's/^/    /' <<< "$output"
      failures=$((failures + 1))
      return
    fi
  done
  echo "ok   $name"
}

setup
expect "nothing new upstream" "$(run_sync)" main_status=current swu_status=current

setup
commit "$root/up" cards.txt "new card" "upstream: add card"
git -C "$root/up" push --quiet origin main
out=$(run_sync)
expect "upstream moved: rebase carries the patch" "$out" \
  main_status=ff swu_status=rebased patches=1 \
  "sync_branch=sync/$(git -C "$root/up" rev-parse HEAD | cut -c1-12)"
if [[ "$(git -C "$root/work" log --format=%s -2)" != $'swu: seeded randomness\nupstream: add card' ]]; then
  echo "FAIL rebased history is not upstream + patch"
  failures=$((failures + 1))
fi

setup
commit "$root/up" seed.txt "upstream rng" "upstream: conflicting rng"
git -C "$root/up" push --quiet origin main
out=$(run_sync)
expect "patch conflicts with upstream" "$out" main_status=ff swu_status=conflict
if [[ -d "$root/work/.git/rebase-merge" || -d "$root/work/.git/rebase-apply" ]]; then
  echo "FAIL conflict left a rebase in progress"
  failures=$((failures + 1))
fi
if ! grep -q "seed.txt" "$CONFLICT_FILE"; then
  echo "FAIL conflict report does not name seed.txt"
  failures=$((failures + 1))
fi

setup
commit "$root/up" seed.txt "injectable rng" "upstream: merged our rng patch"
git -C "$root/up" push --quiet origin main
expect "patch merged upstream is dropped" "$(run_sync)" swu_status=rebased patches=0

setup
git -C "$root/dev" switch --quiet main
commit "$root/dev" stray.txt "oops" "fork: stray commit on main"
git -C "$root/dev" push --quiet origin main
expect "fork main diverged from upstream" "$(run_sync)" main_status=diverged

# --- promote.sh ---
promote="$(dirname "$sync")/promote.sh"

# Pushes what the sync workflow would: main fast-forwarded, plus the sync branch.
push_sync() { # push_sync <sync branch>
  git -C "$root/work" push --quiet origin "upstream/main:refs/heads/main" "HEAD:refs/heads/$1"
}
run_promote() { # run_promote <sync branch>
  rm -rf "$root/promo"
  git clone --quiet "$root/fork.git" "$root/promo"
  (cd "$root/promo" && "$promote" "$1")
}
check() { # check <case> <condition...>
  local name=$1
  shift
  if "$@"; then echo "ok   $name"; else
    echo "FAIL $name"
    failures=$((failures + 1))
  fi
}

setup
old_swu=$(git -C "$root/fork.git" rev-parse swu)
commit "$root/up" cards.txt "new card" "upstream: add card"
git -C "$root/up" push --quiet origin main
branch=$(run_sync | sed -n 's/^sync_branch=//p')
push_sync "$branch"
run_promote "$branch" > /dev/null
check "promote moves swu to the sync branch" \
  test "$(git -C "$root/fork.git" rev-parse swu)" = "$(git -C "$root/fork.git" rev-parse "$branch")"
check "promote archives the old swu head under a tag" \
  test "$(git -C "$root/fork.git" tag -l 'archive/swu/*' --format='%(objectname)')" = "$old_swu"

git -C "$root/fork.git" branch sync/stale "$old_swu"
check "promote refuses a branch built on an older upstream" \
  bash -c "! (cd '$root/promo' && '$promote' sync/stale) 2> /dev/null"

setup
git -C "$root/fork.git" update-ref refs/heads/swu "$(git -C "$root/fork.git" rev-parse main)"
commit "$root/up" cards.txt "new card" "upstream: add card"
git -C "$root/up" push --quiet origin main
branch=$(run_sync | sed -n 's/^sync_branch=//p')
push_sync "$branch"
run_promote "$branch" > /dev/null
check "promote with no patches fast-forwards without a tag" \
  test -z "$(git -C "$root/fork.git" tag -l 'archive/swu/*')"

if ((failures)); then
  echo "$failures failure(s)"
  exit 1
fi
echo "all sync.sh and promote.sh tests passed"
