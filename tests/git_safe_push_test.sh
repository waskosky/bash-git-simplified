#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT_DIR/scripts/git-safe-push"
REAL_GIT="$(command -v git)"

fail() {
  printf 'not ok - %s\n' "$*" >&2
  exit 1
}

assert_contains() {
  local needle="$1"
  local file="$2"

  grep -Fq "$needle" "$file" || fail "expected '$file' to contain: $needle"
}

test_push_of_new_branch_sets_upstream() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$tmp_dir"' RETURN

  "$REAL_GIT" init --bare "$tmp_dir/origin.git" >/dev/null
  "$REAL_GIT" clone "$tmp_dir/origin.git" "$tmp_dir/work" >/dev/null 2>&1

  (
    cd "$tmp_dir/work"
    "$REAL_GIT" config user.name Test
    "$REAL_GIT" config user.email test@example.com
    printf 'one\n' > file.txt
    "$REAL_GIT" add file.txt
    "$REAL_GIT" commit -m initial >/dev/null
    "$REAL_GIT" branch -M main
    "$REAL_GIT" push -u origin main >/dev/null 2>&1

    "$REAL_GIT" checkout -b feature/new-push >/dev/null 2>&1
    printf 'two\n' >> file.txt

    printf 'y\n' | "$SCRIPT" "feature commit" >"$tmp_dir/push.out" 2>&1

    [[ "$("$REAL_GIT" rev-parse --abbrev-ref --symbolic-full-name '@{u}')" == "origin/feature/new-push" ]] \
      || fail "new branch push should set upstream tracking branch"

    assert_contains "No origin branch exists for 'feature/new-push'" "$tmp_dir/push.out"
    assert_contains "git push -u origin feature/new-push" "$tmp_dir/push.out"
  )
}

test_push_of_new_branch_sets_upstream
printf 'ok - git-safe-push regression checks\n'
