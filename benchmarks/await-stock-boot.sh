#!/usr/bin/env bash
# Arm on the current boot before asking for a physical power cycle.
set -euo pipefail
if [[ $# != 1 ]]; then
    echo "Usage: $0 NEW_RUN_DIRECTORY" >&2
    exit 2
fi
adb=${ADB:-adb}
dir=$(cd -- "$(dirname -- "$0")" && pwd)
boot_id() { "$adb" shell cat /proc/sys/kernel/random/boot_id 2>/dev/null | tr -d '\r'; }
previous=$(boot_id)
if [[ ! "$previous" =~ ^[0-9a-f-]{36}$ ]]; then
    echo "Connect the currently booted tablet before arming" >&2
    exit 1
fi
echo "Armed. Physically power off and start the tablet, then unlock to Home."
for ((n=0; n<300; n++)); do
    current=$(boot_id) || current=
    if [[ "$current" =~ ^[0-9a-f-]{36}$ && "$current" != "$previous" ]] &&
        [[ $("$adb" shell getprop sys.boot_completed | tr -d '\r') == 1 ]] &&
        "$adb" shell dumpsys window windows | grep 'mCurrentFocus=.*com.tblenovo.launcher/' >/dev/null; then
        exec "$dir/stock-run.sh" "$1"
    fi
    sleep 2
done
echo "Timed out waiting for a new stock Home session" >&2
exit 1
