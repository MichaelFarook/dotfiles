# Dotfiles Setup

This repository contains my personal dotfiles configuration for:
- **Neovim** - Editor configuration
- **Zsh** - Shell configuration with custom prompt
- **Tmux** - Terminal multiplexer
- **Alacritty** - Terminal emulator (Linux)
- **Ghostty** - Terminal emulator (macOS)

## Quick Start

Works on Ubuntu/Debian, Arch Linux and macOS. `install.sh` detects the OS (`uname`, then `/etc/os-release`) and picks the matching scripts, so the commands are the same everywhere:

```bash
git clone <your-repo-url> ~/dotfiles
cd ~/dotfiles
./install.sh --with-tools
```

On Arch, run it as your normal user (not root). The AUR step needs [paru](https://github.com/Morganamilo/paru); without it the script skips the AUR packages and says so.

On macOS, install the Xcode command line tools and [Homebrew](https://brew.sh) first. The script does not install Homebrew for you, because its installer is a remote script that runs with sudo:

```bash
xcode-select --install
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

## Layout

```text
dotfiles/
├── install.sh                   # main entry point: detects the OS, runs the steps below
├── scripts/
│   ├── link.sh                  # symlinks configs, installs nvim + tmux plugins (every OS)
│   ├── doctor.sh                # read-only verification (every OS)
│   ├── ubuntu/
│   │   ├── install-dependencies.sh
│   │   └── install-tools.sh
│   ├── arch/
│   │   ├── install-dependencies.sh
│   │   ├── install-tools.sh
│   │   ├── packages.txt         # pacman: what the dotfiles need
│   │   ├── tools.txt            # pacman: DevOps toolchain
│   │   └── aur.txt              # paru: toolchain packages only in the AUR
│   └── macos/
│       ├── install-dependencies.sh
│       ├── install-tools.sh
│       ├── Brewfile             # brew bundle: what the dotfiles need
│       └── Brewfile.tools       # brew bundle: DevOps toolchain
├── zsh/  nvim/  tmux/  alacritty/  ghostty/
```

On Arch and macOS, adding or removing a package means editing one line in a list (`.txt` or `Brewfile`). The configs themselves are shared; only the terminal differs (Alacritty on Linux, Ghostty on macOS).

## What install.sh does

1. `scripts/<os>/install-dependencies.sh`: packages the dotfiles need (zsh, neovim, tmux, Alacritty, the JetBrainsMono Nerd Font, zsh-syntax-highlighting, and fzf from Git).
   - Ubuntu: apt, plus Alacritty from the classic snap and the Nerd Font downloaded from GitHub, because the apt builds are too old or missing.
   - Arch: `pacman -Syu --needed` with `scripts/arch/packages.txt`. The official packages are current, so no workarounds.
   - macOS: `brew bundle` with `scripts/macos/Brewfile`, which also installs the GNU userland (coreutils, sed, grep, findutils). The script then adds the `tmux-256color` terminfo entry, which macOS lacks, and a Neovim Python venv with pynvim.
2. `scripts/<os>/install-tools.sh`: the DevOps toolchain, only with `--with-tools`. See [DevOps toolchain](#devops-toolchain).
3. `scripts/link.sh`: symlinks the configs into `~/.config`, installs vim-plug and the Neovim plugins, registers Neovim's remote plugins (deoplete), and installs TPM and the tmux plugins.
4. Sets zsh as the default login shell.
5. `scripts/doctor.sh`: verifies the result and reports anything still wrong.

Options:

- `./install.sh`: dotfiles and their dependencies only.
- `./install.sh --with-tools`: everything; recommended for a new work laptop.
- `./install.sh --skip-shell`: do not change the default shell.
- `./install.sh --link-only`: only relink configs and plugins, install no packages. Use it after pulling changes.
- `./install.sh --help`: usage.

The scripts are idempotent and safe to re-run. They use `sudo` and may prompt for your password. On Arch, pacman lists what it will install and asks before it proceeds. On macOS the scripts run on the system bash 3.2.

## DevOps toolchain

| Tool | Ubuntu (`scripts/ubuntu/install-tools.sh`) | Arch (`scripts/arch/tools.txt`, `aur.txt`) | macOS (`scripts/macos/Brewfile.tools`) |
|---|---|---|---|
| Terraform, Terragrunt | `tenv` (.deb), latest versions | official `terraform`, `terragrunt` packages | `tenv`, latest versions |
| Docker, buildx, compose | Docker's apt repository | official packages; the script enables `docker.service` | `colima` (engine in a small VM) + docker CLIs; the script registers the buildx/compose plugins |
| kubectl, Helm, eksctl, Argo CD, yq | release binaries | official packages (`go-yq` for yq) | brew formulae |
| AWS CLI v2, Azure CLI | vendor installers | official `aws-cli-v2`, `azure-cli` | `awscli`, `azure-cli` |
| gcloud | Google's apt repository | AUR `google-cloud-cli` | cask `gcloud-cli` |
| openvpn3 | OpenVPN's apt repository | AUR `openvpn3` | not installed |
| Node | `nvm` (installer script), Node 22 | official `nvm` package, Node 22 | `nvm` formula, Node 22 |
| Go, JDK, psql, redis-cli | apt | official packages (`valkey` provides `redis-cli`) | not installed |
| Python, pipx, pre-commit | apt / pipx | official packages | brew formulae |

Every install-tools script accepts `--list` to print what it would install.

On Arch, paru shows each AUR package's PKGBUILD before building it. Read it: anyone can upload to the AUR. Membership in the `docker` group, which the Linux scripts grant, is root-equivalent. On macOS, start the engine with `colima start` (or `brew services start colima` to start it at login).

## Verifying a Machine

```bash
scripts/doctor.sh
```

`doctor.sh` is read-only, uses no `sudo`, and exits non-zero when a check fails. It compares what this repository configures against what the machine actually runs: symlinks resolving into the clone, the login shell, the terminal (Alacritty on Linux, Ghostty on macOS) and its pinned shell, the configured font, terminfo entries, and whether the aliases really load in an interactive zsh. Its fix hints name `apt`, `pacman` or the macOS script to match the machine.

Every check exists because the corresponding failure is silent. Fontconfig substitutes a missing font family without any diagnostic, a stale `$SHELL` is inherited from the desktop session rather than read from `/etc/passwd`, and a missing terminfo entry is quietly downgraded. None of them print a warning, so the terminal simply looks unconfigured with no indication of why. Run it whenever a machine misbehaves, and after any install.

## After Install

The following steps are not scripted and remain manual:

- **Re-login:** log out and back in (or reboot) so the default-shell change and the `docker` group take effect. A desktop session captures `$SHELL` once, at login, and keeps exporting the old value until the next full logout, so GUI-launched programs continue to see the previous shell no matter what `/etc/passwd` says. Alacritty and tmux are unaffected — both pin zsh in their own config — and `.zshenv` repairs `$SHELL` for anything started from a zsh.
- **Client aliases:** recreate machine-local aliases in `~/.config/zsh/aliases.local` (AWS profiles, cluster contexts, role ARNs). This file is never committed — see Customization.
- **Cloud authentication:** `aws configure`, `az login`, `gcloud init` as needed.
- **Ghostty on macOS:** Homebrew disabled the Alacritty cask on 2026-09-01 because the app is not notarized, so macOS uses Ghostty (`ghostty/config` mirrors the Alacritty font, colours, padding and shell pin). Option works as Alt, and both Cmd+C/V and Ctrl+Shift+C/V copy and paste.
- **Alacritty on Ubuntu:** installed from the classic snap (`sudo snap install alacritty --classic`), because the 0.17.x series the config targets is newer than the apt and PPA builds. On a machine without `snapd`, the script prints a warning and you install a release binary manually. On Arch the official package is current.

If the tmux or Neovim plugins did not install automatically (for example, if the tools were absent at install time), install them manually:

- **tmux:** open tmux and press prefix (`Ctrl-s`) then `I` (capital i).
- **Neovim:** open `nvim` and run `:PlugInstall`.

## Configuration Details

### Zsh Configuration
- Custom prompt with git status
- Emacs-style keybindings (Ctrl-R history search, Ctrl-W, Ctrl-E)
- Enhanced tab completion
- Directory stack navigation
- FZF integration (if installed)

### Neovim Configuration
- Vim-plug plugin manager
- Python autocompletion (deoplete + jedi)
- File browser (NERDTree)
- Git integration (fugitive, signify)
- Syntax highlighting and colorscheme

### Tmux Configuration
- Prefix key: `Ctrl-s` (instead of default `Ctrl-b`)
- Vi-style pane navigation
- Dracula colours (set by hand, no theme plugin)
- Plugin manager (TPM)
- System clipboard through OSC 52 (`set-clipboard on`): works on X11, Wayland and over SSH with no xclip/wl-copy
- `default-shell` pinned to zsh, so panes never inherit a stale `$SHELL`

### Alacritty Configuration
- `[terminal.shell]` pinned to `zsh`, for the same reason as tmux. Alacritty prefers `$SHELL` and only falls back to `/etc/passwd`, so without the pin a session that still exports `SHELL=/bin/bash` opens bash windows — loading none of this configuration and none of the aliases.
- Font: **JetBrainsMono Nerd Font Mono**, installed to `~/.local/share/fonts` by the Ubuntu script, and from the `ttf-jetbrains-mono-nerd` package on Arch. The Nerd Font build is required, not plain JetBrains Mono: the zsh prompt, the tmux status line and vim-airline all draw Powerline separators and Nerd glyphs from the private use area. The `Mono` variant keeps every glyph single-cell so the terminal grid stays aligned.
- The `alacritty` terminfo entry comes from the `ncurses-term` package on Ubuntu and from `ncurses` on Arch. Without it Alacritty cannot export `TERM=alacritty` and silently downgrades to `xterm-256color`.
- Requires 0.13 or newer for TOML support; the Ubuntu script uses the classic snap because the apt and PPA builds are older.

## Troubleshooting

Start with `scripts/doctor.sh` — it checks every item below and names the fix.

### Alacritty opens bash, or the aliases are missing
The two are the same fault: bash reads `~/.bashrc`, so no zsh configuration and no aliases load.

- Confirm the login shell is zsh: `getent passwd "$(id -un)" | cut -d: -f7`. If it is not, run `chsh -s "$(command -v zsh)"`.
- A correct `/etc/passwd` is not sufficient. Alacritty resolves the shell as `$SHELL` first and only falls back to `/etc/passwd` when `$SHELL` is unset, and a desktop session exports the `$SHELL` it captured at login. After `chsh`, that session keeps handing `/bin/bash` to everything it launches until the next full logout. Check for the drift with `systemctl --user show-environment | grep SHELL`.
- This is also why tmux was unaffected: `tmux.conf` pins `default-shell`. `alacritty.toml` now pins `[terminal.shell]` the same way, so new windows are correct without waiting for a re-login.
- Verify end to end with `zsh -ic 'alias k'`, which prints the alias only if `.zshenv`, `ZDOTDIR`, `.zshrc` and `aliases` all agree.

### Alacritty looks completely unconfigured
Check whether the config is actually being read before changing anything in it — a loaded-but-invisible config and an unread config need opposite fixes.

```bash
alacritty --socket /tmp/alac.sock -e sleep 30 &   # then, in another shell:
alacritty msg --socket /tmp/alac.sock get-config
```

That dumps the *runtime* configuration. If the colors and padding appear there, the file is loaded and the problem is presentation:

- **The font is the usual cause.** When the configured family is absent, fontconfig substitutes DejaVu Sans Mono silently — Alacritty logs nothing — and the result looks exactly like an unread config. Check with `fc-match -f '%{family}\n' 'JetBrainsMono Nerd Font Mono'`: if it answers with a different family, the font is missing. Reinstall it with `scripts/<os>/install-dependencies.sh`.
- Glyphs rendering as boxes (tofu) in the prompt, tmux status line or airline means a JetBrains Mono build without Nerd Font patches is installed.

If the dump shows defaults instead, the file is not being read: confirm `~/.config/alacritty/alacritty.toml` is a symlink into the clone, and that the version is 0.13 or newer (`alacritty --version`), since older builds ignore TOML entirely.

### Zsh not starting correctly
- Ensure `~/.zshenv` exists and is readable
- Check that `$DOTFILES` variable is set correctly
- Verify all external files exist in `zsh/external/`
- `.zshenv` must be linked to **both** `~/.zshenv` and `~/.config/zsh/.zshenv`. zsh reads the first only while `ZDOTDIR` is unset, and the second once it is set, so with the latter missing every nested zsh skips `.zshenv` altogether. `scripts/link.sh` creates both.
- `~/.zshrc` is not the file in use. `ZDOTDIR` points at `~/.config/zsh`, so `~/.config/zsh/.zshrc` is what zsh reads; the `~/.zshrc` written by the fzf installer is inert.

### Neovim plugins not loading
- Run `:PlugInstall` in neovim
- `[deoplete] deoplete failed to load`: run `:UpdateRemotePlugins` and restart nvim. deoplete is a Python remote plugin and loads only through the manifest that command writes (`~/.local/share/nvim/rplugin.vim`). `scripts/link.sh` runs it for you.
- Check that Python 3 is installed: `python3 --version`
- Verify vim-plug is installed: `ls ~/.config/nvim/autoload/plug.vim`

### Tmux status bar showing errors
- Install `tmux-mem-cpu-load` for memory/CPU display (optional)
- Or it will fallback to basic memory info

### FZF not working
- Install fzf from Git only: `git clone --depth 1 https://github.com/junegunn/fzf.git ~/.fzf && ~/.fzf/install --all`
- Do not also install the apt `fzf` package: the older apt binary cannot parse the `--min-height 20+` syntax emitted by the newer shell integration, which produces `not a valid integer: 20+` on Ctrl-R
- Shell integration is loaded solely through `~/.fzf.zsh`

## Notes

- All paths use `$DOTFILES` variable (defaults to `~/dotfiles`)
- XDG Base Directory specification is followed where possible
- Configuration is the same on Ubuntu/Debian, Arch and macOS; only the package scripts and the terminal differ
- On macOS, login shells run `/etc/zprofile`, whose `path_helper` moves Homebrew and the GNU tools behind `/usr/bin`. `.zshrc` re-applies the `.zshenv` PATH to undo that
- Missing dependencies are handled gracefully (scripts won't fail)

## Customization

To add custom configurations without modifying tracked files:
- **Neovim**: Create `~/.config/nvim/custom.vim` (will be auto-loaded)
- **Zsh secrets**: Create `~/.config/zsh/secrets.zsh` for tokens, keys, and secret environment variables. It is untracked (see `.gitignore`) and is auto-sourced by `.zshrc`.
- **Zsh client aliases**: Create `~/.config/zsh/aliases.local` for client-specific or machine-specific aliases (AWS profiles, cluster contexts, role ARNs). It is untracked (matched by `*.local` in `.gitignore`) and is auto-sourced by `zsh/aliases` when present. `zsh/aliases` also sources `$DOTFILES/zsh/aliases.local`, the legacy location used by older machines, so either path works and both are loaded if both exist. Keep all client infrastructure identifiers here — never in the tracked `zsh/aliases`.
