#!/usr/bin/env bash
# Run from the system PID namespace after an authorized Linux-mode boot.
set -euo pipefail
if [[ $# != 2 ]]; then
    echo "Usage: $0 {vendor|core|compositor|shell|full} NEW_RUN_DIRECTORY" >&2
    exit 2
fi
stage=$1
case "$stage" in vendor|core|compositor|shell|full) ;; *) exit 2 ;; esac
if [[ $EUID != 0 || $(cat /proc/1/comm) != init || $(uname -r) != 4.9.117* ]]; then
    echo "Expected the Lenovo 4.9 system PID namespace with system-wide process read access" >&2
    exit 1
fi
ui_absent() {
    local file name
    for file in /proc/[0-9]*/comm; do
        read -r name 2>/dev/null < "$file" || continue
        case "$name" in zygote*|surfaceflinger|system_server) return 1 ;; esac
    done
}
ui_absent || { echo "Android UI or framework still running" >&2; exit 1; }
dir=$(cd -- "$(dirname -- "$0")" && pwd)
out=$(realpath -m -- "$2")
umask 077
mkdir -- "$out"
printf 'stage\t%s\n' "$stage" > "$out/profile.tsv"
printf 'boot_id\t%s\n' "$(cat /proc/sys/kernel/random/boot_id)" >> "$out/profile.tsv"
printf 'kernel\t%s\n' "$(uname -r)" >> "$out/profile.tsv"
printf 'Waiting 120 seconds at Linux stage %s\n' "$stage"
sleep 60
sleep 60
for n in {1..5}; do
    start=$SECONDS
    ui_absent
    "$dir/collect-idle.sh" > "$out/memory-$n.tsv"
    grep -Eq '^meminfo[[:space:]]+MemTotal[[:space:]]+[0-9]+' "$out/memory-$n.tsv"
    if ! awk -F '\t' '$1=="process" && $2==1 && $5~/^[0-9]+$/{found=1} END{exit !found}' "$out/memory-$n.tsv"; then
        echo "PID 1 PSS unavailable; check proc access" >&2
        exit 1
    fi
    echo "Captured Linux sample $n of 5 ($stage)"
    delay=$((15 - SECONDS + start))
    if (( n != 5 && delay > 0 )); then sleep "$delay"; fi
done
ui_absent
touch "$out/complete"
