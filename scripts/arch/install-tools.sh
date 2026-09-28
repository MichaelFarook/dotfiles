#!/usr/bin/env bash
#
# install-tools.sh — install the DevOps toolchain on Arch Linux. The Arch
# counterpart of scripts/ubuntu/install-tools.sh.
#
# Almost everything comes from the official repos (tools.txt). The few tools
# that exist only in the AUR (aur.txt) are built with paru, which shows each
# PKGBUILD for review before building.
#
# Usage:
#   Normally run by ./install.sh --with-tools. Standalone:
#   scripts/arch/install-tools.sh          # install everything
#   scripts/arch/install-tools.sh --list   # only print what would be installed
#
# Design matches the Ubuntu script: idempotent, and a failing step does not
# abort the run; failures are collected and reported at the end.

set -uo pipefail

NODE_VERSION="${NODE_VERSION:-22}"          # installed via nvm, as on Ubuntu

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAILED=()
LIST_ONLY=0
[[ "${1:-}" == "--list" ]] && LIST_ONLY=1

log()  { printf '\n\033[1;34m==>\033[0m %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }
read_list() { sed -e 's/#.*//' -e 's/[[:space:]]*$//' -e '/^$/d' "$1"; }

if [ "$(id -u)" -eq 0 ]; then
    echo "Run this as your normal user, not root; makepkg refuses to run as root." >&2
    exit 1
fi

mapfile -t repo_pkgs < <(read_list "$HERE/tools.txt")
mapfile -t aur_pkgs  < <(read_list "$HERE/aur.txt")

if (( LIST_ONLY )); then
    log "Official repos (pacman)"; printf '    %s\n' "${repo_pkgs[@]}"
    log "AUR (paru)";              printf '    %s\n' "${aur_pkgs[@]}"
    log "Also: Node ${NODE_VERSION} via nvm, docker.service, docker group"
    exit 0
fi

# ----------------------------------------------------------------------------
log "Official packages (pacman)"
# ----------------------------------------------------------------------------
sudo pacman -Syu --needed "${repo_pkgs[@]}" || FAILED+=("pacman packages")

# ----------------------------------------------------------------------------
log "AUR packages (paru)"
# ----------------------------------------------------------------------------
if ! have paru; then
    FAILED+=("AUR packages (paru not installed): ${aur_pkgs[*]}")
    echo "    paru is not installed. Install it, then re-run this script:"
    echo "      git clone https://aur.archlinux.org/paru.git && cd paru && makepkg -sir"
elif (( ${#aur_pkgs[@]} )); then
    paru -S --needed "${aur_pkgs[@]}" || FAILED+=("AUR packages")
fi

# ----------------------------------------------------------------------------
log "Docker service and group"
# ----------------------------------------------------------------------------
# Membership in the docker group is root-equivalent (anyone in it can mount the
# host filesystem into a container). Same trade-off as the Ubuntu script.
if have docker; then
    sudo systemctl enable --now docker.service || FAILED+=("docker.service")
    if id -nG "$USER" | tr ' ' '\n' | grep -qx docker; then
        echo "    $USER is already in the docker group."
    else
        sudo usermod -aG docker "$USER" || FAILED+=("docker group")
        echo "    NOTE: log out/in for the docker group membership to take effect."
    fi
fi

# ----------------------------------------------------------------------------
log "Node.js ${NODE_VERSION} via nvm + yarn via corepack"
# ----------------------------------------------------------------------------
# The nvm package installs the script to /usr/share/nvm; Node versions go into
# NVM_DIR, which .zshrc sets to ~/.config/nvm on both distributions.
if [ -s /usr/share/nvm/nvm.sh ]; then
    NVM_DIR="$HOME/.config/nvm"
    mkdir -p "$NVM_DIR"
    env NVM_DIR="$NVM_DIR" NODE_VERSION="$NODE_VERSION" bash -c '
        . /usr/share/nvm/nvm.sh
        nvm install "$NODE_VERSION"
        nvm alias default "$NODE_VERSION"
        corepack enable
        corepack prepare yarn@stable --activate' || FAILED+=("node ${NODE_VERSION}")
else
    FAILED+=("node ${NODE_VERSION} (/usr/share/nvm/nvm.sh missing; is the nvm package installed?)")
fi

# ----------------------------------------------------------------------------
log "Summary"
# ----------------------------------------------------------------------------
if (( ${#FAILED[@]} == 0 )); then
    echo "All requested tools are installed."
else
    echo "The following items failed and need attention:"
    printf '  - %s\n' "${FAILED[@]}"
fi

echo
echo "Post-install reminders:"
echo "  - Log out/in for the docker group and shell change to apply."
echo "  - Authenticate the cloud CLIs (aws configure / az login / gcloud init)."
