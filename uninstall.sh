#!/bin/bash

# uninstall.sh: Uninstall bash-git-simplified scripts
# Usage: ./uninstall.sh

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

print_status() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

print_status "Uninstalling bash-git-simplified scripts"

# Script names
SCRIPTS=(
    "git-backup-work"
    "git-clean-start" 
    "git-new-branch"
    "git-pull-latest"
    "git-reset-to-branch"
    "git-safe-push"
    "git-sync-upstream"
    "git-undo-commit"
    "git-reset-wipe"
)

# Remove from /usr/local/bin if they exist
print_status "Checking /usr/local/bin for scripts..."
REMOVED_COUNT=0

for script in "${SCRIPTS[@]}"; do
    if [ -f "/usr/local/bin/$script" ] || [ -L "/usr/local/bin/$script" ]; then
        print_status "Removing /usr/local/bin/$script"
        sudo rm -f "/usr/local/bin/$script"
        ((REMOVED_COUNT++))
    fi
done

if [ $REMOVED_COUNT -gt 0 ]; then
    print_status "Removed $REMOVED_COUNT scripts from /usr/local/bin"
else
    print_status "No scripts found in /usr/local/bin"
fi

# Check shell config files for PATH modifications
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS_DIR="$SCRIPT_DIR/scripts"

for config_file in "$HOME/.bashrc" "$HOME/.zshrc" "$HOME/.profile"; do
    if [ -f "$config_file" ] && grep -q "$SCRIPTS_DIR" "$config_file"; then
        print_warning "Found PATH entry in $config_file"
        print_warning "Please manually remove the line containing: $SCRIPTS_DIR"
    fi
done

print_status "Uninstall complete!"
print_status "You may need to restart your shell or reload your shell configuration."
