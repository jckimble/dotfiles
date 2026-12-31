# Dotfiles

This repository contains my personal dotfiles for an immutable workstation setup, including `yadm` + `Ansible` bootstrap configuration and devcontainer support for Chromebook and AVF environments.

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
  - Adds the current user to the `docker` group.

- `.config/yadm/bootstrap`
  - Runs the Ansible site playbook after clone.
  - Boots Vim plugin sync when `vim` is installed.

- `.config/systemd/user/`
  - `yadm-sync.timer` / `yadm-sync.service` keeps the dotfiles repo synced hourly.
  - `git-clean.timer` / `git-clean.service` runs weekly Git cleanup.
  - `docker-clean.timer` / `docker-clean.service` runs weekly Docker cleanup.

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

After cloning, the bootstrap will execute Ansible and install the configured packages. If `vim` is present, it also syncs Vim plugins automatically.

## Notes

- The repo expects files and service definitions to be installed into the home directory via `yadm`.
- If your environment uses Wayland, the `.zshrc` exports flags to help Chrome and VS Code run in a Wayland-compatible mode.
- The `post_clone` hook rewrites `.config/weston.ini` for AVF-specific configuration. Bootstrap and the clone/pull hooks hide the repository's `README.md` using Git's skip-worktree flag without deleting unrelated personal files.


## Headless Arch Linux RDP workstation

On an x86-64 Arch system with systemd (including a Proxmox KVM VM), the
same bootstrap selects the Arch RDP configuration automatically instead of
the Debian/AVF packages. It does not run this profile in Docker/LXC.
Set `-e dotfiles_arch_rdp=false` when running the playbook to opt out.

Start from a minimal Arch installation with a normal user, an existing
password and sudo access. Run as that user, **not root**:

```bash
sudo pacman -Syu --needed sudo ansible-core yadm curl
yadm clone https://github.com/jckimble/dotfiles.git --bootstrap
```

The first bootstrap may ask for your existing sudo password. Only the user
running the Arch profile receives a validated `NOPASSWD: ALL` sudoers
drop-in; RDP authentication still requires the user's regular password.
The signed `[jckimble]` repository is bootstrapped by verifying its pinned
full signing fingerprint, refreshing the public certificate and requiring
both package and database signatures. It installs the keyring package and
all desktop applications via pacman, without building AUR packages locally.

The system boots into `multi-user.target` (plain console), with no display
manager or automatic graphical login. Only the xrdp listener and session
manager start at boot alongside small maintenance timers; the authorized `rdp-users` account starts Openbox
and tint2 when connecting. Use Windows App with the VM's private IP, port
3389, and a 1920×1080 desktop setting. RDP uses a machine-specific
self-signed TLS certificate; verify it on the client before accepting.
Keep port 3389 on a trusted LAN or private VPN, never exposed directly to
the internet, especially because this account has passwordless sudo.

Right-click the desktop (or press Super+Space) for Chrome, VS Code,
Jagex Launcher, xterm and logout. The bottom panel pins the three GUI apps, using VS Code’s installed desktop entry (current or legacy filename).
The session uses X11 rather than the existing AVF Wayland flags, and
applications are contained in a session-specific systemd user scope.
Disconnecting for 60 minutes (3600 seconds) ends the session; logging out ends it
immediately. Unsaved application state is intentionally discarded. Apps
deliberately started in another systemd service or pre-existing tmux
server are not part of the desktop scope.

The Jagex Launcher menu and panel entries first stop all running local
Docker containers (with a 30-second graceful-stop timeout), then stop the
Docker daemon, without deleting containers, images, or volumes. If Docker
is already idle, it is not woken. The socket remains available for later
development use; a Docker client still running in the background can wake
it again, so close VS Code before gaming. The game runs as the normal user.
Direct calls to the original `jagex-launcher` executable and URI callbacks
are not intercepted. Container restart policies may apply when Docker
starts again. A failed stop cancels the game launch and reports an error.
The gaming launcher records the selected OpenGL renderer in
`~/.local/state/dotfiles/jagex-gaming.log` and selects LLVMpipe only when
software rendering was already requested. For RS3 on software rendering,
try minimum graphics, 50% game rendering scale and a 30 FPS limit; leave
the RDP desktop at 1920×1080. These in-game settings are intentionally
not written by Ansible.

