#!/usr/bin/env bash
# Print the first supported, real DRM render device, or nothing for software.
set -euo pipefail
dev_dir="${1:-/dev/dri}"
sys_dir="${2:-/sys/class/drm}"
disabled="${3:-/etc/dotfiles-no-rdp-gpu}"
[[ ! -e "$disabled" ]] || exit 0
shopt -s nullglob
for node in "$dev_dir"/renderD*; do
    [[ -c "$node" ]] || continue
    name=${node##*/}
    [[ "$name" =~ ^renderD[0-9]+$ ]] || continue
    driver=$(readlink -e "$sys_dir/$name/device/driver" 2>/dev/null) || continue
    case "${driver##*/}" in
        virtio_gpu|i915|xe|amdgpu|radeon|msm)
            printf '%s\n' "$node"
            exit 0
            ;;
    esac
done
