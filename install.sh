#!/bin/bash

# install.sh: Install bash-git-simplified scripts
# Usage: ./install.sh [install_method]
# Methods: auto (default), symlink, copy, path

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

# Get script directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS_DIR="$SCRIPT_DIR/scripts"

# Check if scripts directory exists
if [ ! -d "$SCRIPTS_DIR" ]; then
    print_error "Scripts directory not found: $SCRIPTS_DIR"
    exit 1
fi

# Detect previously-used installation method
detect_method() {
    # Detect symlinked install: any /usr/local/bin/git-* symlink pointing to our scripts dir
    if command -v find >/dev/null 2>&1; then
        while IFS= read -r -d '' link; do
            if [ -L "$link" ]; then
                target=$(readlink -f "$link" 2>/dev/null || true)
                case "$target" in
                    "$SCRIPTS_DIR"/*)
                        echo "symlink"; return 0 ;;
                esac
            fi
        done < <(find /usr/local/bin -maxdepth 1 -type l -name 'git-*' -print0 2>/dev/null)
    fi

    # Detect PATH-based install: scripts dir present in PATH or in shell config
    if echo ":$PATH:" | grep -q ":$SCRIPTS_DIR:"; then
        echo "path"; return 0
    fi
    for cf in "$HOME/.bashrc" "$HOME/.zshrc" "$HOME/.profile"; do
        if [ -f "$cf" ] && grep -q "$SCRIPTS_DIR" "$cf" 2>/dev/null; then
            echo "path"; return 0
        fi
    done

    # Unknown
    echo ""
}

# Installation method
REQUESTED_METHOD=${1:-auto}
if [ "$REQUESTED_METHOD" = "auto" ]; then
    DETECTED_METHOD=$(detect_method)
    if [ -n "$DETECTED_METHOD" ]; then
        METHOD="$DETECTED_METHOD"
        print_status "Detected existing installation method: $METHOD"
    else
        METHOD="symlink"
        print_status "No existing installation detected; defaulting to: $METHOD"
    fi
else
    METHOD="$REQUESTED_METHOD"
fi

print_status "Installing bash-git-simplified scripts using method: $METHOD"

case "$METHOD" in
    "symlink")
        print_status "Creating symlinks in /usr/local/bin/ (requires sudo)"
        
        # Check if /usr/local/bin exists
        if [ ! -d "/usr/local/bin" ]; then
            print_error "/usr/local/bin does not exist"
            exit 1
        fi
        
        # Prune stale symlinks that pointed to this repo's scripts
        print_status "Pruning stale symlinks in /usr/local/bin..."
        if command -v find >/dev/null 2>&1; then
            while IFS= read -r -d '' link; do
                target=$(readlink -f "$link" 2>/dev/null || true)
                case "$target" in
                    "$SCRIPTS_DIR"/*)
                        if [ ! -e "$target" ]; then
                            print_status "Removing stale symlink $(basename "$link")"
                            sudo rm -f "$link"
                        fi
                        ;;
                esac
            done < <(find /usr/local/bin -maxdepth 1 -type l -name 'git-*' -print0 2>/dev/null)
        fi

        # Create/refresh symlinks
        for script in "$SCRIPTS_DIR"/git-*; do
            script_name=$(basename "$script")
            print_status "Creating symlink for $script_name"
            sudo ln -sf "$script" "/usr/local/bin/$script_name"
        done
        
        print_status "Symlinks created successfully!"
        ;;
        
    "copy")
        print_status "Copying scripts to /usr/local/bin/ (requires sudo)"
        
        # Check if /usr/local/bin exists
        if [ ! -d "/usr/local/bin" ]; then
            print_error "/usr/local/bin does not exist"
            exit 1
        fi
        
        # Copy/refresh scripts
        for script in "$SCRIPTS_DIR"/git-*; do
            script_name=$(basename "$script")
            print_status "Copying $script_name"
            sudo install -m 0755 "$script" "/usr/local/bin/$script_name"
        done
        
        print_status "Scripts copied successfully!"
        ;;
        
    "path")
        print_status "Adding scripts directory to PATH"
        
        # Determine shell config file
        if [ -n "$ZSH_VERSION" ]; then
            SHELL_CONFIG="$HOME/.zshrc"
        elif [ -n "$BASH_VERSION" ]; then
            SHELL_CONFIG="$HOME/.bashrc"
        else
            SHELL_CONFIG="$HOME/.profile"
        fi
        
        # Add to PATH in shell config
        PATH_LINE="export PATH=\"\$PATH:$SCRIPTS_DIR\""
        
        if grep -q "$SCRIPTS_DIR" "$SHELL_CONFIG" 2>/dev/null; then
            print_warning "Scripts directory already in PATH configuration"
        else
            echo "" >> "$SHELL_CONFIG"
            echo "# bash-git-simplified scripts" >> "$SHELL_CONFIG"
            echo "$PATH_LINE" >> "$SHELL_CONFIG"
            print_status "Added to $SHELL_CONFIG"
        fi
        
        print_status "Please restart your shell or run: source $SHELL_CONFIG"
        ;;
        
    *)
        print_error "Unknown installation method: $METHOD"
        echo "Available methods: auto, symlink, copy, path"
        exit 1
        ;;
esac

print_status "Installation complete!"
print_status ""
print_status "Available commands:"
for script in "$SCRIPTS_DIR"/git-*; do
    script_name=$(basename "$script")
    echo "  $script_name"
done

print_status ""
print_status "Run any command without arguments to see usage information."
