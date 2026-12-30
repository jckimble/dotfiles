#!/usr/bin/env bash
set -euo pipefail

# Retry hourly until a daily full upgrade can run without interactive users.
state=/var/lib/dotfiles-arch-maintenance
mkdir -p "$state"
exec 9<>/run/dotfiles-rdp-maintenance.lock
if ! flock -n 9; then
    echo 'Desktop session active; defer upgrade.'
    exit 0
fi
today=$(date +%F)
[[ ! -f "$state/last-success" || "$(cat "$state/last-success")" != "$today" ]] || exit 0
[[ ! -e /var/lib/pacman/db.lck ]] || exit 0
if pgrep -x Xorg >/dev/null || pgrep -x xrdp-sesexec >/dev/null || [[ -n "$(loginctl list-sessions --no-legend --no-pager)" ]]; then
    echo "Desktop or other interactive login present; defer upgrade."
    exit 0
fi
# Signed repositories, full transactions only. Never force conflicting files,
# remove package locks, or reboot automatically.
pacman -Syu --noconfirm
printf '%s\n' "$today" > "$state/last-success"
