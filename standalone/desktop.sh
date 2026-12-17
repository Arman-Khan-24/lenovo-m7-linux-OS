#!/bin/sh
set -eu
export DISPLAY=:0 XAUTHORITY=/run/m7-x11/Xauthority
unset LD_PRELOAD LD_LIBRARY_PATH WAYLAND_DISPLAY
mkdir -p /run/m7-x11 /tmp/.X11-unix
chmod 700 /run/m7-x11
chmod 1777 /tmp/.X11-unix
cookie=$(python3 -c 'import secrets; print(secrets.token_hex(16))')
xauth -f "$XAUTHORITY" add :0 . "$cookie"
exec xinit /bin/sh /opt/m35/bin/openbox-desktop.sh -- /usr/lib/xorg/Xorg :0 -config /etc/m7/xorg-standalone.conf -auth "$XAUTHORITY" -nolisten tcp -keeptty -novtswitch -sharevts -noreset -dpms -s 0 -logfile /tmp/m7-Xorg-standalone.log
