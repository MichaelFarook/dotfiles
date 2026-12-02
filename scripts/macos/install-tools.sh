#!/usr/bin/env bash
#
# install-tools.sh — install the DevOps toolchain on macOS. The macOS
# counterpart of scripts/ubuntu/install-tools.sh. Packages come from
# Brewfile.tools; this script adds the steps Homebrew does not do.
#
# Usage:
#   Normally run by ./install.sh --with-tools. Standalone:
#   scripts/macos/install-tools.sh          # install everything
#   scripts/macos/install-tools.sh --list   # only print what would be installed
#
# A failing step does not abort the run; failures are reported at the end.
# Runs on the bash 3.2 macOS ships (no mapfile, no empty-array expansion).

set -uo pipefail

NODE_VERSION="${NODE_VERSION:-22}"          # installed via nvm, as on Linux

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAILED=""
fail_step() { FAILED="${FAILED}  - $*"$'\n'; }
log()  { printf '\n\033[1;34m==>\033[0m %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

if ! have brew; then
    for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
        [ -x "$b" ] && eval "$("$b" shellenv)" && break
    done
fi
if ! have brew; then
    echo "Homebrew is not installed; run scripts/macos/install-dependencies.sh first." >&2
    exit 1
fi
BREW_PREFIX="$(brew --prefix)"

if [[ "${1:-}" == "--list" ]]; then
    log "Homebrew (Brewfile.tools)"
    brew bundle list --all --file="$HERE/Brewfile.tools" | sed 's/^/    /'
    log "Also: terraform + terragrunt via tenv, Node ${NODE_VERSION} via nvm, docker CLI plugins"
    exit 0
fi

# ----------------------------------------------------------------------------
log "Homebrew packages (Brewfile.tools)"
# ----------------------------------------------------------------------------
brew bundle --file="$HERE/Brewfile.tools" || fail_step "brew bundle (Brewfile.tools)"

# ----------------------------------------------------------------------------
log "Terraform + Terragrunt via tenv"
# ----------------------------------------------------------------------------
if have tenv; then
    { tenv tf install latest && tenv tf use latest; } || fail_step "terraform (via tenv)"
    { tenv tg install latest && tenv tg use latest; } || fail_step "terragrunt (via tenv)"
fi

# ----------------------------------------------------------------------------
log "Docker CLI plugins (buildx, compose)"
# ----------------------------------------------------------------------------
# Homebrew installs the plugins outside the docker CLI's search path; the CLI
# finds them only through cliPluginsExtraDirs in ~/.docker/config.json. Merge
# the key in with jq so existing settings (auths, contexts) are kept.
plugins_dir="$BREW_PREFIX/lib/docker/cli-plugins"
docker_cfg="$HOME/.docker/config.json"
mkdir -p "$HOME/.docker"
[ -s "$docker_cfg" ] || echo '{}' > "$docker_cfg"
if jq -e --arg d "$plugins_dir" '(.cliPluginsExtraDirs // []) | index($d)' "$docker_cfg" > /dev/null; then
    echo "    cliPluginsExtraDirs already set."
else
    cfg_tmp="$(mktemp)"
    if jq --arg d "$plugins_dir" '.cliPluginsExtraDirs = ((.cliPluginsExtraDirs // []) + [$d])' \
          "$docker_cfg" > "$cfg_tmp"; then
        mv "$cfg_tmp" "$docker_cfg"
        echo "    Added $plugins_dir to cliPluginsExtraDirs."
    else
        rm -f "$cfg_tmp"; fail_step "docker cliPluginsExtraDirs"
    fi
fi

# ----------------------------------------------------------------------------
log "Node.js ${NODE_VERSION} via nvm + yarn via corepack"
# ----------------------------------------------------------------------------
# The nvm formula installs the script under the Homebrew prefix; Node versions
# go into NVM_DIR, which .zshrc sets to ~/.config/nvm on every OS.
if [ -s "$BREW_PREFIX/opt/nvm/nvm.sh" ]; then
    NVM_DIR="$HOME/.config/nvm"
    mkdir -p "$NVM_DIR"
    env NVM_DIR="$NVM_DIR" NODE_VERSION="$NODE_VERSION" NVM_SH="$BREW_PREFIX/opt/nvm/nvm.sh" bash -c '
        . "$NVM_SH"
        nvm install "$NODE_VERSION"
        nvm alias default "$NODE_VERSION"
        corepack enable
        corepack prepare yarn@stable --activate' || fail_step "node ${NODE_VERSION}"
else
    fail_step "node ${NODE_VERSION} (nvm formula missing)"
fi

# ----------------------------------------------------------------------------
log "Summary"
# ----------------------------------------------------------------------------
if [ -z "$FAILED" ]; then
    echo "All requested tools are installed."
else
    echo "The following items failed and need attention:"
    printf '%s' "$FAILED"
fi

echo
echo "Post-install reminders:"
echo "  - Start the Docker engine: colima start (or: brew services start colima)"
echo "  - Authenticate the cloud CLIs (aws configure / az login / gcloud init)."
