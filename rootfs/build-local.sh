#!/usr/bin/env bash
# Build a laptop-only Debian ARMHF userspace. No system-wide binfmt changes.
set -euo pipefail

if [[ $# != 2 || ( "$1" != baseline && "$1" != desktop && "$1" != minimal ) ]]; then
    echo "Usage: $0 {baseline|desktop|minimal} NEW_OUTPUT_DIRECTORY" >&2
    exit 2
fi

profile=$1
output=$(realpath -m -- "$2")
crane=$(realpath -- "$(command -v crane)")
qemu=$(realpath -- "$(command -v qemu-arm-static)")
export QEMU_CPU=cortex-a7
image=index.docker.io/library/debian@sha256:78067cfdbc3b256d08fa2493ee593ef3463303158fdbc70f937b689e54a1071f
snapshot=20261123T000000Z
script_dir=$(cd -- "$(dirname -- "$0")" && pwd)
# Reuse the upstream package list and verify its expected layout before building.
baseline_packages=$(sed -n '/apt-get install/{n;s/ &&.*$//;s/^[[:space:]]*//;p;}' "$script_dir/../scripts/make-rootfs.sh")
if [[ ! "$baseline_packages" =~ ^[a-z0-9][a-z0-9+[:blank:].-]*$ ]]; then
    echo "Could not read the upstream rootfs package list" >&2
    exit 1
fi

# Keep image, package manifest and disposable build tree together outside Git.
mkdir -- "$output"
work=$(mktemp -d -- "$output/.build.XXXXXXXX")
trap 'rm -f -- "${work:-}/base.tar"; rmdir -- "${work:-}" 2>/dev/null || true' EXIT
"$crane" export "$image" "$work/base.tar"

unshare --user --map-root-user --map-auto --mount --pid --fork --propagation private \
    bash -s -- "$profile" "$output" "$work" "$qemu" "$snapshot" "$baseline_packages" "$script_dir" 3< "$work/base.tar" <<'NAMESPACE'
set -euo pipefail
profile=$1 output=$2 work=$3 qemu=$4 snapshot=$5 baseline_packages=$6 script_dir=$7
source "$script_dir/armhf-namespace.sh"
armhf_setup "$work" "$qemu"
tar -xf - -C "$root" <&3
armhf_mount_runtime
cp -L /etc/resolv.conf "$root/etc/resolv.conf"
printf '#!/bin/sh\nexit 101\n' > "$root/usr/sbin/policy-rc.d"
chmod 755 "$root/usr/sbin/policy-rc.d"

cat > "$root/etc/apt/sources.list.d/debian.sources" <<SOURCES
Types: deb
URIs: http://snapshot.debian.org/archive/debian/$snapshot/
Suites: bookworm bookworm-updates
Components: main
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
Check-Valid-Until: no

Types: deb
URIs: http://snapshot.debian.org/archive/debian-security/$snapshot/
Suites: bookworm-security
Components: main
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
Check-Valid-Until: no
SOURCES

read -r -a packages <<< "$baseline_packages"
if [[ "$profile" == minimal ]]; then
    # BusyBox provides ps, free, top, less and killall for on-demand diagnostics.
    # Preserve iproute2, the vendor-facing Wi-Fi package and DHCP integration.
    packages=(busybox wpasupplicant udhcpc iproute2 ca-certificates)
fi
if [[ "$profile" == desktop || "$profile" == minimal ]]; then
    packages+=(weston qmlscene qtwayland5 qml-module-qtquick2 qml-module-qtquick-window2 fonts-dejavu-core)
fi
[[ $(chroot "$root" dpkg --print-architecture) == armhf ]]
export DEBIAN_FRONTEND=noninteractive
# Keep snapshot signatures enabled. HTTP permits bootstrapping before ca-certificates.
chroot "$root" apt-get -o Acquire::Retries=2 -o Acquire::http::Timeout=45 update
chroot "$root" apt-get -o Acquire::Retries=2 -o Acquire::http::Timeout=45 \
    install -o Dpkg::Use-Pty=0 -y --no-install-recommends "${packages[@]}"
chroot "$root" apt-get clean
chroot "$root" dpkg-query -W -f='${Package}\t${Version}\t${Architecture}\n' | LC_ALL=C sort > "$output/packages.tsv"
rm -f "$root"/etc/ssh/ssh_host_* "$root/etc/resolv.conf" "$root/etc/machine-id"
rm -f "$root"/var/log/{apt/*.log,apt/*.gz,dpkg.log,alternatives.log,bootstrap.log}
rm -rf "$root"/var/lib/apt/lists/*
touch "$root/etc/resolv.conf"
tar --sort=name --one-file-system -C "$root" \
    --exclude=./dev --exclude=./proc --exclude=./sys -cf "$output/debian-armhf.tar" .
NAMESPACE
printf 'image=%s\nsnapshot=%s\nprofile=%s\ncpu=%s\n' "$image" "$snapshot" "$profile" "$QEMU_CPU" > "$output/inputs.txt"
(cd "$output" && sha256sum debian-armhf.tar packages.tsv > SHA256SUMS)
