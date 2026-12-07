#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT_DIR/scripts/git-pull-latest"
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

assert_not_contains() {
  local needle="$1"
  local file="$2"

  if grep -Fq "$needle" "$file"; then
    fail "expected '$file' not to contain: $needle"
  fi
}

setup_origin_repo() {
  local tmp_dir="$1"

  "$REAL_GIT" init --bare "$tmp_dir/origin.git" >/dev/null
  "$REAL_GIT" -C "$tmp_dir/origin.git" symbolic-ref HEAD refs/heads/main
  "$REAL_GIT" clone "$tmp_dir/origin.git" "$tmp_dir/work" >/dev/null 2>&1

  (
    cd "$tmp_dir/work"
    "$REAL_GIT" config user.name Test
    "$REAL_GIT" config user.email test@example.com
    printf 'one\n' > file.txt
    "$REAL_GIT" add file.txt
    "$REAL_GIT" commit -m initial >/dev/null
    "$REAL_GIT" push -u origin main >/dev/null 2>&1
    "$REAL_GIT" remote set-head origin main
  )
}

test_missing_remote_branch_does_not_stash_or_hide_work() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$tmp_dir"' RETURN

  setup_origin_repo "$tmp_dir"

  (
    cd "$tmp_dir/work"
    "$REAL_GIT" checkout -b local-only >/dev/null 2>&1
    printf 'two\n' >> file.txt

    if "$SCRIPT" >"$tmp_dir/pull.out" 2>&1; then
      fail "pulling a missing remote branch should fail"
    fi
    assert_contains "git switch main && git-pull-latest" "$tmp_dir/pull.out"

    local main_worktree="$tmp_dir/main checkout"
    "$REAL_GIT" worktree add "$main_worktree" main >/dev/null 2>&1
    if "$SCRIPT" >"$tmp_dir/pull.out" 2>&1; then
      fail "pulling a missing remote branch should fail with a linked worktree"
    fi

    [[ "$("$REAL_GIT" branch --show-current)" == "local-only" ]] \
      || fail "the pull should keep the checked-out branch"
    [[ "$("$REAL_GIT" status --porcelain)" == " M file.txt" ]] \
      || fail "missing remote branch should leave local work in the working tree"
    [[ -z "$("$REAL_GIT" stash list)" ]] \
      || fail "missing remote branch should not create an auto-stash"

    assert_contains "Branch 'local-only' does not exist on origin" "$tmp_dir/pull.out"
    local worktree_command
    printf -v worktree_command '(cd %q && git-pull-latest)' "$main_worktree"
    assert_contains "$worktree_command" "$tmp_dir/pull.out"
    assert_not_contains "git switch main" "$tmp_dir/pull.out"
    assert_not_contains "git-pull-latest main" "$tmp_dir/pull.out"
  )
}

test_existing_stash_is_not_popped_when_no_new_stash_was_created() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$tmp_dir"' RETURN

  setup_origin_repo "$tmp_dir"

  (
    cd "$tmp_dir/work"
    printf 'stashed work\n' >> file.txt
    "$REAL_GIT" stash push -m "older user stash" >/dev/null
    local original_stash
    original_stash="$("$REAL_GIT" rev-parse refs/stash)"

    mkdir "$tmp_dir/bin"
    cat >"$tmp_dir/bin/git" <<EOF
#!/usr/bin/env bash
if [[ "\$1 \$2 \$3 \$4" == "diff-index --quiet HEAD --" ]]; then
  exit 1
fi

if [[ "\$1 \$2" == "stash push" ]]; then
  printf '%s\n' "No local changes to save"
  exit 0
fi

exec "$REAL_GIT" "\$@"
EOF
    chmod +x "$tmp_dir/bin/git"

    PATH="$tmp_dir/bin:$PATH" "$SCRIPT" main >"$tmp_dir/pull.out" 2>&1

    [[ "$("$REAL_GIT" rev-parse refs/stash)" == "$original_stash" ]] \
      || fail "script should not pop an older stash when it did not create a new stash"
    [[ -z "$("$REAL_GIT" status --porcelain)" ]] \
      || fail "older stash should remain stashed instead of being restored to the worktree"

    assert_not_contains "Restoring your stashed changes" "$tmp_dir/pull.out"
  )
}

test_untracked_file_conflict_is_preserved_in_auto_stash() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$tmp_dir"' RETURN

  setup_origin_repo "$tmp_dir"
  "$REAL_GIT" clone "$tmp_dir/origin.git" "$tmp_dir/updater" >/dev/null 2>&1

  (
    cd "$tmp_dir/updater"
    "$REAL_GIT" config user.name Test
    "$REAL_GIT" config user.email test@example.com
    printf 'remote version\n' > generated.txt
    "$REAL_GIT" add generated.txt
    "$REAL_GIT" commit -m "add generated file" >/dev/null
    "$REAL_GIT" push origin main >/dev/null 2>&1
  )

  (
    cd "$tmp_dir/work"
    printf 'local untracked version\n' > generated.txt

    "$SCRIPT" main >"$tmp_dir/pull.out" 2>&1

    [[ "$("$REAL_GIT" rev-parse --short HEAD)" == "$("$REAL_GIT" rev-parse --short origin/main)" ]] \
      || fail "pull should complete even when an untracked file conflicts with an incoming file"
    [[ -n "$("$REAL_GIT" stash list)" ]] \
      || fail "conflicting untracked work should remain available in the auto-stash"

    assert_contains "generated.txt already exists" "$tmp_dir/pull.out"
    assert_contains "Your auto-stash was kept" "$tmp_dir/pull.out"
    assert_contains "git stash apply" "$tmp_dir/pull.out"
  )
}

test_missing_remote_branch_does_not_stash_or_hide_work
test_existing_stash_is_not_popped_when_no_new_stash_was_created
test_untracked_file_conflict_is_preserved_in_auto_stash
printf 'ok - git-pull-latest regression checks\n'
