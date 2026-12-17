# Laptop-side integration

These are source templates for the tested local setup, not a portable one-command installer.

- Copy ../pc-control-host.py to ~/.local/share/m7-control/pc-control-host.py.
- Create a private pairing token at ~/.local/share/m7-control/token and matching tablet /etc/m7/pc-control.json. Keep both mode 600. Generate a dedicated SSH key; verify the tablet host key independently. Do not reuse or publish model-provider credentials.
- Adapt the example user services to your X11 display, authority path, tablet IP and private key/known-host files before enabling them.
- The current host API display helper and integration patch also contain the development tablet address; update these to match your tablet.
- tablet-display-linux.patch adds Linux transport support to the pre-existing laptop USB-display controller. It relies on that installation's connector watchdog, x11vnc and display layout code. The full external laptop installation is not bundled here.
- Tablet-side scripts: ../m7-pc-control, ../launchers/. Install python3-gi, GTK3, python3-gi-cairo and tigervnc-viewer. The optional display overlay is started automatically by the patched controller.

The native tablet desktop does not require this PC controller or a VNC server to boot. Full operational limits are in ../../docs/25-pc-control-and-tools.md.
