# Tablet-only hardware-tool scope

User constraint, 17 December 2026: no external hardware. Crush work is paused.

The tablet can be a Linux network/security toolkit. It cannot reproduce Flipper Zero's dedicated NFC/RFID, infrared or sub-GHz frontends without the corresponding physical hardware.

Current software includes Nmap, Wi-Fi inspection, USB device listing, serial tools, and the existing vendor Bluetooth keyboard/mouse stack. Network tools operate through normal Wi-Fi connectivity; they are not proof of monitor mode or injection support.

Physical inspection of `iw list` reported managed/AP/P2P modes (plus IBSS on another advertised PHY), with no monitor mode advertised. Do not claim Wi-Fi monitor/injection capability or replace the working driver merely to make that claim.

The running kernel reports CONFIG_USB_F_HID=y and CONFIG_USB_CONFIGFS_F_HID=y. This makes USB keyboard/mouse emulation and user-selected macros a reasonable next prototype. Kernel configuration alone does not validate a working HID gadget, host enumeration or key delivery. Preserve the diagnostic serial function and test harmless text/shortcut macros on the owner's PC first.

Bluetooth device discovery and BLE exploration need integration with the vendor stack; standard BlueZ command availability alone is not evidence that this MediaTek controller works through BlueZ. Keep the already-working keyboard/mouse route intact.

Built-in NFC/RFID, sub-GHz and infrared support is not implemented or claimed. A software-only port of the Flipper UI/firmware would not supply those missing transceivers.
