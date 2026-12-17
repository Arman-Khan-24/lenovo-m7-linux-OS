# Debian PC controls and hardware tools

Physical TB-7305F session, 17 December 2026. These applications run in standalone Debian ARMHF.

## Installed software

Crush v1.0.0 is installed at `/usr/local/bin/crush`. Its official Linux ARMv7 archive SHA256 is `e6d5603d0247b745a730b7f0758e4576ae9c8e1bfd905c3e87f6a32d06254f75`, verified on the tablet. `/sbin/m7-crush` starts a terminal as `arman`; provider authentication remains necessary.

Task Manager keeps the XFCE interface and adds Applications mode with grouped PSS totals and expandable processes. Kernel 4.9 reads `smaps`, since `smaps_rollup` is unavailable. Unknown or partial totals remain marked. Eight sanitizer regressions pass; the ARM build was launched physically and the user confirmed the app totals are understandable. All-user applications are enabled so Firefox and Crush under arman appear from the current root desktop.

Settings now includes Display brightness and Storage. Brightness clamps to 5–100%, debounces changes, respects screen-off state, and persists `/etc/m7/brightness`; startup restores it. User confirmed slider operation. Storage reports actual userdata filesystem usage/reserved/available space and user folder sizes. Cache/Trash cleanup requires confirmation; browser cache cleanup requires Firefox closed and never targets its profile.

Hardware Tools exposes installed lsusb, iw, wpa_cli, Bluetooth Settings, Minicom and a user-entered individual IP Nmap TCP scan. It does not add NFC/RFID/infrared/sub-GHz hardware. No target scan was run during setup.

## PC Control

The requested device role is Stream Deck, not Steam Deck. `pc-control-host.py` runs on the laptop at localhost:8768 through the user service `m7-pc-control.service`. It reads CPU, RAM, disk/network counters and readable user-process PSS. Installed desktop entries supply application names/icons. Controls accept fixed actions or validated desktop IDs and use subprocess argument lists, not a shell. Requests require the pairing token and reject browser Origin headers.

`m7-pc-control` is a native GTK tablet app. Deck uses touch-sized icon tiles and live gauges; Charts has telemetry cards, a CPU/RAM graph, throughput and quick controls. Apps lists installed PC applications; Memory displays top readable PSS totals. The reference UI is adapted to the physical 1024x600 display, leaving the 40px panel visible. Telemetry updates every 0.5 seconds, can pause, and do not use a browser engine or animated effects.

`m7-tablet-tunnel.service` forwards tablet loopback ports 8768 and 5907 to laptop loopback listeners over SSH. Pairing files are private and outside the repository. Existing model-provider credentials were not copied. Host-key checking is enabled. Current tablet address 10.168.148.145 is used by the tunnel, API display helper and display controller; changed DHCP addresses require updating these settings.

## External display

The existing laptop display controller gained an explicitly requested Linux transport, reusing its connector watchdog, XFCE layouts, x11vnc server, temporary VNC password and layout restoration. Debian TigerVNC replaces Android AVNC. The desktop server remains loopback-only and uses the SSH tunnel.

Extended layout (laptop 1366x768 plus tablet 1024x600) physically connected, and the user confirmed seeing it. Start/stop controls and separate shortcuts are installed. An always-visible Exit Display overlay closes the viewer and stops display mode; the user confirmed return to Debian. Start is available on the Deck, sidebar and desktop. F8 also opens the TigerVNC menu.

The connector watchdog recognizes the physical tablet serial. Start temporarily sets this on the diagnostic USB gadget; stop restores M7LINUXDIAG, preserving the existing host console udev rule. VID/PID and serial-console function remain unchanged.

Current stream transport is Wi-Fi plus USB device presence/charging. Experimental RNDIS enumerated but failed bidirectional traffic; it and its host profile were removed. Cable-only transport, audio and full unplug/reconnection coverage remain unfinished.

## Remaining foundations

Normal reboot returns preserved Android. Permanent Linux boot, a normal-user desktop, true suspend and physical shutdown validation remain unfinished. Wallpaper persistence, media playback and final shortcut coverage still need physical checks. No partitions were flashed.

## Verification updates

The four native pages and pause/resume passed on-device checks at 1000x504 content, within the 1024x600 screen and bottom-panel space. The native dashboard used about 38 MiB RSS before the final polling change. Half-second API sampling completed ten requests in five seconds; ordinary samples measured 31 ms and a top-app PSS sample 163 ms in the observed run. App PSS is sampled only while Memory view is visible. These are session observations, not guarantees. Browser/files/terminal/Task Manager/settings and desktop-entry launch controls passed API tests. Volume up/down/mute passed and original levels were restored. Media methods were verified with a temporary MPRIS fixture; actual playback and Lock PC still require physical validation.
