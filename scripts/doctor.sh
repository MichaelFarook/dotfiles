#!/usr/bin/env bash
#
# doctor.sh — verify that what this repository configures is what the machine
# actually runs. Read-only: it changes nothing and never uses sudo.
#
# Usage:
#   scripts/doctor.sh
#
# Exit status: 0 when every check passes, 1 when any check fails. Warnings do
# not affect the exit status.
#
# Every check here exists because the corresponding failure is silent. A missing
# font family is substituted by fontconfig, a stale $SHELL is inherited from the
# session rather than /etc/passwd, and a missing terminfo entry is downgraded —
# none of them print anything, so the terminal simply looks unconfigured with no
# indication of why.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export DOTFILES="${DOTFILES:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

# Fix hints name the package manager of this machine. On Arch the terminfo
# entries ship in ncurses (always installed); on Ubuntu in ncurses-term; on
# macOS the dependencies script compiles tmux-256color into ~/.terminfo.
if [ "$(uname -s)" = Darwin ]; then
    os=macos
    deps_script="scripts/macos/install-dependencies.sh"
    terminfo_fix="$deps_script"
elif [ -r /etc/os-release ] && grep -qE '^(ID|ID_LIKE)=.*arch' /etc/os-release; then
    os=arch
    deps_script="scripts/arch/install-dependencies.sh"
    terminfo_fix="sudo pacman -S ncurses"
else
    os=ubuntu
    deps_script="scripts/ubuntu/install-dependencies.sh"
    terminfo_fix="sudo apt install ncurses-term"
fi

fails=0
warns=0

pass() { printf '  \033[0;32m[ ok ]\033[0m %s\n' "$*"; }
warn() { printf '  \033[0;33m[warn]\033[0m %s\n' "$*"; warns=$((warns + 1)); }
fail() { printf '  \033[0;31m[fail]\033[0m %s\n' "$*"; fails=$((fails + 1)); }
note() { printf '         %s\n' "$*"; }
section() { printf '\n\033[1;35m%s\033[0m\n' "$*"; }

# ---------------------------------------------------------------------------
section "Symlinks"
# ---------------------------------------------------------------------------
# Each config must be a symlink that resolves back into this clone. A plain file
# in place of a symlink is the failure to catch: it keeps working while silently
# diverging from the repository, so edits here stop reaching the machine.
check_link() {
    local link="$1" want="$2"
    if [ -L "$link" ]; then
        local got
        got="$(readlink -f "$link")"
        if [ "$got" = "$(readlink -f "$want")" ]; then
            pass "$link -> $want"
        else
            fail "$link resolves to $got, expected $want"
        fi
    elif [ -e "$link" ]; then
        fail "$link is a regular file, not a symlink into $DOTFILES (run ./install.sh --link-only)"
    else
        fail "$link is missing (run ./install.sh --link-only)"
    fi
}

check_link "$HOME/.zshenv"                            "$DOTFILES/zsh/.zshenv"
# Required in both places: zsh reads ~/.zshenv only while ZDOTDIR is unset, and
# $ZDOTDIR/.zshenv once it is set. See the comment in scripts/link.sh.
check_link "$XDG_CONFIG_HOME/zsh/.zshenv"             "$DOTFILES/zsh/.zshenv"
check_link "$XDG_CONFIG_HOME/zsh/.zshrc"              "$DOTFILES/zsh/.zshrc"
check_link "$XDG_CONFIG_HOME/zsh/aliases"             "$DOTFILES/zsh/aliases"
check_link "$XDG_CONFIG_HOME/zsh/external"            "$DOTFILES/zsh/external"
if [ "$os" = macos ]; then
    check_link "$XDG_CONFIG_HOME/ghostty/config"       "$DOTFILES/ghostty/config"
else
    check_link "$XDG_CONFIG_HOME/alacritty/alacritty.toml" "$DOTFILES/alacritty/alacritty.toml"
fi
check_link "$XDG_CONFIG_HOME/tmux/tmux.conf"          "$DOTFILES/tmux/tmux.conf"

# ~/.zshrc is inert while ~/.zshenv sets ZDOTDIR, because zsh then reads
# $ZDOTDIR/.zshrc and never $HOME/.zshrc. The fzf installer writes it anyway.
# It matters only as a decoy: it is the first place one looks when aliases are
# missing, and it is not the file in use.
if [ -e "$HOME/.zshrc" ] && [ ! -L "$HOME/.zshrc" ]; then
    warn "~/.zshrc exists but is not the file zsh reads (ZDOTDIR points at $XDG_CONFIG_HOME/zsh)"
    note "Harmless. The active file is $XDG_CONFIG_HOME/zsh/.zshrc."
fi

