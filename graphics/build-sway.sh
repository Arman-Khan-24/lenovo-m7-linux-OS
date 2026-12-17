#!/usr/bin/env bash
# Compile the sibling project's compatibility port against the exact M7 wlroots.
set -euo pipefail
if [[ $# != 3 ]]; then
    echo "Usage: $0 BASELINE_TAR GRAPHICS_ARMHF_TAR NEW_OUTPUT_DIRECTORY" >&2
    exit 2
fi
base=$(realpath -- "$1")
graphics=$(realpath -- "$2")
output=$(realpath -m -- "$3")
qemu=$(realpath -- "$(command -v qemu-arm-static)")
project=$(cd -- "$(dirname -- "$0")/.." && pwd)
export QEMU_CPU=cortex-a7
mkdir -- "$output"
work=$(mktemp -d)
trap 'rmdir -- "$work"' EXIT
git init -q "$output/sway"
git -C "$output/sway" fetch -q --depth=1 https://github.com/swaywm/sway.git 3b1effdfa5f4777799f4fc3da00554b5b8d035e0
git -C "$output/sway" checkout -q --detach FETCH_HEAD
git init -q "$output/sibling"
git -C "$output/sibling" fetch -q --depth=1 https://github.com/brtwrs/lenovo-m8-linux.git ef6f03069a8f043ea5b98543122282ef569f7034
git -C "$output/sibling" checkout -q --detach FETCH_HEAD
git -C "$output/sway" apply --check "$output/sibling/patches/sway-1.6.1.diff"
git -C "$output/sway" apply "$output/sibling/patches/sway-1.6.1.diff"
cp "$output/sibling/patches/sway-wlroots-compat.c" "$output/sway/sway/m7compat.c"
# The pinned wlroots pkg-config file has no optional XWayland feature variable.
sed -i "s/internal: var_name)/internal: var_name, default_value: 'false')/" "$output/sway/meson.build"


# The old texture API takes wl_shm_format, while Sway 1.6.1 passes a DRM fourcc.
test "$(grep -c 'renderer, DRM_FORMAT_ARGB8888,' "$output/sway/sway/tree/container.c")" -eq 2
sed -i 's/renderer, DRM_FORMAT_ARGB8888,/renderer, WL_SHM_FORMAT_ARGB8888,/' \
    "$output/sway/sway/tree/container.c"

unshare --user --map-root-user --map-auto --mount --pid --fork --propagation private \
    bash -s -- "$base" "$graphics" "$output" "$qemu" "$project" "$work" <<'NAMESPACE'
set -euo pipefail
base=$1 graphics=$2 output=$3 qemu=$4 project=$5 work=$6
source "$project/rootfs/armhf-namespace.sh"
armhf_setup "$work" "$qemu"
tar -xf "$base" -C "$root"
mkdir -p "$root/opt" "$root/build"
tar -xf "$graphics" -C "$root/opt"
armhf_mount_runtime
cp -L /etc/resolv.conf "$root/etc/resolv.conf"
mount --bind "$output" "$root/build"
chroot "$root" /bin/sh -es <<'ARMHF' 2>&1 | tee "$output/build.log"
sed -i 's|http://snapshot.debian.org|https://snapshot.debian.org|g' /etc/apt/sources.list.d/debian.sources
apt-get -o Acquire::Retries=3 update
DEBIAN_FRONTEND=noninteractive apt-get -o Dpkg::Use-Pty=0 -y --no-install-recommends install \
    gcc libc6-dev meson ninja-build pkg-config libwayland-dev wayland-protocols \
    libpixman-1-dev libinput-dev libxkbcommon-dev libdrm-dev libgbm-dev \
    libegl-dev libgles-dev libudev-dev libseat-dev libjson-c-dev libpcre3-dev libcairo2-dev libpango1.0-dev
export PKG_CONFIG_PATH=/opt/wlr/lib/arm-linux-gnueabihf/pkgconfig:/opt/hybris/lib/pkgconfig
export LD_LIBRARY_PATH=/opt/wlr/lib/arm-linux-gnueabihf:/opt/hybris/lib
export LIBRARY_PATH=/opt/hybris/lib
cd /build/sway
meson setup build --wrap-mode=nofallback --prefix=/opt/m7-sway \
    -Dxwayland=disabled -Dtray=disabled -Dgdk-pixbuf=disabled -Dman-pages=disabled \
    -Ddefault-wallpaper=false -Dwerror=false
ninja -j2 -C build install
ldd /opt/m7-sway/bin/sway | tee /build/sway-ldd.txt
if grep -q 'not found' /build/sway-ldd.txt; then exit 1; fi
/opt/m7-sway/bin/sway --version
mkdir -p /opt/m7-sway/share/licenses
cp /build/sway/LICENSE /opt/m7-sway/share/licenses/sway
cp /build/sibling/LICENSE /opt/m7-sway/share/licenses/lenovo-m8-compat
tar -C /opt -cf /build/sway-armhf.tar m7-sway
ARMHF
NAMESPACE
