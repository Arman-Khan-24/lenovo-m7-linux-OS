#!/bin/sh
# Runs inside the ARMHF Sway build chroot with Mesa software rendering.
set -eu
export XDG_RUNTIME_DIR=/run/m7-sway
mkdir -m 700 "$XDG_RUNTIME_DIR"
# Put Mesa EGL/GLES ahead of the libhybris copies for headless rendering only.
export LD_LIBRARY_PATH=/opt/wlr/lib/arm-linux-gnueabihf:/usr/lib/arm-linux-gnueabihf:/opt/hybris/lib
export WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1 LIBGL_ALWAYS_SOFTWARE=1
export HOME=/root XDG_CACHE_HOME=/tmp/m7-cache MESA_SHADER_CACHE_DISABLE=true
export XKB_DEFAULT_LAYOUT=us QT_QPA_PLATFORM=wayland QT_QUICK_BACKEND=software
export PATH=/opt/m7-sway/bin:/usr/bin:/bin
unset EGL_PLATFORM HYBRIS_LD_LIBRARY_PATH

cat > /tmp/m7-swaybar <<'BAR'
#!/bin/sh
WAYLAND_DEBUG=1 exec /opt/m7-sway/bin/swaybar "$@" >/tmp/m7-swaybar.log 2>&1
BAR
chmod 700 /tmp/m7-swaybar
cat > /tmp/m7-sway.conf <<'CONFIG'
output HEADLESS-1 mode 1024x600@20Hz
focus_follows_mouse no
bar {
    swaybar_command /tmp/m7-swaybar
}
CONFIG
sway -d -c /tmp/m7-sway.conf >/tmp/m7-sway.log 2>&1 &
sway_pid=$!
cleanup() {
    status=$?
    kill "$sway_pid" 2>/dev/null || true
    wait 2>/dev/null || true
    if [ "$status" -ne 0 ]; then
        for file in /tmp/m7-sway.log /tmp/m7-swaybar.log /tmp/M7-Files.log /tmp/M7-Terminal.log /tmp/m7-popup.log; do
            if [ -r "$file" ]; then
                printf '\n%s\n' "$file"
                tail -n 35 "$file"
            fi
        done
    fi
}
trap cleanup EXIT
n=0
until [ "$n" -eq 45 ]; do
    set -- "$XDG_RUNTIME_DIR"/sway-ipc.*.sock
    [ ! -S "$1" ] || break
    kill -0 "$sway_pid" || { cat /tmp/m7-sway.log; exit 1; }
    n=$((n+1))
    sleep 1
done
[ -S "$1" ] || { cat /tmp/m7-sway.log; exit 1; }
export SWAYSOCK=$1
set -- "$XDG_RUNTIME_DIR"/wayland-*
for socket do
    if [ -S "$socket" ]; then
        export WAYLAND_DISPLAY=${socket##*/}
        break
    fi
done
: "${WAYLAND_DISPLAY:?Missing Wayland socket}"
# swaymsg 1.6.1 times out after three seconds, which can lapse under QEMU.
ipc() {
    python3 - "$@" <<'PYTHON'
import os
import socket
import struct
import sys

kind = int(sys.argv[1])
payload = sys.argv[2].encode() if len(sys.argv) > 2 else b""
with socket.socket(socket.AF_UNIX) as client:
    client.settimeout(30)
    client.connect(os.environ["SWAYSOCK"])
    client.sendall(struct.pack("<6sII", b"i3-ipc", len(payload), kind) + payload)
    with client.makefile("rb") as stream:
        magic, size, reply = struct.unpack("<6sII", stream.read(14))
        if magic != b"i3-ipc" or reply != kind:
            raise ValueError("Invalid Sway IPC reply")
        data = stream.read(size)
        if len(data) != size:
            raise ValueError("Truncated Sway IPC reply")
        print(data.decode())
PYTHON
}
wayland-info >/tmp/m7-registry.txt
for name in zwlr_layer_shell_v1 zwp_virtual_keyboard_manager_v1 zwp_text_input_manager_v3 zwp_input_method_manager_v2; do
    grep -F "$name" /tmp/m7-registry.txt
done

for title in M7-Files M7-Terminal; do
    cat > "/tmp/$title.qml" <<QML
import QtQuick 2.15
import QtQuick.Window 2.15
Window {
    visible: true
    id: testWindow
    Timer { interval: 300; running: true; onTriggered: testWindow.title = "$title" }
    width: 320
    height: 200
    TextInput {
        anchors.fill: parent
        focus: true
        onTextChanged: if (text === "m") console.log("M7_VIRTUAL_KEYBOARD_DELIVERED")
    }
}
QML
    WAYLAND_DEBUG=1 timeout 300 qmlscene "/tmp/$title.qml" >"/tmp/$title.log" 2>&1 &
done
n=0
until [ "$n" -eq 35 ]; do
    ipc 4 >/tmp/m7-tree.json
    if grep -q '"M7-Files"' /tmp/m7-tree.json && grep -q '"M7-Terminal"' /tmp/m7-tree.json; then
        break
    fi
    n=$((n+1))
    sleep 1
done
for title in M7-Files M7-Terminal; do
    ipc 0 "[title=^${title}$] focus" | grep -Eq '"success"[[:space:]]*:[[:space:]]*true'
    printf "Focus accepted for %s\n" "$title"
    ipc 4 | python3 -c '
import json, sys
def focused(node):
    if node.get("focused") and node.get("name") == sys.argv[1]:
        return True
    return any(focused(child) for key in ("nodes", "floating_nodes") for child in node.get(key, []))
assert focused(json.load(sys.stdin)), sys.argv[1]
' "$title"
    printf "Focus verified for %s\n" "$title"
done
status=0
if grep -F 'get_layer_surface(' /tmp/m7-swaybar.log; then
    echo "Layer-shell request verified"
else
    echo "No layer-shell request observed"
    status=1
fi
if WAYLAND_DEBUG=1 timeout 70 qmlscene /tmp/m7-test/WaylandPopup.qml >/tmp/m7-popup.log 2>&1 &&
        grep -F '.get_popup(' /tmp/m7-popup.log; then
    echo "Sway xdg-popup request verified"
else
    echo "Sway xdg-popup test failed"
    status=1
fi
ipc 0 '[title=^M7-Terminal$] focus' | grep -Eq '"success"[[:space:]]*:[[:space:]]*true'
if WAYLAND_DEBUG=1 timeout 45 wtype m >/tmp/m7-wtype.log 2>&1; then
    for attempt in $(seq 15); do
        grep -q M7_VIRTUAL_KEYBOARD_DELIVERED /tmp/M7-Terminal.log && break
        sleep 1
    done
fi
if grep -F M7_VIRTUAL_KEYBOARD_DELIVERED /tmp/M7-Terminal.log &&
        ! grep -q M7_VIRTUAL_KEYBOARD_DELIVERED /tmp/M7-Files.log; then
    echo "Virtual keyboard input reached the focused client"
else
    echo "Virtual keyboard delivery unverified"
    tail -n 25 /tmp/m7-wtype.log
    grep -E 'wl_keyboard.*(enter|key\()' /tmp/M7-Terminal.log | tail -12 || true
    status=1
fi
exit "$status"
