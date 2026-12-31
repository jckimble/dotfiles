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
# Match the reported Proxmox layout: the render node's device is a PCI
# parent bound to virtio-pci, not a device bound directly to virtio_gpu.
rm -r "$sys/renderD128/device"
pci="$root/devices/pci0000:00/0000:00:02.0"
mkdir -p "$pci" "$root/drivers/virtio-pci"
ln -s "$pci" "$sys/renderD128/device"
ln -s "$root/drivers/virtio-pci" "$pci/driver"
test -z "$(run)"
cat > "$pci/uevent" <<'EOF'
DRIVER=virtio-pci
PCI_CLASS=30000
PCI_ID=1AF4:1050
PCI_SUBSYS_ID=1AF4:1100
PCI_SLOT_NAME=0000:00:02.0
EOF
test "$(run)" = "$dev/renderD128"
sed -i 's/PCI_CLASS=30000/PCI_CLASS=030000/' "$pci/uevent"
test "$(run)" = "$dev/renderD128"
# Do not accept the transport alone, other VirtIO devices, or wrong classes.
sed -i 's/PCI_ID=1AF4:1050/PCI_ID=1AF4:1041/' "$pci/uevent"
test -z "$(run)"
sed -i 's/PCI_ID=1AF4:1041/PCI_ID=1AF4:1050/;s/PCI_CLASS=030000/PCI_CLASS=20000/' "$pci/uevent"
test -z "$(run)"
sed -i 's/PCI_CLASS=20000/PCI_CLASS=30000/' "$pci/uevent"
test "$(run)" = "$dev/renderD128"
touch "$marker"
test -z "$(run)"
echo 'Render detection: absent, non-device, unsupported, VirtIO GPU via direct and PCI drivers, Intel, unrelated PCI and opt-out paths passed.'
