#!/bin/sh
# A real X11 window-manager session; applications start only on request.
set -eu
if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
 exec dbus-run-session -- /bin/sh "$0"
fi
export DISPLAY=${DISPLAY:-:0}
if [ -r /etc/m7/brightness ]; then
 level=$(cat /etc/m7/brightness)
 case "$level" in ''|*[!0-9]*) ;; *)
  if [ "$level" -ge 13 ] && [ "$level" -le 255 ]; then
   printf '%s' "$level" > /sys/class/leds/lcd-backlight/brightness
   printf '%s' "$level" > /run/m7/screen-brightness
   rm -f /run/m7/screen-off
  fi ;;
 esac
fi
printf '%s\n' "$DBUS_SESSION_BUS_ADDRESS" > /run/m7/desktop-bus
chmod 600 /run/m7/desktop-bus
rm -f /run/m7/volume-notification
export XDG_RUNTIME_DIR=/tmp/runtime-root
mkdir -p "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"
export QT_QPA_PLATFORM=xcb QT_XCB_GL_INTEGRATION=none QT_QUICK_BACKEND=software
export GDK_BACKEND=x11 GSETTINGS_BACKEND=memory GIO_USE_VFS=local NO_AT_BRIDGE=1
export PULSE_SERVER=unix:/run/m7pulse/native
unset LD_PRELOAD LD_LIBRARY_PATH EGL_PLATFORM WLR_BACKENDS WAYLAND_DISPLAY
xset s off
xset s noblank
xset -dpms || :
xhost +SI:localuser:arman >/dev/null 2>&1 || :
xsetroot -solid '#243748' -cursor_name left_ptr
xhost +SI:localuser:arman >/dev/null 2>&1 || :
wallpaper=/etc/m7/wallpaper.jpg
[ ! -f /etc/m7/wallpaper-path ] || IFS= read -r wallpaper < /etc/m7/wallpaper-path
[ -f "$wallpaper" ] || wallpaper=/etc/m7/wallpaper.jpg
[ ! -x /usr/bin/hsetroot ] || hsetroot -fill "$wallpaper"
pcmanfm-qt --desktop --set-wallpaper "$wallpaper" --wallpaper-mode zoom >/tmp/m7-desktop.log 2>&1 &
desktop=$!
if [ -x /usr/bin/xfce4-panel ]; then
 xfce4-panel --disable-wm-check >/tmp/m7-panel.log 2>&1 &
else
 tint2 -c /etc/m7/tint2rc >/tmp/m7-panel.log 2>&1 &
fi
panel=$!
cleanup() { kill "$panel" "$desktop" 2>/dev/null || :; }
trap cleanup EXIT HUP INT TERM
openbox --config-file /etc/m7/openbox-rc.xml
