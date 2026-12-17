#!/usr/bin/env bash
# Build the original patched graphics stack in a private Debian ARMHF chroot.
set -euo pipefail
if [[ $# != 2 ]]; then
    echo "Usage: $0 BASELINE_TAR NEW_OUTPUT_DIRECTORY" >&2
    exit 2
fi
archive=$(realpath -- "$1")
qemu=$(realpath -- "$(command -v qemu-arm-static)")
repo=$(cd -- "$(dirname -- "$0")/.." && pwd)
out=$(realpath -m -- "$2")
export QEMU_CPU=cortex-a7
mkdir -- "$out"
work=$(mktemp -d)
trap 'rmdir -- "$work"' EXIT

checkout() {
    local name=$1 url=$2 revision=$3
    git init -q "$out/$name"
    git -C "$out/$name" fetch -q --depth=1 "$url" "$revision"
    git -C "$out/$name" checkout -q --detach FETCH_HEAD
    printf "%s %s\n" "$name" "$(git -C "$out/$name" rev-parse HEAD)" >> "$out/revisions.txt"
    if [[ -f "$repo/patches/$name.diff" ]]; then
        git -C "$out/$name" apply --check "$repo/patches/$name.diff"
        git -C "$out/$name" apply "$repo/patches/$name.diff"
    fi
}
checkout android-headers https://github.com/Halium/android-headers.git 00543b4ff3f56a9f96be336df276365aef46f8a2
checkout libhybris https://github.com/libhybris/libhybris.git 7079712a42ea2754adf747e70c6cc75764c8596e
checkout wlroots https://github.com/droidian/wlroots.git 599e4aa4febb1a9b1f2f8cd907f9117e5ad315e8
checkout cage https://github.com/cage-kiosk/cage.git aa91af32a5a2bf0aaa83b1768e868808447c9936
mkdir "$out/wayland-private"
curl -fsSL --retry 2 https://deb.debian.org/debian/pool/main/w/wayland/wayland_1.21.0.orig.tar.gz -o "$out/wayland-private/source.tar.gz"
printf '%s  %s\n' 181b8885f152adef3afb361bb5f23cf466d455de86db123492fb507754b9ef36 "$out/wayland-private/source.tar.gz" | sha256sum -c
tar -xf "$out/wayland-private/source.tar.gz" -C "$out/wayland-private" --strip-components=1 \
    wayland-1.21.0/egl/wayland-egl-backend.h wayland-1.21.0/COPYING

unshare --user --map-root-user --map-auto --mount --pid --fork --propagation private \
    bash -s -- "$repo" "$work" "$qemu" "$archive" "$out" <<'NAMESPACE'
set -euo pipefail
repo=$1 work=$2 qemu=$3 archive=$4 out=$5
source "$repo/rootfs/armhf-namespace.sh"
armhf_setup "$work" "$qemu"
tar -xf "$archive" -C "$root"
armhf_mount_runtime
cp -L /etc/resolv.conf "$root/etc/resolv.conf"
mkdir "$root/src" "$root/artifacts"
mount --bind "$out" "$root/src"
mount --bind "$out" "$root/artifacts"
install -m 755 "$repo/graphics/build-in-armhf.sh" "$root/build-graphics"
if [[ -n "${M7_GCC_DEB:-}" ]]; then
    install -m 644 "$M7_GCC_DEB" "$root/tmp/gcc-m3.deb"
fi
chroot "$root" /build-graphics 2>&1 | tee "$out/build.log"
NAMESPACE
