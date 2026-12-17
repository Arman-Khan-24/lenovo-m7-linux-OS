# Browser repair on the physical TB-7305F — 2026-12-13

The tablet initially ran stock Android 9. Its Debian 12 root filesystem remained
under `/data/linux`. The previously tested `RAM-ONLY-userdata-debian-v2.img`
was booted through fastboot without flashing a partition. Contrary to the older
handoff, Firefox ESR and sudo were already installed and `dpkg --audit` was clean.

## Changes deployed and checked

- `standalone/rcS` now brings up loopback networking. It was down on the first boot.
- The same startup script enables 384 MiB of LZ4 compressed RAM swap on the
  existing, unused zram device. It does not create a flash-backed swap file.
  Failure to initialize compressed swap does not stop the rest of startup.
- `standalone/firefox-user.js` records the existing low-memory Firefox profile
  and adds reduced motion, one-pass animated images, blocked autoplay, low-memory
  tab unloading, and a DuckDuckGo homepage. Crash recovery no longer automatically
  reopens the previous workload. History and bookmarks were retained.
- The existing desktop and panel launchers already launched Firefox as `arman`;
  they were retained. No browser sandbox bypass was introduced.

Deployed files are `/etc/m7/rcS` and
`/home/arman/.mozilla/firefox/m7.default/user.js` inside Debian. Their originals
are under `/var/backups/m7-browser-20261213/` on the tablet.

## Physical checks

Firefox was tested on the tablet's real Xorg display with its built-in Marionette
protocol. Wikipedia, MDN's JavaScript documentation, the GitHub profile page, and
DuckDuckGo returned rendered page content. MDN loaded JavaScript assets; GitHub
reported 19 style sheets and 65 loaded images. JavaScript evaluation and secure
HTTPS contexts were confirmed. YouTube's home interface reached a complete
document with its navigation and search prompt after a longer loading interval.
Video playback and authenticated workflows were not tested.

Google search returned an anti-bot challenge on the hotspot. That is not proof of
a broken OS or TLS stack. No challenge bypass was attempted.

A 1 MB transfer measured about 186 kB/s over tablet IPv4; IPv6 was slower and
timed out before completion. Firefox's existing IPv4 DNS preference and APT's
existing ForceIPv4 setting were retained. Wi-Fi signal was about -29 dBm with
power saving disabled. This one measurement does not establish sustained speed.

The multi-site Firefox session used about 590 MiB PSS after the YouTube test.
It is not evidence of a 400–500 MiB one-tab budget. Heavy sites remain demanding
on the approximately 953 MiB usable RAM tablet.

A clean reboot to bootloader and another temporary Debian boot verified automatic
loopback, active 384 MiB zram swap, Xorg, Wi-Fi DHCP/default route, HTTPS from
`arman`, and a running Bluetooth host. Bluetooth input was not reaccepted by the
user in this repair session. Firefox was restarted without its test-control flag.
The service readiness file alone is not an acceptance test for audio or power.

Private test logs and screenshots are in
`/home/aakaa/Projects/work/m7-browser-repair-20261213/` on the laptop. On-device
acceptance logs are in `/var/log/m7-standalone/`.

## Remaining limits

This repairs and verifies browsing on the existing standalone Debian prototype;
it does not complete the whole OS. The boot is still temporary. Normal reboot
returns to the preserved stock setup unless Debian is RAM-booted again. Boot,
system, recovery, bootloader and original calibration partitions were not flashed
or replaced. Audio, video decoding/playback, power management, permanent boot,
and broad everyday usability still require separate validation.
