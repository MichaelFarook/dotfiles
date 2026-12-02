#!/bin/bash
#
# Install the dependencies the dotfiles themselves need, on Ubuntu/Debian.
# Non-interactive and idempotent — safe to re-run. For the broader DevOps
# toolchain (terraform, aws, kubectl, ...) see install-tools.sh.

set -e

echo "Installing dotfiles dependencies..."

# Update package list
sudo apt update

# Required packages. (dircolors is part of coreutils and is intentionally not
# listed here — it is not a standalone apt package.)
sudo apt install -y \
    zsh \
    neovim \
    tmux \
    curl \
    git \
    unzip \
    fontconfig \
    ncurses-term \
    zsh-syntax-highlighting

# unzip and fontconfig are needed by the Nerd Font step below. ncurses-term
# provides the 'alacritty' terminfo entry: without it Alacritty cannot export
# TERM=alacritty and downgrades to TERM=xterm-256color, losing the capabilities
# (undercurl, styled underlines) that the entry describes.

# Make sure every XDG user dir (Desktop, Documents, Pictures, ...) exists before
# Alacritty runs. The snap's bin/desktop-launch wrapper, on every launch
# (including `alacritty --version` below), checks those dirs. If any one is
# missing it runs its "create links" step, which for each dir does
# `rmdir $HOME/X; ln -s $REALHOME/X $HOME/X`. In a classic snap $HOME equals
# $REALHOME, so every EMPTY user dir is replaced by a symlink to itself
# (Desktop -> /home/you/Desktop), and file managers show it as a broken link.
# Non-empty dirs survive only because rmdir fails on them.
if [ -f "$HOME/.config/user-dirs.dirs" ]; then
    while IFS= read -r xdg_dir; do
        [ -L "$xdg_dir" ] && [ "$(readlink "$xdg_dir")" = "$xdg_dir" ] && rm "$xdg_dir"
        mkdir -p "$xdg_dir"
    done < <(sed -n 's/^XDG_[A-Z]*_DIR="\(.*\)"$/\1/p' "$HOME/.config/user-dirs.dirs" \
             | sed "s#\$HOME#$HOME#")
fi

# Alacritty — the config in alacritty/alacritty.toml targets 0.17.x, which is
# newer than the apt/PPA builds, so install the classic snap. Kept here (not in
# install-tools.sh) because the terminal is a dotfiles dependency, not part of
# the optional DevOps toolchain.
if command -v alacritty &> /dev/null; then
    echo "alacritty already installed."
elif command -v snap &> /dev/null; then
    echo "Installing Alacritty from the classic snap..."
    sudo snap install alacritty --classic
    hash -r 2>/dev/null || true
else
    echo "Warning: snapd is unavailable, so Alacritty was not installed."
    echo "Install it manually from https://github.com/alacritty/alacritty/releases"
fi

# Report what actually resolves on PATH, and flag the two failure modes seen in
# practice: a distro package shadowing the snap, and a version below 0.13, which
# predates TOML support and therefore ignores alacritty.toml completely — the
# terminal then looks unconfigured even though scripts/link.sh linked the file.
if command -v alacritty &> /dev/null; then
    alacritty_path="$(command -v alacritty)"
    alacritty_ver="$(alacritty --version 2>/dev/null | awk '{print $2}')"
    echo "alacritty resolves to $alacritty_path (version ${alacritty_ver:-unknown})."
    if dpkg -l alacritty 2>/dev/null | grep -q '^ii'; then
        echo "Warning: the apt 'alacritty' package is installed and may shadow the"
        echo "snap on PATH. Remove it with: sudo apt remove alacritty"
    fi
    if [ -n "$alacritty_ver" ] \
       && [ "$(printf '%s\n0.13.0\n' "$alacritty_ver" | sort -V | head -1)" != "0.13.0" ]; then
        echo "Warning: version $alacritty_ver predates TOML support, which arrived in"
        echo "0.13, so alacritty/alacritty.toml is ignored entirely. Replace this build:"
        echo "  sudo snap install alacritty --classic   # then remove the older one"
    fi
fi

# JetBrainsMono Nerd Font — the family named in alacritty/alacritty.toml, and the
# source of the Powerline separators and Nerd glyphs used by the zsh prompt, the
# tmux status line and vim-airline. This is not cosmetic housekeeping: a missing
# font family is substituted by fontconfig without any diagnostic, so Alacritty
# renders in DejaVu Sans Mono with tofu boxes for every glyph and looks entirely
# unconfigured even though the config parsed and applied correctly.
#
# Only the four Mono-variant styles the config references are installed, out of
# the 98 files in the archive, keeping ~/.local/share/fonts at ~10 MB.
FONT_DIR="$HOME/.local/share/fonts/JetBrainsMonoNerdFont"
FONT_STYLES=(Regular Bold Italic BoldItalic)
if fc-list 2>/dev/null | grep -q "JetBrainsMono Nerd Font Mono"; then
    echo "JetBrainsMono Nerd Font already installed."
else
    echo "Installing JetBrainsMono Nerd Font..."
    font_tmp="$(mktemp -d)"
    if curl -fsSL -o "$font_tmp/JetBrainsMono.zip" \
        https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip
    then
        mkdir -p "$FONT_DIR"
        for style in "${FONT_STYLES[@]}"; do
            unzip -qo "$font_tmp/JetBrainsMono.zip" \
                "JetBrainsMonoNerdFontMono-${style}.ttf" -d "$FONT_DIR"
        done
        fc-cache -f "$FONT_DIR" > /dev/null
        echo "Installed JetBrainsMono Nerd Font to $FONT_DIR."
    else
        # The unpatched apt family keeps text legible, but every private-use
        # glyph in the prompt, status line and airline still renders as tofu.
        echo "Warning: could not download the Nerd Font from GitHub."
        echo "Falling back to the apt package, which has no Nerd/Powerline glyphs."
        sudo apt install -y fonts-jetbrains-mono || true
        echo "Set font.normal.family to 'JetBrains Mono' in alacritty/alacritty.toml,"
        echo "or re-run this script once network access is available."
    fi
    rm -rf "$font_tmp"
fi

# fzf — install from Git only. The apt package ships an old binary (0.29) whose
# shell integration passes `--min-height 20+`, which that binary cannot parse,
# breaking Ctrl-R history search ("not a valid integer: 20+").
if dpkg -l fzf 2>/dev/null | grep -q '^ii'; then
    echo "Warning: the apt 'fzf' package is installed and will shadow the Git"
    echo "install on PATH. Remove it with: sudo apt remove fzf"
fi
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
