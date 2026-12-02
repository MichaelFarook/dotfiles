# macOS: login shells (every Ghostty window) run /etc/zprofile after .zshenv,
# and its path_helper moves every PATH entry not in /etc/paths to the end,
# behind /usr/bin. Re-apply the .zshenv PATH so Homebrew, the GNU tools and
# ~/.local/bin win again. On Linux this re-run changes nothing.
(( $+functions[_dotfiles_path] )) && _dotfiles_path

setopt AUTO_PARAM_SLASH
setopt CASE_GLOB
autoload -U compinit; compinit

# Autocomplete hidden files
_comp_options+=(globdots)
source "$DOTFILES/zsh/external/completion.zsh"

fpath=($ZDOTDIR/external $fpath)

autoload -Uz prompt_purification_setup; prompt_purification_setup

source "$XDG_CONFIG_HOME/zsh/aliases"

# Local secrets (tokens, keys). Untracked file, created per-machine. See secrets.zsh.
if [ -f "$ZDOTDIR/secrets.zsh" ]; then
    source "$ZDOTDIR/secrets.zsh"
fi

# Push the current directory visited on to the stack.
setopt AUTO_PUSHD
# Do not store duplicate directories in the stack.
setopt PUSHD_IGNORE_DUPS
# Do not print the directory stack after using pushd or popd.
setopt PUSHD_SILENT


# Use emacs-style command-line keybindings (Ctrl+R search, Ctrl+W, Ctrl+E, ...).
# This must be explicit: zsh otherwise infers vi mode from EDITOR/VISUAL=nvim.
bindkey -e

# Scripts zsh
if [ -f "$DOTFILES/zsh/scripts.sh" ]; then
    source "$DOTFILES/zsh/scripts.sh"
fi


# fzf integration is handled by ~/.fzf.zsh (sourced below), which loads the
# scripts shipped with the ~/.fzf install. Do not also source the system
# (/usr/share/doc/fzf) example scripts here: their versions may diverge and
# fight over the Ctrl+R widget.


# Colors
# GNU dircolors: /usr/bin on Linux, Homebrew coreutils' gnubin on macOS.
if (( $+commands[dircolors] )); then
    test -r ~/.dircolors && eval "$(dircolors -b ~/.dircolors)" || eval "$(dircolors -b)"
    alias ls='ls --color=auto'
    #alias dir='dir --color=auto'
    #alias vdir='vdir --color=auto'

    alias grep='grep --color=auto'
    alias fgrep='fgrep --color=auto'
    alias egrep='egrep --color=auto'
fi

# Should be the last line
if [ -f /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]; then
    source /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
elif [ -f /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]; then
    source /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
elif [ -n "${HOMEBREW_PREFIX:-}" ] && [ -f "$HOMEBREW_PREFIX/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh" ]; then
    source "$HOMEBREW_PREFIX/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
fi

[ -f ~/.fzf.zsh ] && source ~/.fzf.zsh
# ~/.fzf.zsh appends ~/.fzf/bin to PATH, so the old system /usr/bin/fzf still
# shadows it. The ~/.fzf/shell scripts ship with the newer ~/.fzf/bin binary
# and pass options (e.g. `--min-height 20+`) the system fzf cannot parse,
# breaking Ctrl+R. Prepend the install dir so the binary matches its scripts.
if [ -d ~/.fzf/bin ]; then
    path=("$HOME/.fzf/bin" $path)   # array form, so typeset -U drops the duplicate
fi

# nvm: Ubuntu installs the script into NVM_DIR itself; the Arch nvm package
# installs it to /usr/share/nvm, the Homebrew formula under its prefix. Node
# versions live in NVM_DIR on all three.
export NVM_DIR="$HOME/.config/nvm"
if [ -s "$NVM_DIR/nvm.sh" ]; then
    \. "$NVM_DIR/nvm.sh"
    [ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"
elif [ -s /usr/share/nvm/nvm.sh ]; then
    \. /usr/share/nvm/nvm.sh
    [ -s /usr/share/nvm/bash_completion ] && \. /usr/share/nvm/bash_completion
elif [ -n "${HOMEBREW_PREFIX:-}" ] && [ -s "$HOMEBREW_PREFIX/opt/nvm/nvm.sh" ]; then
    \. "$HOMEBREW_PREFIX/opt/nvm/nvm.sh"
    [ -s "$HOMEBREW_PREFIX/opt/nvm/etc/bash_completion.d/nvm" ] && \. "$HOMEBREW_PREFIX/opt/nvm/etc/bash_completion.d/nvm"
fi
