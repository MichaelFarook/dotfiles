#!/usr/bin/env bash
#
# install.sh — one-command setup for these dotfiles on Ubuntu/Debian, Arch
# Linux, or macOS. Detects the OS (uname, then /etc/os-release) and runs the
# matching scripts under scripts/<os>/, then the shared link, shell, and verify
# steps. Written for bash 3.2, the version macOS ships.
#
# Usage:
#   ./install.sh                # dotfiles + their dependencies
#   ./install.sh --with-tools   # also install the full DevOps toolchain
#   ./install.sh --skip-shell   # do not change the default login shell
#   ./install.sh --link-only    # only (re)link configs and plugins, no packages
#
# The last step runs scripts/doctor.sh, which verifies the result. Run it on its
# own whenever a machine misbehaves — it reports the failures that are otherwise
# silent (substituted font, stale $SHELL, missing terminfo).
#
# It uses sudo (for the package manager and vendor installs) and may prompt for
# your password, and once more for the login-shell change unless --skip-shell.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export DOTFILES="$SCRIPT_DIR"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

WITH_TOOLS=0
SKIP_SHELL=0
LINK_ONLY=0
for arg in "$@"; do
    case "$arg" in
        --with-tools) WITH_TOOLS=1 ;;
        --skip-shell) SKIP_SHELL=1 ;;
        --link-only)  LINK_ONLY=1 ;;
        -h|--help)
            awk 'NR==1{next} /^#/{sub(/^# ?/,""); print; next} {exit}' "$0"; exit 0 ;;
        *) echo "Unknown option: $arg" >&2; exit 2 ;;
    esac
done

step() { printf '\n\033[1;35m########  %s  ########\033[0m\n' "$*"; }

# Pick the package scripts for this OS. ID_LIKE covers derivatives
# (Pop!_OS, Mint -> ubuntu/debian; EndeavourOS, Manjaro -> arch).
detect_os() {
    local id="" id_like=""
    if [ "$(uname -s)" = Darwin ]; then
        echo macos; return
    fi
    if [ -r /etc/os-release ]; then
        id="$(. /etc/os-release && echo "${ID:-}")"
        id_like="$(. /etc/os-release && echo "${ID_LIKE:-}")"
    fi
    case " $id $id_like " in
        *" arch "*)             echo arch ;;
        *" ubuntu "*|*" debian "*) echo ubuntu ;;
        *)                      echo unsupported ;;
    esac
}

OS="$(detect_os)"
OS_DIR="$DOTFILES/scripts/$OS"

if (( ! LINK_ONLY )); then
    if [ "$OS" = unsupported ]; then
        echo "Unsupported OS. Supported: Ubuntu/Debian, Arch Linux, and macOS." >&2
        echo "Use --link-only to link the configs without installing packages." >&2
        exit 1
    fi
    echo "Detected OS: $OS (scripts/$OS/)"

    # 1. Dependencies the dotfiles need (zsh, nvim, tmux, fzf, fonts, ...)
    step "1/5  Installing dotfiles dependencies ($OS)"
    bash "$OS_DIR/install-dependencies.sh"

    # 2. Optional: the broader DevOps toolchain
    if (( WITH_TOOLS )); then
        step "2/5  Installing DevOps toolchain ($OS)"
        bash "$OS_DIR/install-tools.sh"
    else
        step "2/5  Skipping DevOps toolchain (pass --with-tools to include it)"
    fi
else
    step "1-2/5  Skipping packages (--link-only)"
fi

# 3. Symlink configs, plugin managers, and plugins (nvim + tmux)
step "3/5  Linking dotfiles and installing plugins"
bash "$DOTFILES/scripts/link.sh"

# 4. Make zsh the default login shell
step "4/5  Setting default shell"
# Compare against the login shell recorded in /etc/passwd, not $SHELL. $SHELL
# reports only the shell of the process that invoked this script, so running
# this script from an interactive zsh made this branch claim success while every
# new login — and every tmux pane, since tmux takes its default-shell from the
# same source — still started bash.
if (( SKIP_SHELL )); then
    echo "Skipped (--skip-shell)."
elif ! zsh_path="$(command -v zsh)"; then
    echo "zsh is not installed; cannot set it as the login shell." >&2
else
    # macOS has no getent; its user database answers through dscl.
    if [ "$OS" = macos ]; then
        passwd_shell="$(dscl . -read "/Users/$(id -un)" UserShell | awk '{print $2}')"
    else
        passwd_shell="$(getent passwd "$(id -un)" | cut -d: -f7)"
    fi
    if [ "$passwd_shell" = "$zsh_path" ]; then
        echo "Login shell is already $zsh_path."
    else
        echo "Login shell is ${passwd_shell:-unknown}; changing it to $zsh_path."
        grep -qxF "$zsh_path" /etc/shells 2>/dev/null \
            || echo "$zsh_path" | sudo tee -a /etc/shells >/dev/null
        if chsh -s "$zsh_path"; then
            echo "Login shell set to $zsh_path. A full logout is required."
        else
            echo "Could not change the shell automatically; run: chsh -s $zsh_path" >&2
        fi
    fi
fi

# 5. Verify that the machine actually runs what was just installed. Read-only,
# and deliberately non-fatal: a failed check must not abort an install whose
# earlier steps succeeded. Its value is that the silent failures — a substituted
# font, a stale $SHELL, a missing terminfo entry — are reported here instead of
# being discovered later as "the terminal is not configured".
step "5/5  Verifying installation"
bash "$DOTFILES/scripts/doctor.sh" || echo "Review the failures above; the install itself completed."

cat <<'EOF'

============================================================
Install complete.

Final manual steps:
  - Log out and back in (or reboot) so the shell change and the
    docker group (if --with-tools was used) take effect. The desktop
    session exports the $SHELL it captured at login, so until you do,
    GUI-launched programs still see the old shell. Alacritty and tmux
    are unaffected: both pin zsh in their own config.
  - Run scripts/doctor.sh at any time to check a machine against this repo.
  - Recreate machine-local client aliases in ~/.config/zsh/aliases.local
    (AWS profiles, cluster contexts, role ARNs — never committed).
    zsh/aliases sources that path and $DOTFILES/zsh/aliases.local, so a
    file in either location is picked up.
  - Authenticate cloud CLIs as needed: aws configure / az login / gcloud init.
============================================================
EOF