# ---------------------------------------------------------------------------
section "Shell"
# ---------------------------------------------------------------------------
zsh_path="$(command -v zsh || true)"
if [ -z "$zsh_path" ]; then
    fail "zsh is not installed (run $deps_script)"
else
    pass "zsh found at $zsh_path"
fi

# macOS has no getent; its user database answers through dscl.
if [ "$os" = macos ]; then
    passwd_shell="$(dscl . -read "/Users/$(id -un)" UserShell 2>/dev/null | awk '{print $2}')"
else
    passwd_shell="$(getent passwd "$(id -un)" | cut -d: -f7)"
fi
if [ -n "$zsh_path" ] && [ "$passwd_shell" = "$zsh_path" ]; then
    pass "login shell in /etc/passwd is $passwd_shell"
else
    fail "login shell is ${passwd_shell:-unknown}, expected ${zsh_path:-zsh}"
    note "Fix with: chsh -s ${zsh_path:-/usr/bin/zsh}"
fi

# The drift that makes a correct /etc/passwd irrelevant. A desktop session
# captures $SHELL once, at login; chsh afterwards does not update the running
# session, and every GUI program launched from it inherits the old value. Any
# terminal that derives its shell from $SHELL then starts bash — which is why
# tmux (default-shell pinned in tmux.conf) opened zsh while Alacritty did not.
session_shell="${SHELL:-}"
if [ -n "$session_shell" ] && [ -n "$passwd_shell" ] && [ "$session_shell" != "$passwd_shell" ]; then
    warn "\$SHELL in this session is $session_shell but /etc/passwd says $passwd_shell"
    note "The session predates the shell change. Log out and back in to clear it."
    note "Alacritty and tmux are unaffected: both pin zsh in their own config."
elif [ -n "$session_shell" ]; then
    pass "\$SHELL agrees with /etc/passwd ($session_shell)"
fi

if command -v systemctl &> /dev/null; then
    sd_shell="$(systemctl --user show-environment 2>/dev/null | sed -n 's/^SHELL=//p')"
    if [ -n "$sd_shell" ] && [ -n "$passwd_shell" ] && [ "$sd_shell" != "$passwd_shell" ]; then
        warn "the systemd user session exports SHELL=$sd_shell"
        note "This is what GUI-launched terminals inherit. Cleared by a full logout."
    fi
fi

if [ "$os" = macos ]; then

# ---------------------------------------------------------------------------
section "Ghostty"
# ---------------------------------------------------------------------------
# The macOS terminal. Homebrew disabled the Alacritty cask (not notarized).
if [ -d /Applications/Ghostty.app ] || [ -d "$HOME/Applications/Ghostty.app" ]; then
    pass "Ghostty.app is installed"
else
    fail "Ghostty.app is not installed (run $deps_script)"
fi

if grep -q '^command *= *' "$DOTFILES/ghostty/config" 2>/dev/null; then
    pass "ghostty/config pins the shell explicitly (command = ...)"
else
    fail "ghostty/config does not pin 'command'; windows will follow \$SHELL"
fi

# No fontconfig on macOS; the font cask installs the files into ~/Library/Fonts.
font_family="$(sed -n 's/^font-family *= *"\(.*\)"/\1/p' "$DOTFILES/ghostty/config" 2>/dev/null | head -1)"
if ls "$HOME/Library/Fonts/"JetBrainsMonoNerdFontMono-Regular.* /Library/Fonts/JetBrainsMonoNerdFontMono-Regular.* &> /dev/null; then
    pass "font '${font_family:-JetBrainsMono Nerd Font Mono}' is installed"
else
    fail "font '${font_family:-JetBrainsMono Nerd Font Mono}' is NOT installed; Ghostty falls back to its built-in font"
    note "Fix with: $deps_script"
fi

else

# ---------------------------------------------------------------------------
section "Alacritty"
# ---------------------------------------------------------------------------
if ! command -v alacritty &> /dev/null; then
    fail "alacritty is not on PATH (run $deps_script)"
else
    alacritty_ver="$(alacritty --version 2>/dev/null | awk '{print $2}')"
    pass "alacritty at $(command -v alacritty) (version ${alacritty_ver:-unknown})"
    if [ -n "$alacritty_ver" ] \
       && [ "$(printf '%s\n0.13.0\n' "$alacritty_ver" | sort -V | head -1)" != "0.13.0" ]; then
        fail "version $alacritty_ver predates TOML support, so alacritty.toml is ignored"
    fi
fi

# The pin that makes the $SHELL drift above harmless for new windows.
if grep -q '^\[terminal\.shell\]' "$DOTFILES/alacritty/alacritty.toml" 2>/dev/null; then
    pass "alacritty.toml pins the shell explicitly ([terminal.shell])"
else
    fail "alacritty.toml does not pin [terminal.shell]; windows will follow \$SHELL"
