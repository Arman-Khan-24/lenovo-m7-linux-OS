#!/usr/bin/env bash
# Smoke-test an ARMHF archive on the laptop. Starts no device or network services.
set -euo pipefail
if [[ ( $# != 2 && $# != 3 ) || ( "$1" != baseline && "$1" != desktop && "$1" != minimal ) ]]; then
    echo "Usage: $0 {baseline|desktop|minimal} PATH_TO_DEBIAN_ARMHF_TAR [--measure]" >&2
    exit 2
fi

measure=${3:-}
[[ -z "$measure" || ( "$measure" == --measure && "$1" != baseline ) ]] || exit 2
archive=$(realpath -- "$2")
qemu=$(realpath -- "$(command -v qemu-arm-static)")
project=$(cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rmdir -- "$work"' EXIT
export QEMU_CPU=cortex-a7
unshare --user --map-root-user --map-auto --mount --pid --net --fork --propagation private \
    bash -s -- "$1" "$archive" "$qemu" "$project" "$work" "$measure" <<'NAMESPACE'
set -euo pipefail
profile=$1 archive=$2 qemu=$3 project=$4 work=$5 measure=$6
source "$project/rootfs/armhf-namespace.sh"
armhf_setup "$work" "$qemu"
tar -xf "$archive" -C "$root"
armhf_mount_runtime
chroot "$root" /bin/sh -ec '
    profile=$1
    test "$(dpkg --print-architecture)" = armhf
    if [ "$profile" = minimal ]; then
        test ! -e /usr/sbin/sshd
        busybox ps >/dev/null
        busybox free >/dev/null
        busybox killall --help >/dev/null 2>&1
    else
        test -x /usr/sbin/sshd
    fi
    test -x /sbin/wpa_supplicant
    test -x /sbin/udhcpc || test -x /usr/sbin/udhcpc
    printf "Debian %s %s, core commands present\n" "$(cat /etc/debian_version)" "$(dpkg --print-architecture)"
    if [ "$profile" != minimal ]; then /usr/bin/openssl version; fi
' smoke "$profile"
if [[ "$profile" == baseline ]]; then
    exit 0
fi
cp -r "$project/desktop-shell" "$root/m7-shell"
cp "$project/tests/WaylandPopup.qml" "$root/m7-shell/"
chroot "$root" /bin/sh -ec '
    measure=$1
    export XDG_RUNTIME_DIR=/run/m7-test
    mkdir -p "$XDG_RUNTIME_DIR"
    chmod 700 "$XDG_RUNTIME_DIR"
    export WAYLAND_DISPLAY=m7-test
    weston --backend=headless-backend.so --use-pixman --width=1024 --height=600 \
        --shell=desktop-shell.so --socket="$WAYLAND_DISPLAY" --idle-time=0 --log=/tmp/weston.log &
    compositor=$!
    trap '\''kill "$compositor" 2>/dev/null || true; wait "$compositor" 2>/dev/null || true'\'' EXIT
    seconds=0
    until [ -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ]; do
        if ! kill -0 "$compositor" || [ "$seconds" -ge 30 ]; then
            cat /tmp/weston.log
            exit 1
        fi
        seconds=$((seconds+1))
        sleep 1
    done
    if ! QT_QPA_PLATFORM=wayland QT_QUICK_BACKEND=software WAYLAND_DEBUG=1 \
        timeout 35 qmlscene /m7-shell/Smoke.qml >/tmp/shell.log 2>&1; then
        cat /tmp/weston.log /tmp/shell.log
        exit 1
    fi
    grep -q "xdg_surface.*get_toplevel" /tmp/shell.log
    grep -q "wl_surface.*attach(wl_buffer" /tmp/shell.log
    grep -q "M7_SHELL_RENDERED" /tmp/shell.log
    echo "ARMHF Qt Quick rendered and submitted a Wayland buffer at 1024x600"
    export QT_QPA_PLATFORM=wayland QT_QUICK_BACKEND=software WAYLAND_DEBUG=1
    qmlscene /m7-shell/Main.qml >/tmp/first.log 2>&1 &
    first=$!
    trap '\''kill "$first" "$compositor" 2>/dev/null || true; wait 2>/dev/null || true'\'' EXIT
    for attempt in $(seq 20); do
        grep -q "wl_surface.*attach(wl_buffer" /tmp/first.log && break
        kill -0 "$first" || { cat /tmp/first.log; exit 1; }
        sleep 1
    done
    grep -q "xdg_surface.*get_toplevel" /tmp/first.log
    grep -q "wl_surface.*attach(wl_buffer" /tmp/first.log
    if [ "$measure" = --measure ]; then
        echo "Laptop ARMHF emulation process PSS only, in KiB"
        printf "sample\tweston\tqt-shell\n"
        sleep 5
        for sample in 1 2 3 4 5; do
            printf "%s\t" "$sample"
            for pid in "$compositor" "$first"; do
                awk '\''$1=="Pss:" {value=$2} END {if (value!="") printf "%s\t", value; else printf "NA\t"}'\'' "/proc/$pid/smaps_rollup"
            done
            printf "\n"
            [ "$sample" = 5 ] || sleep 2
        done
    fi
    timeout 30 qmlscene /m7-shell/WaylandPopup.qml >/tmp/second.log 2>&1
    grep -q "xdg_surface.*get_toplevel" /tmp/second.log
    grep -q "wl_surface.*attach(wl_buffer" /tmp/second.log
    grep -q "xdg_surface.*get_popup" /tmp/second.log || { cat /tmp/second.log; exit 1; }
    kill -0 "$first"
    echo "Two concurrent ARMHF clients and xdg-popup verified under Weston"
' smoke "$measure"
NAMESPACE
