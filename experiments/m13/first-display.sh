#!/bin/sh
# Run inside an already prepared ARMHF chroot.
set -eu
case ${1:-} in
    hwcomposer)
        exec /root/qml/qml-start.sh /root/m13/FirstDisplay.qml
        ;;
    headless)
        export XDG_RUNTIME_DIR=/run/m13
        install -d -m 700 "$XDG_RUNTIME_DIR"
        export LD_LIBRARY_PATH=/opt/wlr/lib/arm-linux-gnueabihf:/usr/lib/arm-linux-gnueabihf:/opt/hybris/lib
        export WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1
        export LIBGL_ALWAYS_SOFTWARE=1 MESA_SHADER_CACHE_DISABLE=true
        export QT_QUICK_BACKEND=software QT_QPA_PLATFORM=wayland
        export QT_WAYLAND_DISABLE_WINDOWDECORATION=1
        unset EGL_PLATFORM
        exec /opt/wlr/bin/cage -r -- /usr/bin/env WAYLAND_DEBUG=1 \
            /root/qml/m7-launcher /root/m13/FirstDisplay.qml
        ;;
    *)
        echo "Usage: $0 hwcomposer|headless" >&2
        exit 2
        ;;
esac
