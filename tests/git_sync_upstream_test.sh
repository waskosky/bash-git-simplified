#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT_DIR/scripts/git-sync-upstream"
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

setup_upstream_repo() {
  local tmp_dir="$1"

  "$REAL_GIT" init --bare "$tmp_dir/upstream.git" >/dev/null
  "$REAL_GIT" clone "$tmp_dir/upstream.git" "$tmp_dir/work" >/dev/null 2>&1

  (
    cd "$tmp_dir/work"
    "$REAL_GIT" remote rename origin upstream
    "$REAL_GIT" config user.name Test
    "$REAL_GIT" config user.email test@example.com
    printf 'one\n' > file.txt
    "$REAL_GIT" add file.txt
    "$REAL_GIT" commit -m initial >/dev/null
    "$REAL_GIT" branch -M main
    "$REAL_GIT" push -u upstream main >/dev/null 2>&1
  )
}

test_missing_upstream_branch_does_not_stash_or_hide_work() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$tmp_dir"' RETURN

  setup_upstream_repo "$tmp_dir"

  (
    cd "$tmp_dir/work"
    "$REAL_GIT" checkout -b local-only >/dev/null 2>&1
    printf 'two\n' >> file.txt

    set +e
    "$SCRIPT" upstream local-only >"$tmp_dir/sync.out" 2>&1
    status=$?
    set -e

    [[ "$status" -ne 0 ]] || fail "syncing a missing upstream branch should fail"
    [[ "$("$REAL_GIT" status --porcelain)" == " M file.txt" ]] \
      || fail "missing upstream branch should leave local work in the working tree"
    [[ -z "$("$REAL_GIT" stash list)" ]] \
      || fail "missing upstream branch should not create an auto-stash"

    assert_contains "Branch 'local-only' does not exist on upstream" "$tmp_dir/sync.out"
    assert_contains "Next actions:" "$tmp_dir/sync.out"
    assert_contains "git branch -r" "$tmp_dir/sync.out"
  )
}

test_existing_stash_is_not_popped_when_no_new_sync_stash_was_created() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$tmp_dir"' RETURN

  setup_upstream_repo "$tmp_dir"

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

    PATH="$tmp_dir/bin:$PATH" "$SCRIPT" upstream main >"$tmp_dir/sync.out" 2>&1

    [[ "$("$REAL_GIT" rev-parse refs/stash)" == "$original_stash" ]] \
      || fail "sync should not pop an older stash when it did not create a new stash"
    [[ -z "$("$REAL_GIT" status --porcelain)" ]] \
      || fail "older stash should remain stashed instead of being restored to the worktree"

    assert_not_contains "Restoring your stashed changes" "$tmp_dir/sync.out"
  )
}

test_missing_upstream_branch_does_not_stash_or_hide_work
test_existing_stash_is_not_popped_when_no_new_sync_stash_was_created
printf 'ok - git-sync-upstream regression checks\n'
