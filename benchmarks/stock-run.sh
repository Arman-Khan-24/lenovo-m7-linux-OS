#!/usr/bin/env bash
# One comparable stock boot. Run this after a physical power cycle and unlock.
set -euo pipefail
if [[ $# != 1 ]]; then
    echo "Usage: $0 NEW_RUN_DIRECTORY" >&2
    exit 2
fi
adb=${ADB:-adb}
interval=${M7_SAMPLE_INTERVAL:-60}
dir=$(cd -- "$(dirname -- "$0")" && pwd)
out=$(realpath -m -- "$1")
if [[ ! "$interval" =~ ^[1-9][0-9]*$ ]]; then
    echo "M7_SAMPLE_INTERVAL must be a positive number of seconds" >&2
    exit 2
fi
umask 077
mkdir -- "$out"

read_state() {
    "$adb" shell 'cat /proc/sys/kernel/random/boot_id
        grep -o "^[^ ]*" /proc/uptime
        getprop sys.boot_completed
        getprop ro.build.display.id
        dumpsys power | grep -E "mWakefulness=|Display Power: state="
        dumpsys window windows | sed -n "s|.*mCurrentFocus=.* u[0-9]* \(com\.tblenovo\.launcher\)/.*|home=\1|p"
        printf "brightness="; settings get system screen_brightness
        printf "rotation="; settings get system user_rotation
        printf "auto_rotation="; settings get system accelerometer_rotation
        printf "wifi="; settings get global wifi_on
        dumpsys battery | grep -E "powered:|temperature:"' | tr -d '\r'
}
verify_state() {
    grep -qx "$boot_id" "$1" &&
    grep -qx 'TB-7305F_S100093_221227_ROW' "$1" &&
    [[ $(sed -n '/./p' "$1" | sed -n '3p') == 1 ]] &&
    grep -Fq 'mWakefulness=Awake' "$1" &&
    grep -Fq 'Display Power: state=ON' "$1" &&
    grep -Fxq 'home=com.tblenovo.launcher' "$1"
}
read_state > "$out/start.tsv"
boot_id=$(sed -n '1p' "$out/start.tsv")
if [[ ! "$boot_id" =~ ^[0-9a-f-]{36}$ ]] || ! verify_state "$out/start.tsv"; then
    echo "Expected an awake TB-7305F on its stock home screen" >&2
    exit 1
fi
if ! awk 'NR==2 { if ($1 >= 600) exit 1 }' "$out/start.tsv"; then
    echo "Start the run within 10 minutes of the cold boot" >&2
    exit 1
fi
printf 'Waiting 120 seconds on stock Home\n'
sleep 60
sleep 60

for n in {1..5}; do
    start=$SECONDS
    read_state > "$out/state-$n.tsv"
    verify_state "$out/state-$n.tsv"
    "$adb" shell sh < "$dir/collect-idle.sh" > "$out/memory-$n.tsv"
    grep -Eq '^meminfo[[:space:]]+MemTotal[[:space:]]+[0-9]+' "$out/memory-$n.tsv"
    "$adb" shell dumpsys meminfo > "$out/android-$n.txt"
    grep -q 'Total RAM:' "$out/android-$n.txt"
    echo "Captured stock sample $n of 5"
    delay=$((interval - SECONDS + start))
    if (( n != 5 )); then
        if ((delay > 0)); then sleep "$delay"; else echo "Sample $n took $((SECONDS - start)) seconds"; fi
    fi
done
read_state > "$out/end.tsv"
verify_state "$out/end.tsv"
touch "$out/complete"
