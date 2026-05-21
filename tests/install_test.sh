#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

fail() {
  printf 'not ok - %s\n' "$*" >&2
  exit 1
}

test_auto_install_is_user_local_without_sudo() {
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$tmp_dir"' RETURN

  mkdir -p "$tmp_dir/bin" "$tmp_dir/home"
  cat >"$tmp_dir/bin/sudo" <<EOF
#!/usr/bin/env bash
printf '%s\n' "sudo \$*" >> "$tmp_dir/sudo.log"
exit 89
EOF
  chmod +x "$tmp_dir/bin/sudo"

  (
    export HOME="$tmp_dir/home"
    export PATH="$tmp_dir/bin:$PATH"

    set +e
    bash "$ROOT_DIR/install.sh" >"$tmp_dir/install.out" 2>&1
    status=$?
    set -e

    [[ "$status" -eq 0 ]] || fail "install.sh auto should succeed without sudo"
    [[ ! -e "$tmp_dir/sudo.log" ]] || fail "install.sh auto must not invoke sudo"
    [[ -L "$HOME/.local/bin/git-backup-work" ]] \
      || fail "install.sh auto should create user-local symlinks"
    grep -q "$HOME/.local/bin" "$HOME/.bashrc" \
      || fail "install.sh should add user-local bin to PATH configuration"
  )
}

test_auto_install_is_user_local_without_sudo
printf 'ok - bash-git-simplified install regression checks\n'
