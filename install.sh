#!/bin/bash

# install.sh: Install bash-git-simplified scripts
# Usage: ./install.sh [install_method]
# Methods: symlink (default), copy, path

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

# Installation method
METHOD=${1:-symlink}

print_status "Installing bash-git-simplified scripts using method: $METHOD"

case "$METHOD" in
    "symlink")
        print_status "Creating symlinks in /usr/local/bin/ (requires sudo)"
        
        # Check if /usr/local/bin exists
        if [ ! -d "/usr/local/bin" ]; then
            print_error "/usr/local/bin does not exist"
            exit 1
        fi
        
        # Create symlinks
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
        
        # Copy scripts
        for script in "$SCRIPTS_DIR"/git-*; do
            script_name=$(basename "$script")
            print_status "Copying $script_name"
            sudo cp "$script" "/usr/local/bin/$script_name"
            sudo chmod +x "/usr/local/bin/$script_name"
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
        echo "Available methods: symlink, copy, path"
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