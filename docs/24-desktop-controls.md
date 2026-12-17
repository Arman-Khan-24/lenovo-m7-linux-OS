# Desktop, Settings and physical controls — 2026-12-13

These changes run on the physical TB-7305F's standalone Debian filesystem under
Android userdata. They do not make Linux the permanent boot OS or flash firmware.

## Desktop components

- Openbox remains the window manager.
- `xfce4-panel` provides a single 40-pixel bottom panel. Its native applications
  menu, launchers, window list, volume plugin and clock are combined with small
  genmon adapters for the tablet's existing Wi-Fi, Bluetooth and battery backends.
- Debian's genmon 4.1.1 reads `genmon-N.rc` files, unlike the newer plugin on the
  Arch laptop, which reads these properties from xfconf. The deployment uses the
  matching RC files in `standalone/xfce-panel/`.
- The existing PCManFM-Qt handles the desktop background and shortcut icons. The
  desktop directory is `/home/arman/Desktop`, configured through root's XDG user
  directories because the current desktop session still runs as root.
- Browser, Files, Terminal, Settings and Task Manager shortcuts are installed.
- `xfce4-taskmanager` supplies live CPU/memory graphs and per-process information.
- `xfce4-notifyd` and `notify-send` provide a replaceable volume notification.

The shared session D-Bus belongs to the Openbox desktop session, rather than the
panel process, so restarting the panel does not destroy its bus. The address is
published in root-readable `/run/m7/desktop-bus` for physical-key launches.

## Native Settings

`m7-settings` retains the existing command/network backends. Its UI is lazily
loaded from `/usr/lib/m7/settings_ui.py`; panel polling and media-key commands do
not import GTK. The old Tk interface was removed from the active source.

The GTK 3 interface has Wi-Fi, Bluetooth, Sound, Power, Wallpaper and System pages.
The System page reports actual processor, memory, swap, storage, kernel and uptime
data and launches Task Manager. Sound polls the backend only while its page is
visible so physical volume changes update the slider. Wallpaper selection is
copied into the user's Pictures directory, applied through PCManFM-Qt and saved
in `/etc/m7/wallpaper-path` for subsequent boots. The initial GTK Settings process
was measured at about 32 MiB RSS; this is one observation, not a resource ceiling.

## Physical keys and shutdown

`m7-keys` finds the `mtk-kpd` device by name. It owns the three physical keys with
EVIOCGRAB so volume changes are not also handled by Xorg. Bluetooth media keys
continue through Openbox's bindings. A bounded worker queue processes volume
events; commands use the explicit `/run/m7pulse/native` server and clamp volume
to 0–100 percent. One replaceable volume notification provides visual feedback.

User-selected power behavior is short press for screen off/on and a hold of about
1.2 seconds for the Power page. Screen off changes only backlight brightness;
this is not system suspend. A framebuffer FBIOBLANK power-down test left the
physical display black even after unblanking. A reboot recovered the display.
The active implementation no longer uses framebuffer blank/unblank for the key.
The user subsequently confirmed the power button worked.

The previous PID 1 shutdown routine killed only originally tracked process groups
and then waited indefinitely for adopted, detached services. `standalone/init.c`
now terminates all userspace processes in its PID namespace, allows bounded TERM
and KILL grace periods, reaps without blocking, syncs and requests reboot/poweroff.
A private PID-namespace test with a detached sleeping child completed successfully;
an unrelated host sentinel survived. The ARMHF binary was statically rebuilt and
booted on the physical tablet. Its SHA-256 is
`fe088848a353f076e369a4546fc0ea750e633f9e1d3e521417f08b8ce4bc8435`.

## Deployment locations

Source files live in `standalone/`. Active tablet files include:

- `/sbin/m7-settings`, `/sbin/m7-keys`, `/sbin/m7-boot-services`, `/sbin/m7-init`
- `/usr/lib/m7/settings_ui.py`
- `/opt/m35/bin/openbox-desktop.sh`
- `/etc/m7/openbox-rc.xml`, `/etc/m7/openbox-menu.xml`
- `/root/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml`
- `/root/.config/xfce4/panel/genmon-*.rc` and launcher directories

Packages added: `xfce4-panel`, `xfce4-genmon-plugin`, `xfce4-pulseaudio-plugin`,
`python3-gi`, `gir1.2-gtk-3.0`, `xfce4-taskmanager`, `xfce4-notifyd`, `libnotify-bin`.
Dependencies use Debian's normal authenticated APT repositories.

Original files and the previous PID 1 are preserved under
`/var/backups/m7-panel-20261213/` on the tablet. Private build/test evidence and
screenshots are under `/home/aakaa/Projects/work/m7-browser-repair-20261213/` on
the laptop. Do not treat daemon readiness labels as hardware acceptance results.
