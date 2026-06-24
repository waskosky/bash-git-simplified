#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT_DIR/scripts/git-reset-to-branch"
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

test_untracked_only_work_prompts_before_reset_and_clean() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$tmp_dir"' RETURN

  "$REAL_GIT" init "$tmp_dir/repo" >/dev/null

  (
    cd "$tmp_dir/repo"
    "$REAL_GIT" config user.name Test
    "$REAL_GIT" config user.email test@example.com
    printf 'one\n' > file.txt
    "$REAL_GIT" add file.txt
    "$REAL_GIT" commit -m initial >/dev/null
    "$REAL_GIT" branch -M main
    printf 'scratch\n' > scratch.txt

    printf 'n\n' | "$SCRIPT" main >"$tmp_dir/reset.out" 2>&1

    [[ -e scratch.txt ]] || fail "untracked work should remain when reset is aborted"
    assert_contains "uncommitted or untracked changes that will be lost" "$tmp_dir/reset.out"
    assert_contains "git-backup-work" "$tmp_dir/reset.out"
    assert_contains "Aborted" "$tmp_dir/reset.out"
  )
}

test_untracked_only_work_prompts_before_reset_and_clean
printf 'ok - git-reset-to-branch safety checks\n'
