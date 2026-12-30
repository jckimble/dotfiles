#!/usr/bin/env bash
# Release development resources before launching the game; never prune data.
set -euo pipefail
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles"
mkdir -p "$state_dir"
exec 9>"$state_dir/jagex-gaming.lock"
flock -n 9 || exit 0
log="$state_dir/jagex-gaming.log"
printf 'Gaming launch: %s\n' "$(date -Is)" > "$log"

failure() {
    printf '%s\n' "$*" >> "$log"
    if [[ -n "${DISPLAY:-}" ]]; then
        xterm -title 'Jagex gaming mode' -hold -e /usr/bin/printf '%s\n' "$* (see $log)" &
    fi
    exit 1
}

# Do not contact a dormant Docker socket, and never follow a remote context.
if command -v docker >/dev/null && systemctl is-active --quiet docker.service; then
    if ! running=$(sudo -n /usr/bin/docker --host=unix:///run/docker.sock ps --quiet 2>>"$log"); then
        failure 'Could not list local Docker containers; launch canceled.'
    fi
    if [[ -n "$running" ]]; then
        mapfile -t containers <<< "$running"
        # A normal Docker stop sends the configured stop signal and allows
        # applications up to 30 seconds to shut down and flush data.
        sudo -n /usr/bin/docker --host=unix:///run/docker.sock stop --time 30 "${containers[@]}" >>"$log" 2>&1 ||
            failure 'Could not stop all local Docker containers; launch canceled.'
    fi
    sudo -n /usr/bin/systemctl stop docker.service >>"$log" 2>&1 ||
        failure 'Could not stop Docker; launch canceled.'
    # Leave docker.socket enabled/active. A later developer tool can start it
    # again, without a persistent gaming flag or a cleanup daemon.
fi

# Avoid the slower reference rasterizer on the existing software-only path;
# never force software rendering on a session with hardware acceleration.
case "${LIBGL_ALWAYS_SOFTWARE:-}" in
    1|true) export GALLIUM_DRIVER=llvmpipe ;;
esac
# Capture the actual renderer and Mesa version, without requiring a GPU.
if [[ -n "${DISPLAY:-}" ]] && command -v glxinfo >/dev/null; then
    timeout 8s glxinfo -B >>"$log" 2>&1 || true
fi
# The original package desktop entry uses this flag to avoid AppImage
# integration. Do not run the launcher itself with elevated permissions.
export DESKTOPINTEGRATION=false
exec jagex-launcher "$@" 9>&-
