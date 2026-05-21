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
DEFAULT_SYSTEM_BIN="/usr/local/bin"
USER_BIN="${BASH_GIT_SIMPLIFIED_USER_BIN:-$HOME/.local/bin}"

# Check if scripts directory exists
if [ ! -d "$SCRIPTS_DIR" ]; then
    print_error "Scripts directory not found: $SCRIPTS_DIR"
    exit 1
fi

# Detect previously-used installation method
detect_method() {
    # Detect symlinked install: any git-* symlink pointing to our scripts dir
    if command -v find >/dev/null 2>&1; then
        for bin in "$DEFAULT_SYSTEM_BIN" "$USER_BIN"; do
            [ -d "$bin" ] || continue
            while IFS= read -r -d '' link; do
                if [ -L "$link" ]; then
                    target=$(readlink -f "$link" 2>/dev/null || true)
                    case "$target" in
                        "$SCRIPTS_DIR"/*)
                            echo "symlink"; return 0 ;;
                    esac
                fi
            done < <(find "$bin" -maxdepth 1 -type l -name 'git-*' -print0 2>/dev/null)
        done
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

# Resolve target dir and method
REQUESTED_METHOD=${1:-auto}
DEST_DIR=""
METHOD=""

# Helper to check write access
can_write_dir() {
    local d="$1"
    [ -d "$d" ] && [ -w "$d" ]
}

ensure_dir_writable() {
    local d="$1"
    mkdir -p "$d" || {
        print_error "Could not create destination directory: $d"
        exit 1
    }
    can_write_dir "$d" || {
        print_error "Destination directory is not writable: $d"
        print_error "Choose a user-writable destination with BASH_GIT_SIMPLIFIED_USER_BIN or BASH_GIT_SIMPLIFIED_DEST_DIR."
        exit 1
    }
}

ensure_user_bin_on_path() {
    [ "$DEST_DIR" = "$USER_BIN" ] || return 0

    # Determine shell config file
    if [ -n "$ZSH_VERSION" ]; then
        SHELL_CONFIG="$HOME/.zshrc"
    elif [ -n "$BASH_VERSION" ]; then
        SHELL_CONFIG="$HOME/.bashrc"
    else
        SHELL_CONFIG="$HOME/.profile"
    fi

    if ! echo ":$PATH:" | grep -q ":$USER_BIN:"; then
        print_status "Adding $USER_BIN to PATH in $SHELL_CONFIG"
        mkdir -p "$(dirname "$SHELL_CONFIG")"
        {
            echo ""
            echo "# bash-git-simplified (user install)"
            echo "export PATH=\"\$PATH:$USER_BIN\""
        } >> "$SHELL_CONFIG"
        print_status "Please restart your shell or run: source $SHELL_CONFIG"
    fi
}

if [ "$REQUESTED_METHOD" = "auto" ]; then
    DETECTED_METHOD=$(detect_method)
    if [ -n "$DETECTED_METHOD" ]; then
        METHOD="$DETECTED_METHOD"
        print_status "Detected existing installation method: $METHOD"
        if [ "$METHOD" = "symlink" ]; then
            # Try to infer which bin dir was used previously
            if [ -d "$DEFAULT_SYSTEM_BIN" ] && find "$DEFAULT_SYSTEM_BIN" -maxdepth 1 -type l -name 'git-*' -exec sh -c 'readlink -f "$1" 2>/dev/null | grep -q "$2"' _ {} "$SCRIPTS_DIR" \; -print -quit | grep -q .; then
                if can_write_dir "$DEFAULT_SYSTEM_BIN"; then
                    DEST_DIR="$DEFAULT_SYSTEM_BIN"
                else
                    print_warning "Existing system install detected in $DEFAULT_SYSTEM_BIN, but it is not writable."
                    print_warning "Installing user-local symlinks instead; remove the system install manually if it shadows $USER_BIN."
                    DEST_DIR="$USER_BIN"
                fi
            elif [ -d "$USER_BIN" ] && find "$USER_BIN" -maxdepth 1 -type l -name 'git-*' -exec sh -c 'readlink -f "$1" 2>/dev/null | grep -q "$2"' _ {} "$SCRIPTS_DIR" \; -print -quit | grep -q .; then
                DEST_DIR="$USER_BIN"
            else
                DEST_DIR="$USER_BIN"
            fi
        else
            # PATH method doesn't need a dest dir
            DEST_DIR=""
        fi
    else
        # Default to user-local symlinks. This installer never invokes sudo.
        METHOD="symlink"
        DEST_DIR="$USER_BIN"
        print_status "No existing installation detected; selecting $METHOD to $DEST_DIR"
    fi
else
    METHOD="$REQUESTED_METHOD"
    # Default destination for explicit methods
    case "$METHOD" in
        symlink|copy)
            DEST_DIR="${BASH_GIT_SIMPLIFIED_DEST_DIR:-$USER_BIN}"
            ;;
        path)
            DEST_DIR=""
            ;;
        *)
            ;;
    esac
fi

print_status "Installing bash-git-simplified scripts using method: $METHOD${DEST_DIR:+ (to $DEST_DIR)}"

case "$METHOD" in
    "symlink")
        # Ensure destination exists
        if [ -z "$DEST_DIR" ]; then DEST_DIR="$USER_BIN"; fi
        ensure_dir_writable "$DEST_DIR"
        print_status "Creating symlinks in $DEST_DIR"
        
        # Prune stale symlinks that pointed to this repo's scripts
        print_status "Pruning stale symlinks in $DEST_DIR..."
        if command -v find >/dev/null 2>&1; then
            while IFS= read -r -d '' link; do
                target=$(readlink -f "$link" 2>/dev/null || true)
                case "$target" in
                    "$SCRIPTS_DIR"/*)
                        if [ ! -e "$target" ]; then
                            print_status "Removing stale symlink $(basename "$link")"
                            rm -f "$link"
                        fi
                        ;;
                esac
            done < <(find "$DEST_DIR" -maxdepth 1 -type l -name 'git-*' -print0 2>/dev/null)
        fi

        # Create/refresh symlinks
        for script in "$SCRIPTS_DIR"/git-*; do
            script_name=$(basename "$script")
            print_status "Creating symlink for $script_name"
            ln -sf "$script" "$DEST_DIR/$script_name"
        done
        
        print_status "Symlinks created successfully!"
        ensure_user_bin_on_path
        ;;
        
    "copy")
        # Ensure destination exists
        if [ -z "$DEST_DIR" ]; then DEST_DIR="$USER_BIN"; fi
        ensure_dir_writable "$DEST_DIR"
        print_status "Copying scripts to $DEST_DIR"
        
        # Copy/refresh scripts
        for script in "$SCRIPTS_DIR"/git-*; do
            script_name=$(basename "$script")
            print_status "Copying $script_name"
            install -m 0755 "$script" "$DEST_DIR/$script_name"
        done
        
        print_status "Scripts copied successfully!"
        ensure_user_bin_on_path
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
            {
                echo ""
                echo "# bash-git-simplified scripts"
                echo "$PATH_LINE"
            } >> "$SHELL_CONFIG"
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
