#!/usr/bin/env bash
#
# Install the dependencies the dotfiles themselves need, on Arch Linux.
# Idempotent — safe to re-run. The package list lives in packages.txt; for the
# broader DevOps toolchain see install-tools.sh.
#
# pacman runs without --noconfirm, so it lists what it will install and asks
# once. It also upgrades the system (-Syu): Arch does not support installing
# new packages against a stale package database (partial upgrades).

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ "$(id -u)" -eq 0 ]; then
    echo "Run this as your normal user, not root; it calls sudo where needed." >&2
    exit 1
fi

# read_list <file> — print the package names in a list file, without comments.
read_list() { sed -e 's/#.*//' -e 's/[[:space:]]*$//' -e '/^$/d' "$1"; }

echo "Installing dotfiles dependencies..."
mapfile -t pkgs < <(read_list "$HERE/packages.txt")
sudo pacman -Syu --needed "${pkgs[@]}"

# JetBrainsMono Nerd Font comes from ttf-jetbrains-mono-nerd above. Verify it,
# because a missing family is substituted by fontconfig without any diagnostic
# and Alacritty then renders tofu boxes for every Nerd/Powerline glyph.
fc-cache -f > /dev/null
if fc-list 2>/dev/null | grep -q "JetBrainsMono Nerd Font Mono"; then
    echo "JetBrainsMono Nerd Font installed."
else
    echo "Warning: 'JetBrainsMono Nerd Font Mono' not found after installing ttf-jetbrains-mono-nerd." >&2
fi

# fzf — from Git, the same as on Ubuntu: .zshrc sources ~/.fzf.zsh, and the
# nvim fzf plugin is declared with dir ~/.fzf. A pacman fzf is harmless
# (.zshrc puts ~/.fzf/bin first on PATH) but redundant.
if [ -d "$HOME/.fzf" ]; then
    echo "~/.fzf already exists; updating..."
    git -C "$HOME/.fzf" pull --ff-only || true
    "$HOME/.fzf/install" --all
else
    echo "Installing fzf from Git..."
    git clone --depth 1 https://github.com/junegunn/fzf.git "$HOME/.fzf"
    "$HOME/.fzf/install" --all
fi

echo ""
echo "Dependencies installed."
