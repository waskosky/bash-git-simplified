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
USER_BIN="$HOME/.local/bin"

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

# Helper to choose sudo if needed
SUDO=""
if [ "$(id -u)" != "0" ] && command -v sudo >/dev/null 2>&1; then
    SUDO="sudo"
fi

if [ "$REQUESTED_METHOD" = "auto" ]; then
    DETECTED_METHOD=$(detect_method)
    if [ -n "$DETECTED_METHOD" ]; then
        METHOD="$DETECTED_METHOD"
        print_status "Detected existing installation method: $METHOD"
        if [ "$METHOD" = "symlink" ]; then
            # Try to infer which bin dir was used previously
            if [ -d "$DEFAULT_SYSTEM_BIN" ] && find "$DEFAULT_SYSTEM_BIN" -maxdepth 1 -type l -name 'git-*' -exec sh -c 'readlink -f "$1" 2>/dev/null | grep -q "$2"' _ {} "$SCRIPTS_DIR" \; -print -quit | grep -q .; then
                DEST_DIR="$DEFAULT_SYSTEM_BIN"
            elif [ -d "$USER_BIN" ] && find "$USER_BIN" -maxdepth 1 -type l -name 'git-*' -exec sh -c 'readlink -f "$1" 2>/dev/null | grep -q "$2"' _ {} "$SCRIPTS_DIR" \; -print -quit | grep -q .; then
                DEST_DIR="$USER_BIN"
            else
                DEST_DIR="$DEFAULT_SYSTEM_BIN"
            fi
        else
            # PATH method doesn't need a dest dir
            DEST_DIR="$DEFAULT_SYSTEM_BIN"
        fi
    else
        # Pick best default: system symlinks if writable (with/without sudo), else user copy
        if [ -d "$DEFAULT_SYSTEM_BIN" ] && ( can_write_dir "$DEFAULT_SYSTEM_BIN" || [ -n "$SUDO" ] ); then
            METHOD="symlink"
            DEST_DIR="$DEFAULT_SYSTEM_BIN"
        else
            METHOD="copy"
            DEST_DIR="$USER_BIN"
        fi
        print_status "No existing installation detected; selecting $METHOD to $DEST_DIR"
    fi
else
    METHOD="$REQUESTED_METHOD"
    # Default destination for explicit methods
    case "$METHOD" in
        symlink|copy)
            DEST_DIR="$DEFAULT_SYSTEM_BIN"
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
        if [ -z "$DEST_DIR" ]; then DEST_DIR="$DEFAULT_SYSTEM_BIN"; fi
        if [ ! -d "$DEST_DIR" ]; then
            if [ "$DEST_DIR" = "$USER_BIN" ]; then
                mkdir -p "$DEST_DIR"
            else
                if [ -n "$SUDO" ]; then $SUDO mkdir -p "$DEST_DIR"; else print_error "$DEST_DIR does not exist and cannot be created without sudo"; exit 1; fi
            fi
        fi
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
                            if [ -n "$SUDO" ] && [ ! -w "$DEST_DIR" ]; then $SUDO rm -f "$link"; else rm -f "$link"; fi
                        fi
                        ;;
                esac
            done < <(find "$DEST_DIR" -maxdepth 1 -type l -name 'git-*' -print0 2>/dev/null)
        fi

        # Create/refresh symlinks
        for script in "$SCRIPTS_DIR"/git-*; do
            script_name=$(basename "$script")
            print_status "Creating symlink for $script_name"
            if [ -n "$SUDO" ] && [ ! -w "$DEST_DIR" ]; then $SUDO ln -sf "$script" "$DEST_DIR/$script_name"; else ln -sf "$script" "$DEST_DIR/$script_name"; fi
        done
        
        print_status "Symlinks created successfully!"
        ;;
        
    "copy")
        # Ensure destination exists
        if [ -z "$DEST_DIR" ]; then DEST_DIR="$DEFAULT_SYSTEM_BIN"; fi
        if [ ! -d "$DEST_DIR" ]; then
            if [ "$DEST_DIR" = "$USER_BIN" ]; then
                mkdir -p "$DEST_DIR"
            else
                if [ -n "$SUDO" ]; then $SUDO mkdir -p "$DEST_DIR"; else print_error "$DEST_DIR does not exist and cannot be created without sudo"; exit 1; fi
            fi
        fi
        print_status "Copying scripts to $DEST_DIR"
        
        # Copy/refresh scripts
        for script in "$SCRIPTS_DIR"/git-*; do
            script_name=$(basename "$script")
            print_status "Copying $script_name"
            if [ -n "$SUDO" ] && [ ! -w "$DEST_DIR" ]; then $SUDO install -m 0755 "$script" "$DEST_DIR/$script_name"; else install -m 0755 "$script" "$DEST_DIR/$script_name"; fi
        done
        
        print_status "Scripts copied successfully!"
        
        # If installing to user bin, ensure it's on PATH
        if [ "$DEST_DIR" = "$USER_BIN" ]; then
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
                echo "" >> "$SHELL_CONFIG"
                echo "# bash-git-simplified (user install)" >> "$SHELL_CONFIG"
                echo "export PATH=\"\$PATH:$USER_BIN\"" >> "$SHELL_CONFIG"
                print_status "Please restart your shell or run: source $SHELL_CONFIG"
            fi
        fi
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
