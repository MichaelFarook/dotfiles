# For dotfiles
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

# For specific data
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"

# For cached files
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"


export EDITOR="nvim"
export VISUAL="nvim"

export ZDOTDIR="$XDG_CONFIG_HOME/zsh"

# History filepath
export HISTFILE="$ZDOTDIR/.zhistory"
# Maximum events for internal history
export HISTSIZE=10000
# Maximum events in history life
export SAVEHIST=10000

# Derive the repository location from this file's own path rather than assuming
# ~/dotfiles. ~/.zshenv is a symlink into the clone, so ${(%):-%N} resolved with
# :A gives the real file and :h:h gives the repository root. This keeps a clone
# at any path working; without it, completion.zsh, scripts.sh, and
# aliases.local all fail to load from a non-default location.
if [ -z "${DOTFILES:-}" ]; then
    _dotfiles_root="${${(%):-%N}:A:h:h}"
    if [ -d "$_dotfiles_root/zsh" ]; then
        export DOTFILES="$_dotfiles_root"
    else
        export DOTFILES="$HOME/dotfiles"
    fi
    unset _dotfiles_root
fi

# PATH setup, as a function so .zshrc can re-apply it (see the macOS note).
#
# Homebrew (macOS only; neither brew path exists on Linux). `brew shellenv zsh`
# exports HOMEBREW_PREFIX and adds the brew bin dirs; /opt/homebrew is Apple
# Silicon, /usr/local is Intel. The GNU tools from scripts/macos/Brewfile then
# go first under their plain names (ls, sed, grep, find, dircolors), so
# commands and aliases behave as on Linux.
#
# ~/.local/bin: Ubuntu normally adds it from ~/.profile, which zsh never reads
# once ZDOTDIR is set above. Without this, user-level installs are invisible:
# pipx and pre-commit (install-tools.sh), the Claude Code native installer, and
# pip --user all target ~/.local/bin. /usr/local/go/bin is where the Ubuntu
# install-tools.sh unpacks the Go tarball.
#
# typeset -U keeps the array free of duplicates, and keeps the first copy, so
# prepending an entry that is already present moves it to the front.
typeset -U path
_dotfiles_path() {
    local _brew _gnu _p
    for _brew in /opt/homebrew/bin/brew /usr/local/bin/brew; do
        if [ -x "$_brew" ]; then
            eval "$("$_brew" shellenv zsh)"
            for _gnu in coreutils gnu-sed grep findutils; do
                [ -d "$HOMEBREW_PREFIX/opt/$_gnu/libexec/gnubin" ] \
                    && path=("$HOMEBREW_PREFIX/opt/$_gnu/libexec/gnubin" $path)
            done
            break
        fi
    done
    for _p in "$HOME/.local/bin" /usr/local/go/bin; do
        [ -d "$_p" ] && path=("$_p" $path)
    done
    export PATH
}
_dotfiles_path

# Correct a stale $SHELL. If this file is being read then zsh is the running
# shell, so $SHELL claiming otherwise is always wrong. It happens because a
# desktop session captures $SHELL once at login: after `chsh -s /usr/bin/zsh`,
# the session keeps exporting the previous shell until the next full logout, and
# every program launched from it inherits that stale value. Anything that spawns
# "$SHELL" — terminal emulators, editors' :terminal, tooling that shells out —
# then starts bash and loads none of this configuration.
#
# Fixing it here repairs the value for every descendant of any zsh, which is the
# general case. alacritty.toml and tmux.conf additionally pin zsh outright, since
# those two are launched by the session itself and so have no zsh parent to
# inherit a corrected value from.
if [ -n "${commands[zsh]:-}" ] && [ "${SHELL:-}" != "${commands[zsh]}" ]; then
    export SHELL="${commands[zsh]}"
fi
