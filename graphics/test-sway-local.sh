#!/usr/bin/env bash
set -euo pipefail
if [[ $# != 3 ]]; then
    echo "Usage: $0 DESKTOP_ROOTFS GRAPHICS_TAR SWAY_TAR" >&2
    exit 2
fi
desktop=$(realpath -- "$1")
graphics=$(realpath -- "$2")
sway=$(realpath -- "$3")
qemu=$(realpath -- "$(command -v qemu-arm-static)")
project=$(cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rmdir -- "$work"' EXIT
export QEMU_CPU=cortex-a7
unshare --user --map-root-user --map-auto --mount --pid --fork --propagation private \
    bash -s -- "$desktop" "$graphics" "$sway" "$qemu" "$project" "$work" <<'NAMESPACE'
set -euo pipefail
desktop=$1 graphics=$2 sway=$3 qemu=$4 project=$5 work=$6
source "$project/rootfs/armhf-namespace.sh"
armhf_setup "$work" "$qemu"
tar -xf "$desktop" -C "$root"
mkdir -p "$root/opt"
tar -xf "$graphics" -C "$root/opt"
tar -xf "$sway" -C "$root/opt"
armhf_mount_runtime
mkdir -p "$root/dev/shm"
mount -t tmpfs -o mode=1777 tmpfs "$root/dev/shm"
cp -L /etc/resolv.conf "$root/etc/resolv.conf"
install -m 755 "$project/graphics/smoke-sway.sh" "$root/test-sway"
install -D -m 644 "$project/tests/WaylandPopup.qml" "$root/tmp/m7-test/WaylandPopup.qml"
chroot "$root" /bin/sh -es <<'ARMHF'
sed -i 's|http://snapshot.debian.org|https://snapshot.debian.org|g' /etc/apt/sources.list.d/debian.sources
apt-get -o Acquire::Retries=3 update
DEBIAN_FRONTEND=noninteractive apt-get -o Dpkg::Use-Pty=0 -y --no-install-recommends install \
    libseat1 libinput10 libjson-c5 libpcre3 libcairo2 libpango-1.0-0 libpangocairo-1.0-0 \
    libgl1-mesa-dri wayland-utils wtype python3
exec /test-sway
ARMHF
NAMESPACE