Audio uses a private PipeWire/PulseAudio-compatible server and the XRDP
audio module, all in the on-demand desktop scope. Clipboard is explicitly
enabled in both directions; enable audio and clipboard redirection in the
RDP client. Mesa software rendering is selected when no render node exists.
The GTK, Openbox and xterm desktop appearance is dark.

Chrome is the default HTTP/HTTPS and HTML handler, with VS Code registered
for `vscode://` links and the Jagex launcher for any custom schemes it
advertises. The `xdg-open` utility works inside the minimal desktop.

Docker, Docker Compose and Buildx are installed for VS Code Dev Containers.
The Docker socket is enabled, but the engine starts only when first used.
The configured user is added to the `docker` group (root-equivalent access,
consistent with the existing passwordless sudo policy). Log out fully and
reconnect after the first installation to pick up the new group membership.
Docker and its containers can remain running after the RDP session ends;
stop the engine manually when not needed if you want to reclaim its RAM.
The aggressive Docker cleanup timer used by the Debian profile is not
activated on Arch.

### GPU acceleration (optional hardware, automatic guest configuration)

On a Proxmox host with a GPU render node, select **VirGL GPU** as the VM's
Display and CPU type `host`. Install host libraries `libgl1` and `libegl1`
if required. No PCI passthrough or guest-side Ansible variables are needed.
The guest detects real supported DRM render devices (including `virtio_gpu`),
automatically selects `xorgxrdp-glamor` from the signed repository, gives the
user render-group access and configures DRI3 and the DRM allow-list. Guests
without a supported render device keep the standard `xorgxrdp` package and
software rendering. After the first driver change, fully log out of RDP and
reconnect to obtain the new Xorg configuration and group membership.

Use `glxinfo -B` inside the RDP desktop (install `mesa-utils` if missing) to
verify that the renderer is VirGL/Intel rather than LLVMpipe. Hardware
acceleration depends on the actual host, guest, and Xorg driver; CI cannot
validate physical GPU rendering. If the accelerated Xorg session fails,
use the VM's Proxmox text console to recover:

```bash
sudo touch /etc/dotfiles-no-rdp-gpu
ansible-playbook ~/.config/ansible/site.yml
```

Run Ansible as the original desktop user. Removing that recovery marker
and rerunning the playbook restores automatic detection. Package switches
are explicit conflict replacements after a full signed upgrade, rather
than removing the working driver before a replacement is available.

The QEMU guest agent is automatically installed and enabled when Ansible
reports a KVM/QEMU guest, including Proxmox. Other KVM/QEMU hypervisors can
report the same facts; bare metal and other virtualization types are skipped.
No marker file or guest-side setting is required. The agent starts when
the host exposes its VirtIO channel. If the Proxmox VM's QEMU Guest Agent
option is disabled, the guest cannot enable that host-side setting.
On an existing installation, the hourly dotfiles sync continues when logged
out through systemd user lingering.

The playbook is repeatable and uses full signed Arch upgrades (never partial
upgrades). A system timer retries a daily full upgrade during idle hours:
it defers while a graphical session or interactive login exists, and never
forces a package overwrite or reboots the machine. A login arriving during
a transaction waits before starting desktop applications. Review failures
with `journalctl -u dotfiles-arch-maintenance.service`. For a persistent
opt-out, create `/etc/dotfiles-no-automatic-updates` as root and rerun
Ansible. Arch updates can still require manual intervention; a reboot may
be necessary after a kernel upgrade. For a deliberate full refresh:

```bash
ansible-playbook ~/.config/ansible/site.yml -e dotfiles_arch_upgrade=true
```

Configuration changes to xrdp may restart its services and disconnect an
active desktop. The display resolution is negotiated from the RDP client.