fi

# Read the family out of the config rather than assuming it, so the check keeps
# following the config if the font is ever changed.
font_family="$(sed -n '/^\[font\.normal\]/,/^\[/{s/^family *= *"\(.*\)"/\1/p;}' \
    "$DOTFILES/alacritty/alacritty.toml" 2>/dev/null | head -1)"
if [ -z "$font_family" ]; then
    warn "could not read font.normal.family from alacritty.toml"
elif ! command -v fc-match &> /dev/null; then
    warn "fontconfig is not installed, cannot verify the font '$font_family'"
else
    # Ask fontconfig to resolve the family and compare what comes back, rather
    # than searching the font list for the name. This tests the substitution
    # itself: when the family is absent fc-match still succeeds and quietly
    # answers with whatever it chose instead, which is the whole failure mode.
    # No pipe here on purpose — `... | grep -q` returns 141 under pipefail once
    # grep exits on its first match and fc-list is handed SIGPIPE.
    font_resolved="$(fc-match -f '%{family}' "$font_family" 2>/dev/null || true)"
    case "$font_resolved" in
        *"$font_family"*)
            pass "font '$font_family' is installed" ;;
        "")
            warn "fc-match returned nothing for '$font_family'" ;;
        *)
            fail "font '$font_family' is NOT installed; fontconfig substitutes '$font_resolved'"
            note "Alacritty gives no warning about this. Fix with: $deps_script" ;;
    esac
fi

fi

# ---------------------------------------------------------------------------
section "Terminfo"
# ---------------------------------------------------------------------------
# Ghostty ships its own terminfo inside the app bundle; only Alacritty needs one.
if [ "$os" != macos ]; then
    if infocmp alacritty &> /dev/null; then
        pass "'alacritty' terminfo entry present"
    else
        warn "'alacritty' terminfo entry missing; TERM downgrades to xterm-256color"
        note "Fix with: $terminfo_fix"
    fi
fi

if infocmp tmux-256color &> /dev/null; then
    pass "'tmux-256color' terminfo entry present (required by tmux.conf)"
else
    warn "'tmux-256color' terminfo entry missing; tmux may fall back to 8 colors"
    note "Fix with: $terminfo_fix"
fi

# ---------------------------------------------------------------------------
section "Runtime"
# ---------------------------------------------------------------------------
# The end-to-end check: start a real interactive zsh the way a terminal does and
# ask it whether the aliases are defined. This is what "my aliases do not work"
# means, and it passes only if .zshenv, ZDOTDIR, .zshrc and aliases all agree.
if [ -n "$zsh_path" ]; then
    if "$zsh_path" -ic 'alias k' &> /dev/null; then
        pass "aliases load in an interactive zsh (checked 'k')"
    else
        fail "aliases do NOT load in an interactive zsh"
        note "Debug with: zsh -ic 'alias k'"
    fi

    zsh_dotdir="$("$zsh_path" -ic 'printf %s "$ZDOTDIR"' 2>/dev/null)"
    if [ "$zsh_dotdir" = "$XDG_CONFIG_HOME/zsh" ]; then
        pass "ZDOTDIR resolves to $zsh_dotdir"
    else
        fail "ZDOTDIR is '${zsh_dotdir:-unset}', expected $XDG_CONFIG_HOME/zsh"
    fi

    zsh_dotfiles="$("$zsh_path" -ic 'printf %s "$DOTFILES"' 2>/dev/null)"
    if [ "$zsh_dotfiles" = "$(readlink -f "$DOTFILES")" ]; then
        pass "DOTFILES resolves to $zsh_dotfiles"
    else
        warn "DOTFILES in zsh is '${zsh_dotfiles:-unset}', this clone is $DOTFILES"
    fi
fi

if command -v tmux &> /dev/null; then
    tmux_shell="$(tmux start-server \; show-options -g default-shell 2>/dev/null | awk '{print $2}')"
    if [ -n "$tmux_shell" ] && [ "$tmux_shell" = "$zsh_path" ]; then
        pass "tmux default-shell is $tmux_shell"
    elif [ -n "$tmux_shell" ]; then
        warn "tmux default-shell is $tmux_shell, expected $zsh_path"
    fi
fi

# ---------------------------------------------------------------------------
printf '\n'
if [ "$fails" -eq 0 ] && [ "$warns" -eq 0 ]; then
    printf '\033[0;32mAll checks passed.\033[0m\n'
elif [ "$fails" -eq 0 ]; then
    printf '\033[0;33m%d warning(s), no failures.\033[0m\n' "$warns"
else
    printf '\033[0;31m%d failure(s), %d warning(s).\033[0m\n' "$fails" "$warns"
fi
[ "$fails" -eq 0 ]
