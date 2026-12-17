#!/usr/bin/env bash
# Host-only test. Requires the same namespaced binfmt support as rootfs/smoke-local.sh.
set -euo pipefail
if [[ $# != 3 ]]; then
    echo "Usage: $0 RUNTIME_TAR QEMU_ARM_STATIC NEW_RESULTS_DIRECTORY" >&2
    exit 2
fi
archive=$(realpath -e -- "$1")
qemu=$(realpath -e -- "$2")
results=$(realpath -m -- "$3")
profile=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo=$(cd -- "$profile/../.." && pwd)
[[ -f $archive && -x $qemu ]]
umask 077
mkdir -- "$results"
work=$(mktemp -d)
trap 'rmdir -- "$work"' EXIT
export QEMU_CPU=cortex-a7
unshare --user --map-root-user --map-auto --mount --pid --net --fork \
    --mount-proc --propagation private \
    bash -s -- "$repo" "$profile" "$work" "$qemu" "$archive" "$results" <<'NAMESPACE'
set -euo pipefail
repo=$1 profile=$2 work=$3 qemu=$4 archive=$5 results=$6
source "$repo/rootfs/armhf-namespace.sh"
armhf_setup "$work" "$qemu"
tar -xf "$archive" -C "$root"
du -sb "$root" > "$results/root-apparent.tsv"
du -s -B1 "$root" > "$results/root-allocated.tsv"
armhf_mount_runtime
mount -t tmpfs -o mode=1777 tmpfs "$root/tmp"
mount -t tmpfs -o mode=0755 tmpfs "$root/run"
test "$(chroot "$root" dpkg --print-architecture)" = armhf
chroot "$root" dpkg-query -W -f='${db:Status-Abbrev}\t${Package}\t${Architecture}\t${Version}\t${Installed-Size}\n' \
    > "$results/packages.tsv"
install -d -m 700 "$root/root/m13"
install -m 700 "$profile/first-display.sh" "$root/root/m13/first-display.sh"
install -m 600 "$profile/FirstDisplay.qml" "$root/root/m13/FirstDisplay.qml"
python3 "$profile/measure-first-display.py" "$root" "$results"
NAMESPACE
