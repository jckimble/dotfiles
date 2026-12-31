#!/usr/bin/env bash
set -euo pipefail
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
dev="$root/dev"
sys="$root/sys"
marker="$root/disable"
mkdir -p "$dev" "$sys" "$root/drivers/virtio_gpu" "$root/drivers/i915" "$root/drivers/unsupported"
detect=.config/ansible/files/rdp/detect-render-device.sh
run() { bash "$detect" "$dev" "$sys" "$marker"; }
# No GPU, non-character device, unknown driver, supported VirtIO and Intel.
test -z "$(run)"
touch "$dev/renderD128"
mkdir -p "$sys/renderD128/device"
ln -s "$root/drivers/virtio_gpu" "$sys/renderD128/device/driver"
test -z "$(run)"
rm "$dev/renderD128" "$sys/renderD128/device/driver"
ln -s /dev/null "$dev/renderD128"
ln -s "$root/drivers/unsupported" "$sys/renderD128/device/driver"
test -z "$(run)"
rm "$sys/renderD128/device/driver"
ln -s "$root/drivers/virtio_gpu" "$sys/renderD128/device/driver"
test "$(run)" = "$dev/renderD128"
rm "$sys/renderD128/device/driver"
ln -s "$root/drivers/i915" "$sys/renderD128/device/driver"
test "$(run)" = "$dev/renderD128"
touch "$marker"
test -z "$(run)"
echo 'Render detection: absent, non-device, unsupported, VirtIO, Intel and opt-out paths passed.'
