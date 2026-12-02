#!/usr/bin/env bash
#
# Install the dependencies the dotfiles themselves need, on macOS.
# Idempotent — safe to re-run. The package list lives in Brewfile; for the
# DevOps toolchain see install-tools.sh. Runs on the bash 3.2 macOS ships.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Homebrew is a prerequisite rather than something this script installs: its
# installer is a remote script that runs with sudo, so run it yourself, once.
if ! command -v brew &> /dev/null; then
    for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
        [ -x "$b" ] && eval "$("$b" shellenv)" && break
    done
fi
if ! command -v brew &> /dev/null; then
    echo "Homebrew is not installed. Install it first (see https://brew.sh):" >&2
    echo '  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"' >&2
    exit 1
fi
BREW_PREFIX="$(brew --prefix)"

echo "Installing dotfiles dependencies..."
brew bundle --file="$HERE/Brewfile"

# tmux-256color terminfo. tmux.conf sets default-terminal to tmux-256color, but
# the ncurses that ships with macOS (5.7) has no such entry, so programs inside
# tmux fail with "unknown terminal". Export it from Homebrew's ncurses and
# compile it with the system tic into ~/.terminfo, which every ncurses reads.
if infocmp tmux-256color &> /dev/null; then
    echo "tmux-256color terminfo already present."
else
    ti_tmp="$(mktemp)"
    "$BREW_PREFIX/opt/ncurses/bin/infocmp" -x tmux-256color > "$ti_tmp"
    /usr/bin/tic -x -o "$HOME/.terminfo" "$ti_tmp"
    rm -f "$ti_tmp"
    echo "Installed tmux-256color terminfo to ~/.terminfo."
fi

# pynvim for deoplete. Homebrew's Python refuses `pip install` into itself
# (PEP 668), so give Neovim its own venv. init.vim prefers this interpreter
# when it exists.
NVIM_VENV="$HOME/.local/share/nvim/venv"
if [ -x "$NVIM_VENV/bin/python3" ] && "$NVIM_VENV/bin/python3" -c 'import pynvim' 2> /dev/null; then
    echo "pynvim venv already present."
else
    echo "Creating the Neovim Python venv with pynvim..."
    "$BREW_PREFIX/opt/python@3.13/bin/python3.13" -m venv "$NVIM_VENV"
    "$NVIM_VENV/bin/pip" install --quiet --upgrade pip pynvim
fi

# fzf — from Git, the same as on Linux: .zshrc sources ~/.fzf.zsh, and the nvim
# fzf plugin is declared with dir ~/.fzf.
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
