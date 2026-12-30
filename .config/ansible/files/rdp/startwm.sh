#!/usr/bin/env bash
# A dedicated user scope keeps desktop applications together even when they
# fork. Stop that scope on logout or when sesman terminates this wrapper.
set -euo pipefail

export DOTFILES_RDP_SESSION=1
export XDG_SESSION_TYPE=x11
export XDG_CURRENT_DESKTOP=OPENBOX
export XDG_SESSION_DESKTOP=openbox
export ELECTRON_OZONE_PLATFORM_HINT=x11
export GTK_THEME=Adwaita:dark
# Only permit acceleration if the Glamor variant and a usable render device
# are present. A plain Xorg session still has Mesa software GL available.
render_device=$(/usr/local/bin/dotfiles-rdp-render-device)
if [[ -n "$render_device" && -r "$render_device" && -w "$render_device" ]] &&
    pacman -Q xorgxrdp-glamor >/dev/null 2>&1; then
    unset LIBGL_ALWAYS_SOFTWARE GALLIUM_DRIVER
else
    export LIBGL_ALWAYS_SOFTWARE=1
fi
unset WAYLAND_DISPLAY CHROMIUM_FLAGS
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"

display="${DISPLAY#:}"
display="${display%%.*}"
[[ "$display" =~ ^[0-9]+$ ]]
unit="dotfiles-rdp-$display.scope"
# Let an already-running full package transaction finish before launching apps.
exec 9</run/dotfiles-rdp-maintenance.lock
flock -s 9
# A private audio socket directory keeps the lingering user manager idle.
export DOTFILES_RDP_AUDIO_DIR
DOTFILES_RDP_AUDIO_DIR=$(mktemp -d "$XDG_RUNTIME_DIR/rdp-audio-$display.XXXXXX")
export PIPEWIRE_RUNTIME_DIR="$DOTFILES_RDP_AUDIO_DIR"
export PULSE_RUNTIME_PATH="$DOTFILES_RDP_AUDIO_DIR/pulse"
export PULSE_SERVER="unix:$PULSE_RUNTIME_PATH/native"
mkdir -m 700 "$PULSE_RUNTIME_PATH"
cleanup() {
    systemctl --user stop "$unit" >/dev/null 2>&1 || true
    rm -rf -- "$DOTFILES_RDP_AUDIO_DIR"
}
trap cleanup EXIT
trap 'exit 0' TERM INT HUP

# A private session bus prevents application activation on an unrelated
# desktop's D-Bus session. systemd-run --scope preserves DISPLAY/XAUTHORITY.
systemd-run --user --scope --quiet --unit="$unit" --property=TimeoutStopSec=5s \
    dbus-run-session -- "$HOME/.xinitrc" &
wait "$!"
