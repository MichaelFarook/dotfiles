# Dotfiles Setup

This repository contains my personal dotfiles configuration for:
- **Neovim** - Editor configuration
- **Zsh** - Shell configuration with custom prompt
- **Tmux** - Terminal multiplexer
- **Alacritty** - Terminal emulator
- **X11/URxvt** - X11 resources

## Quick Start

On a fresh Ubuntu/Debian machine, three commands are all that is required:

```bash
git clone <your-repo-url> ~/dotfiles
cd ~/dotfiles
chmod +x bootstrap.sh && ./bootstrap.sh --with-tools
```

`bootstrap.sh` runs the whole setup in order:

1. `install-dependencies.sh` — packages the dotfiles need (zsh, neovim, tmux, git, curl, unzip, fontconfig, ncurses-term, xclip/xsel, zsh-syntax-highlighting, Alacritty from the classic snap, JetBrainsMono Nerd Font, and fzf from Git).
2. `install-tools.sh` — the DevOps toolchain (Terraform/Terragrunt via `tenv`, the AWS/Azure/GCP CLIs, Docker, kubectl, Helm, eksctl, Argo CD, Go, Node via `nvm`, and more). Included only with `--with-tools`.
3. `install.sh` — symlinks the configs into `~/.config`, installs vim-plug and the Neovim plugins, and installs TPM and the tmux plugins.
4. Sets zsh as the default login shell.
5. `doctor.sh` — verifies the result and reports anything still wrong.

Options:

- `./bootstrap.sh` — dotfiles and their dependencies only (no DevOps toolchain).
- `./bootstrap.sh --with-tools` — everything; recommended for a new work laptop.
- `./bootstrap.sh --skip-shell` — do not change the default shell.
- `./bootstrap.sh --help` — usage.

The scripts are idempotent and safe to re-run. They use `sudo` and may prompt once for your password.

## Verifying a Machine

```bash
./doctor.sh
```

`doctor.sh` is read-only, uses no `sudo`, and exits non-zero when a check fails. It compares what this repository configures against what the machine actually runs: symlinks resolving into the clone, the login shell, the Alacritty build and its pinned shell, the configured font, terminfo entries, and whether the aliases really load in an interactive zsh.

Every check exists because the corresponding failure is silent. Fontconfig substitutes a missing font family without any diagnostic, a stale `$SHELL` is inherited from the desktop session rather than read from `/etc/passwd`, and a missing terminfo entry is quietly downgraded. None of them print a warning, so the terminal simply looks unconfigured with no indication of why. Run it whenever a machine misbehaves, and after any bootstrap.

## After Bootstrap

The following steps are not scripted and remain manual:

- **Re-login:** log out and back in (or reboot) so the default-shell change and the `docker` group take effect. A desktop session captures `$SHELL` once, at login, and keeps exporting the old value until the next full logout, so GUI-launched programs continue to see the previous shell no matter what `/etc/passwd` says. Alacritty and tmux are unaffected — both pin zsh in their own config — and `.zshenv` repairs `$SHELL` for anything started from a zsh.
- **Client aliases:** recreate machine-local aliases in `~/.config/zsh/aliases.local` (AWS profiles, cluster contexts, role ARNs). This file is never committed — see Customization.
- **Cloud authentication:** `aws configure`, `az login`, `gcloud init` as needed.
- **Alacritty:** installed by `install-dependencies.sh` from the classic snap (`sudo snap install alacritty --classic`), because the 0.17.x series the config targets is newer than the apt and PPA builds. On a machine without `snapd`, the script prints a warning and you install a release binary manually.

If the tmux or Neovim plugins did not install automatically (for example, if the tools were absent at bootstrap time), install them manually:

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
- Dracula theme
- Plugin manager (TPM)
- System clipboard integration
- `default-shell` pinned to zsh, so panes never inherit a stale `$SHELL`

### Alacritty Configuration
- `[terminal.shell]` pinned to `zsh`, for the same reason as tmux. Alacritty prefers `$SHELL` and only falls back to `/etc/passwd`, so without the pin a session that still exports `SHELL=/bin/bash` opens bash windows — loading none of this configuration and none of the aliases.
- Font: **JetBrainsMono Nerd Font Mono**, installed to `~/.local/share/fonts` by `install-dependencies.sh`. The Nerd Font build is required, not plain JetBrains Mono: the zsh prompt, the tmux status line and vim-airline all draw Powerline separators and Nerd glyphs from the private use area. The `Mono` variant keeps every glyph single-cell so the terminal grid stays aligned.
- The `alacritty` terminfo entry comes from the `ncurses-term` package. Without it Alacritty cannot export `TERM=alacritty` and silently downgrades to `xterm-256color`.
- Requires 0.13 or newer for TOML support; `install-dependencies.sh` uses the classic snap because the apt and PPA builds are older.

## Troubleshooting

Start with `./doctor.sh` — it checks every item below and names the fix.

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

- **The font is the usual cause.** When the configured family is absent, fontconfig substitutes DejaVu Sans Mono silently — Alacritty logs nothing — and the result looks exactly like an unread config. Check with `fc-match -f '%{family}\n' 'JetBrainsMono Nerd Font Mono'`: if it answers with a different family, the font is missing. Reinstall it with `./install-dependencies.sh`.
- Glyphs rendering as boxes (tofu) in the prompt, tmux status line or airline means a JetBrains Mono build without Nerd Font patches is installed.

If the dump shows defaults instead, the file is not being read: confirm `~/.config/alacritty/alacritty.toml` is a symlink into the clone, and that the version is 0.13 or newer (`alacritty --version`), since older builds ignore TOML entirely.

### Zsh not starting correctly
- Ensure `~/.zshenv` exists and is readable
- Check that `$DOTFILES` variable is set correctly
- Verify all external files exist in `zsh/external/`
- `.zshenv` must be linked to **both** `~/.zshenv` and `~/.config/zsh/.zshenv`. zsh reads the first only while `ZDOTDIR` is unset, and the second once it is set, so with the latter missing every nested zsh skips `.zshenv` altogether. `install.sh` creates both.
- `~/.zshrc` is not the file in use. `ZDOTDIR` points at `~/.config/zsh`, so `~/.config/zsh/.zshrc` is what zsh reads; the `~/.zshrc` written by the fzf installer is inert.

### Neovim plugins not loading
- Run `:PlugInstall` in neovim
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
- Configuration is designed to be portable across Ubuntu/Debian systems
- Missing dependencies are handled gracefully (scripts won't fail)

## Customization

To add custom configurations without modifying tracked files:
- **Neovim**: Create `~/.config/nvim/custom.vim` (will be auto-loaded)
- **Zsh secrets**: Create `~/.config/zsh/secrets.zsh` for tokens, keys, and secret environment variables. It is untracked (see `.gitignore`) and is auto-sourced by `.zshrc`.
- **Zsh client aliases**: Create `~/.config/zsh/aliases.local` for client-specific or machine-specific aliases (AWS profiles, cluster contexts, role ARNs). It is untracked (matched by `*.local` in `.gitignore`) and is auto-sourced by `zsh/aliases` when present. `zsh/aliases` also sources `$DOTFILES/zsh/aliases.local`, the legacy location used by older machines, so either path works and both are loaded if both exist. Keep all client infrastructure identifiers here — never in the tracked `zsh/aliases`.
