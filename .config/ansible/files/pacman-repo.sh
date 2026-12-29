#!/usr/bin/env bash
# Bootstrap the existing repository identity, never disable signature checks.
set -euo pipefail

fingerprint=772D9614FFA12E0CDCFB1E0FE91ECF1C73417F79
server=https://github.com/jckimble/pkgbuilds/releases/download/repository
key=$(mktemp)
config=$(mktemp /etc/pacman.conf.XXXXXX)
trap 'rm -f "$key" "$config"' EXIT
curl -fsSL --retry 3 "$server/public.gpg" -o "$key"
metadata=$(gpg --batch --with-colons --show-keys "$key")
actual=$(awk -F: '$1=="pub" {count++} $1=="fpr" && !found {print $10; found=1} END {if (count!=1) exit 1}' <<< "$metadata")
if [[ "$actual" != "$fingerprint" ]]; then
    echo "Unexpected jckimble signing key; refusing to trust it." >&2
    exit 1
fi

pacman-key --init
if ! pacman-key --list-keys "$fingerprint" >/dev/null 2>&1; then
    pacman-key --populate archlinux
fi
pacman-key --add "$key"
pacman-key --lsign-key "$fingerprint"

# Normalize existing inline entries (including older insecure ones) and append
# after the official repositories. Do not rewrite unrelated sections.
awk '
  /^[[:blank:]]*\[[^]]+\][[:blank:]]*$/ {
    skip = ($0 ~ /^[[:blank:]]*\[jckimble\][[:blank:]]*$/)
  }
  !skip { lines[++n]=$0 }
  END {
    while (n && lines[n] ~ /^[[:space:]]*$/) n--
    for (i=1; i<=n; i++) print lines[i]
  }
' /etc/pacman.conf > "$config"
printf '\n[jckimble]\nSigLevel = Required DatabaseRequired\nServer = %s\n' "$server" >> "$config"
if [[ $(sha256sum < /etc/pacman.conf) != $(sha256sum < "$config") ]]; then
    chmod --reference=/etc/pacman.conf "$config"
    chown --reference=/etc/pacman.conf "$config"
    mv "$config" /etc/pacman.conf
    echo "Updated pacman repository configuration"
fi
