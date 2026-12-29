#!/usr/bin/env bash
# A dedicated user scope keeps desktop applications together even when they
# fork. Stop that scope on logout or when sesman terminates this wrapper.
set -euo pipefail

export DOTFILES_RDP_SESSION=1
export XDG_SESSION_TYPE=x11
export XDG_CURRENT_DESKTOP=OPENBOX
export XDG_SESSION_DESKTOP=openbox
export ELECTRON_OZONE_PLATFORM_HINT=x11
unset WAYLAND_DISPLAY CHROMIUM_FLAGS
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"

display="${DISPLAY#:}"
display="${display%%.*}"
[[ "$display" =~ ^[0-9]+$ ]]
unit="dotfiles-rdp-$display.scope"
cleanup() {
    systemctl --user stop "$unit" >/dev/null 2>&1 || true
}
trap cleanup EXIT
trap 'exit 0' TERM INT HUP

# A private session bus prevents application activation on an unrelated
# desktop's D-Bus session. systemd-run --scope preserves DISPLAY/XAUTHORITY.
systemd-run --user --scope --quiet --unit="$unit" --property=TimeoutStopSec=5s \
    dbus-run-session -- "$HOME/.xinitrc" &
wait "$!"
