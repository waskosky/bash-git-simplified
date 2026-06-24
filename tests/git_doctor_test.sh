#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT_DIR/scripts/git-doctor"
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

test_git_doctor_summarizes_repo_state_and_wsl_sensitive_settings() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$tmp_dir"' RETURN

  "$REAL_GIT" init "$tmp_dir/repo" >/dev/null

  (
    cd "$tmp_dir/repo"
    "$REAL_GIT" config user.name Test
    "$REAL_GIT" config user.email test@example.com
    "$REAL_GIT" config core.filemode true
    "$REAL_GIT" config core.autocrlf input
    printf 'one\n' > file.txt
    "$REAL_GIT" add file.txt
    "$REAL_GIT" commit -m initial >/dev/null
    local branch
    branch="$("$REAL_GIT" branch --show-current)"
    printf 'two\n' >> file.txt
    printf 'untracked\n' > scratch.txt

    "$SCRIPT" >"$tmp_dir/doctor.out" 2>&1

    assert_contains "Repository:" "$tmp_dir/doctor.out"
    assert_contains "Branch: $branch" "$tmp_dir/doctor.out"
    assert_contains "Upstream: none" "$tmp_dir/doctor.out"
    assert_contains "Working tree:" "$tmp_dir/doctor.out"
    assert_contains "M file.txt" "$tmp_dir/doctor.out"
    assert_contains "?? scratch.txt" "$tmp_dir/doctor.out"
    assert_contains "Stashes: none" "$tmp_dir/doctor.out"
    assert_contains "core.filemode: true" "$tmp_dir/doctor.out"
    assert_contains "core.autocrlf: input" "$tmp_dir/doctor.out"
  )
}

test_git_doctor_summarizes_repo_state_and_wsl_sensitive_settings
printf 'ok - git-doctor diagnostics checks\n'
