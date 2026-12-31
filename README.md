# Dotfiles

This repository contains my personal dotfiles for an immutable workstation setup, including `yadm` + `Ansible` bootstrap configuration and support for Chromebook, Android AVF, and devcontainers/Codespaces.

## What this repo does

- Manages shell, editor, and terminal configuration with version-controlled dotfiles.
- Uses `yadm` to clone and bootstrap the repository, keeping the working tree and home directory synced.
- Runs an Ansible-based bootstrap to install essential packages, configure third-party repos, and enable automated system services.
- Includes local reusable utilities and a small service automation setup for user-level `systemd` timers.

## Included configuration

### Shell and terminal
- `.zshrc`
  - Enables `zsh` completions and command correction.
  - Uses a clean colored prompt with a cyan right prompt showing the current directory.
  - Configures history settings, `ls` alias, and `vim` as the default editor.
  - Adds helpful functions:
    - `retry` retries a command until it succeeds.
    - `funny` prints a random fortune with `cowthink` and `lolcat`.
  - Exports Wayland-friendly environment flags for Chrome/Electron applications.
  - Automatically starts `tmux` for interactive shells.

- `.tmux.conf`
  - Uses `Ctrl+a` as the tmux prefix instead of the default `Ctrl+b`.
  - Enables mouse support and `vi` copy mode.
  - Adds Vim-style pane movement and resize bindings.
  - Loads a custom `powerline-double-cyan` theme.

- `.vimrc`
  - Loads Vim plugin manager configuration from `.config/vimplug`.
  - Enables syntax highlighting, 256-color support, and a dark color theme.
  - Sets sane tab, indent, clipboard, and search settings.
  - Defines convenient mappings for window movement, NERDTree, and Vimux operations.

### Git
- `.gitconfig`
  - Sets user name and email.
  - Configures push behavior, rebase on branch setup, and color UI.
  - Uses GitHub CLI credential helper for GitHub and Gist access.

### System and application config
- `.config/ansible/site.yml` and `tasks/`
  - Bootstraps workstation packages using Ansible.
  - Installs `git`, `zsh`, `tmux`, `vim`, `yadm`, `curl`, `wget`, `gh`, `code`, Docker packages, and more.
  - Configures unattended upgrades and APT daily timers.
  - Installs Docker on the Chromebook and rootless Podman/Podman Compose on AVF.
  - Detects container environments automatically and skips workstation provisioning.

- `.config/yadm/bootstrap`
  - Runs the Ansible site playbook after clone.
  - Boots Vim plugin sync when `vim` is installed.

- `.config/systemd/user/`
  - `yadm-sync.timer` / `yadm-sync.service` keeps the dotfiles repo synced hourly.
  - `git-clean.timer` / `git-clean.service` archives inactive, fully pushed, clean Git repositories in `~/.local/state/dotfiles/git-quarantine`. Unpushed, dirty, ignored-file, tagged, stashed, or otherwise uncertain repositories are retained. Archived repositories can be restored or deleted manually.
  - `docker-clean.timer` / `docker-clean.service` runs conservative weekly Docker cleanup only on the Chromebook; it preserves volumes, containers, tagged images and recent build cache.

- `.local/bin/`
  - Includes helper scripts such as `git-clean` and `docker-clean` used by the user-level timers.

## Cool repository features

- `yadm`-managed dotfiles deployment with a bootstrap hook.
- Bootstrap and yadm hooks hide the tracked `README.md` from the home directory after clone or pull, while preserving a different personal README.
- Ansible automation for installing packages and configuring repos.
- GitHub Actions coverage that validates `yadm` clone, README hiding, Ansible bootstrap, and devcontainer builds.
- User-level `systemd` timers for repo sync and cleanup tasks.
- Custom `zsh`, `tmux`, and `vim` workflows built for terminal productivity.
- Wayland-friendly environment flags for Chromium and Electron apps.

## Setup instructions

Run the following commands on a Debian/Ubuntu-based machine:

```bash
sudo apt update
sudo apt install yadm ansible

yadm clone https://github.com/jckimble/dotfiles.git --bootstrap
```

After cloning, bootstrap runs Ansible and synchronizes Vim plugins. AVF is detected from the Android kernel and droid user; it receives Weston app tooling, VS Code, Chrome, and rootless Podman instead of Docker. Existing Docker data is preserved and old Docker units are disabled at boot, not forcibly stopped. Log out and back in after initial provisioning. VS Code Dev Containers is configured for Podman and Podman Compose; actual container execution depends on the AVF kernel supporting user namespaces and container mounts. Check `podman info` and try `podman run --rm docker.io/library/alpine uname -a` before relying on the fallback.

For Codespaces, select this repository under [GitHub Codespaces settings](https://github.com/settings/codespaces) and enable automatic dotfiles installation. The executable `install.sh` installs only shell, Git preferences, tmux and Vim configuration without sudo, package installation, desktop apps or system services. It preserves existing Git credentials and identity; each project's devcontainer provides its own tools. Changes apply to new Codespaces; rerun the installer to refresh an existing one.

Hourly Yadm pulls apply Ansible only when managed system configuration changes. When passwordless sudo is unavailable, provisioning is deferred without prompting; run `yadm bootstrap` interactively to apply pending changes.

## Notes

- The repo expects files and service definitions to be installed into the home directory via `yadm`.
- If your environment uses Wayland, the `.zshrc` exports flags to help Chrome and VS Code run in a Wayland-compatible mode.
- The `post_clone` hook restores `.config/weston.ini` only on AVF. Bootstrap and the clone/pull hooks hide the repository's `README.md` using Git's skip-worktree flag without deleting unrelated personal files.
