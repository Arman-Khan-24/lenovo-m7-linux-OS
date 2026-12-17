"""Native GTK settings for the M7; hardware operations stay in m7-settings."""
import os
from pathlib import Path
import re
import shutil
import subprocess
import threading
import time
import platform

import gi
gi.require_version('Gtk', '3.0')
from gi.repository import Gtk, Gdk, GdkPixbuf, GLib


class SettingsWindow(Gtk.Window):
    def __init__(self, backend, page='wifi'):
        super().__init__(title='Settings')
        self.set_wmclass('m7-settings', 'm7-settings')
        self.backend = backend
        self.closed = False
        self.volume_timer = None
        self.refreshing_sound = False
        self.sound_polling = False
        self.brightness_timer = None
        self.set_default_size(880, 500)
        self.set_size_request(740, 420)
        self.set_position(Gtk.WindowPosition.CENTER)
        self.get_style_context().add_class('m7-settings')
        self.connect('destroy', self.on_close)
        Gtk.Settings.get_default().set_property('gtk-application-prefer-dark-theme', False)
        css = Gtk.CssProvider()
        css.load_from_data(b'''
            .m7-settings { background: #f7f8fa; color: #20252d; }
            .m7-sidebar { background: #eef0f3; border-right: 1px solid #dfe3e8; }
            .m7-sidebar row { margin: 3px 9px; border-radius: 7px; padding: 11px 9px; }
            .m7-sidebar row:selected { background: #dce9fb; color: #1552a0; }
            .m7-heading { font-size: 22px; font-weight: 700; }
            .m7-muted { color: #697483; }
            .m7-group { background: #ffffff; border: 1px solid #dfe3e8; border-radius: 10px; padding: 14px; }
            .m7-network { background: #ffffff; border: 1px solid #dfe3e8; border-radius: 10px; }
            .m7-network row { padding: 10px 12px; border-bottom: 1px solid #edf0f3; }
            .m7-settings button { min-height: 27px; }
            .m7-battery { font-size: 34px; font-weight: 700; }
        ''')
        Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        header = Gtk.HeaderBar(title='Settings', subtitle='Lenovo Tab M7', show_close_button=True)
        self.set_titlebar(header)
        refresh = Gtk.Button.new_from_icon_name('view-refresh-symbolic', Gtk.IconSize.BUTTON)
        refresh.set_tooltip_text('Refresh current page')
        refresh.connect('clicked', lambda *_: self.refresh())
        header.pack_end(refresh)
        self.spinner = Gtk.Spinner()
        header.pack_end(self.spinner)

        layout = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.add(layout)
        content = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL)
        layout.pack_start(content, True, True, 0)
        self.sidebar = Gtk.ListBox(selection_mode=Gtk.SelectionMode.SINGLE)
        self.sidebar.set_size_request(180, -1)
        self.sidebar.get_style_context().add_class('m7-sidebar')
        content.pack_start(self.sidebar, False, False, 0)
        self.stack = Gtk.Stack(transition_type=Gtk.StackTransitionType.NONE)
        content.pack_start(self.stack, True, True, 0)
        self.pages = ['wifi', 'bluetooth', 'sound', 'display', 'power', 'wallpaper', 'storage', 'about']
        for key, title, icon in [('wifi', 'Wi-Fi', 'network-wireless-symbolic'),
                                 ('bluetooth', 'Bluetooth', 'bluetooth-symbolic'),
                                 ('sound', 'Sound', 'audio-volume-high-symbolic'),
                                 ('display', 'Display', 'video-display-symbolic'),
                                 ('power', 'Power', 'battery-symbolic'),
                                 ('wallpaper', 'Wallpaper', 'preferences-desktop-wallpaper-symbolic'),
                                 ('storage', 'Storage', 'drive-harddisk-symbolic'),
                                 ('about', 'System', 'computer-symbolic')]:
            row = Gtk.ListBoxRow()
            row.page = key
            line = Gtk.Box(spacing=12)
            line.pack_start(Gtk.Image.new_from_icon_name(icon, Gtk.IconSize.BUTTON), False, False, 0)
            line.pack_start(Gtk.Label(label=title, xalign=0), False, False, 0)
            row.add(line)
            self.sidebar.add(row)
        self.sidebar.connect('row-selected', self.on_page)
        self.message = Gtk.Label(label='', xalign=0)
        self.message.set_margin_start(198)
        self.message.set_margin_bottom(7)
        self.message.get_style_context().add_class('m7-muted')
        layout.pack_end(self.message, False, False, 0)
        self.build_wifi()
        self.build_bluetooth()
        self.build_sound()
        self.build_display()
        self.build_power()
        self.build_wallpaper()
        self.build_storage()
        self.build_system()
        self.show_all()
        selected = {'system': 'power', 'volume': 'sound'}.get(page, page)
        self.sidebar.select_row(self.sidebar.get_row_at_index(self.pages.index(selected) if selected in self.pages else 0))
        self.poll_timer = GLib.timeout_add(600, self.poll_sound)

    def on_close(self, *_):
        self.closed = True
        if self.volume_timer:
            GLib.source_remove(self.volume_timer)
        if self.brightness_timer:
            GLib.source_remove(self.brightness_timer)
        if hasattr(self, 'poll_timer'):
            GLib.source_remove(self.poll_timer)
        Gtk.main_quit()

    def label(self, text, style=None):
        widget = Gtk.Label(label=text, xalign=0)
        widget.set_line_wrap(True)
        if style:
            widget.get_style_context().add_class(style)
        return widget

    def page(self, name, title, subtitle):
        body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
        body.set_border_width(24)
        body.pack_start(self.label(title, 'm7-heading'), False, False, 0)
        body.pack_start(self.label(subtitle, 'm7-muted'), False, False, 0)
        scroll = Gtk.ScrolledWindow()
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        scroll.add(body)
        self.stack.add_named(scroll, name)
        return body

    def group(self, body):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        box.get_style_context().add_class('m7-group')
        body.pack_start(box, False, False, 0)
        return box

    def button(self, text, callback, suggested=False):
        button = Gtk.Button(label=text)
        button.connect('clicked', callback)
        if suggested:
            button.get_style_context().add_class('suggested-action')
        return button

    def work(self, operation, done=None, message=None):
        if message:
            self.message.set_text(message)
        self.spinner.start()
        def worker():
            try:
                value, error = operation(), None
            except Exception as exc:
                value, error = None, str(exc)
            def finish():
                if self.closed:
                    return False
                self.spinner.stop()
                if error:
                    self.message.set_text(error)
                elif done:
                    done(value)
                return False
            GLib.idle_add(finish)
        threading.Thread(target=worker, daemon=True).start()

    def on_page(self, _, row):
        if row:
            self.stack.set_visible_child_name(row.page)
            self.message.set_text('')
            self.refresh()

    def refresh(self):
        page = self.stack.get_visible_child_name()
        if page == 'wifi':
            self.refresh_wifi()
        elif page == 'bluetooth':
            self.refresh_bluetooth()
        elif page == 'sound':
            self.work(self.backend.volume_info, self.update_sound)
        elif page == 'power':
            self.update_power()
        elif page == 'display':
            self.update_brightness()
        elif page == 'storage':
            self.refresh_storage()
        elif page == 'wallpaper':
            self.update_wallpaper()
        elif page == 'about':
            self.update_system()

    def build_wifi(self):
        body = self.page('wifi', 'Wi-Fi', 'Connect your tablet to a wireless network.')
        group = self.group(body)
        self.wifi_name = self.label('Checking connection…')
        group.pack_start(self.wifi_name, False, False, 0)
        self.wifi_detail = self.label('', 'm7-muted')
        group.pack_start(self.wifi_detail, False, False, 0)
        actions = Gtk.Box(spacing=8)
        actions.pack_start(self.button('Reconnect', self.reconnect_wifi), False, False, 0)
        actions.pack_start(self.button('Disconnect', self.disconnect_wifi), False, False, 0)
        group.pack_start(actions, False, False, 0)
        heading = Gtk.Box()
        heading.pack_start(self.label('Available networks'), True, True, 0)
        heading.pack_end(self.button('Scan', self.scan_wifi), False, False, 0)
        body.pack_start(heading, False, False, 0)
        self.networks = Gtk.ListBox(selection_mode=Gtk.SelectionMode.NONE)
        self.networks.get_style_context().add_class('m7-network')
        body.pack_start(self.networks, False, False, 0)
        other = self.button('Connect to another network…', lambda *_: self.connect_dialog('', 'WPA2/PSK'))
        other.set_halign(Gtk.Align.START)
        body.pack_start(other, False, False, 0)

    def refresh_wifi(self):
        def done(value):
            info, networks = value
            connected = info['state'] == 'COMPLETED' and info['ip'] != 'No IP'
            self.wifi_name.set_markup('<b>' + GLib.markup_escape_text(info['ssid'] if connected else 'Not connected') + '</b>')
            self.wifi_detail.set_text(f"Connected · {info['ip']} · {info['signal']}" if connected else 'Choose a network below, or reconnect to your saved hotspot.')
            for row in self.networks.get_children():
                self.networks.remove(row)
            if not networks:
                row = Gtk.ListBoxRow()
                row.add(self.label('No networks listed. Tap Scan to search.', 'm7-muted'))
                self.networks.add(row)
            for ssid, signal, security, _, _ in networks:
                row = Gtk.ListBoxRow()
                line = Gtk.Box(spacing=10)
                line.pack_start(Gtk.Image.new_from_icon_name('network-wireless-symbolic', Gtk.IconSize.BUTTON), False, False, 0)
                names = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
                names.pack_start(self.label(ssid), False, False, 0)
                names.pack_start(self.label('Connected' if connected and ssid == info['ssid'] else security, 'm7-muted'), False, False, 0)
                line.pack_start(names, True, True, 0)
                if not (connected and ssid == info['ssid']):
                    line.pack_end(self.button('Connect', lambda *_, s=ssid, sec=security: self.connect_dialog(s, sec)), False, False, 0)
                row.add(line)
                self.networks.add(row)
            self.networks.show_all()
        self.work(lambda: (self.backend.get_wifi_info(), self.backend.parse_scan_results()), done)

    def scan_wifi(self, *_):
        def operation():
            self.backend.wpa_cli('scan')
            time.sleep(2)
        self.work(operation, lambda _: (self.message.set_text('Scan complete'), self.refresh_wifi()), 'Searching for networks…')

    def connect_dialog(self, ssid, security):
        dialog = Gtk.Dialog(title='Connect to Wi-Fi', transient_for=self, modal=True)
        dialog.add_buttons('Cancel', Gtk.ResponseType.CANCEL, 'Connect', Gtk.ResponseType.OK)
        dialog.set_default_response(Gtk.ResponseType.OK)
        box = dialog.get_content_area()
        box.set_border_width(18)
        box.set_spacing(12)
        name = Gtk.Entry(text=ssid, placeholder_text='Network name')
        box.add(self.label('Network name'))
        box.add(name)
        password = Gtk.Entry(visibility=False, placeholder_text='Password', activates_default=True)
        if security != 'Open':
            box.add(self.label('Password'))
            box.add(password)
            show = Gtk.CheckButton(label='Show password')
            show.connect('toggled', lambda widget: password.set_visibility(widget.get_active()))
            box.add(show)
        dialog.show_all()
        answer = dialog.run()
        chosen, secret = name.get_text().strip(), password.get_text()
        dialog.destroy()
        if answer != Gtk.ResponseType.OK:
            return
        if not chosen or (security != 'Open' and not 8 <= len(secret) <= 63):
            self.message.set_text('Enter a network name and an 8–63 character password.')
            return
        def operation():
            self.backend.save_wpa_conf(chosen, secret)
            return self.wifi_connect()
        self.work(operation, self.wifi_finished, 'Connecting…')

    def wifi_connect(self):
        self.backend.run_cmd(['pkill', '-TERM', 'wpa_supplicant'])
        time.sleep(0.7)
        self.backend.run_cmd(['/sbin/m7-wifi-up'], timeout=15)
        for _ in range(15):
            if self.backend.get_wifi_info()['state'] == 'COMPLETED':
                break
            time.sleep(1)
        self.backend.run_cmd(['/bin/busybox', 'udhcpc', '-i', 'wlan0', '-n', '-q', '-t', '5', '-T', '3', '-s', '/sbin/m7-dhcp-hook'], timeout=20)
        return self.backend.get_wifi_info()

    def wifi_finished(self, info):
        self.message.set_text('Connected' if info['state'] == 'COMPLETED' and info['ip'] != 'No IP' else 'Could not connect. Check the hotspot and password.')
        self.refresh_wifi()

    def reconnect_wifi(self, *_):
        self.work(self.wifi_connect, self.wifi_finished, 'Reconnecting…')

    def disconnect_wifi(self, *_):
        self.work(lambda: self.backend.wpa_cli('disconnect'), lambda _: self.refresh_wifi())

    def build_bluetooth(self):
        body = self.page('bluetooth', 'Bluetooth', 'Connect your saved phone keyboard and mouse.')
        group = self.group(body)
        self.bluetooth_name = self.label('Saved keyboard & mouse')
        group.pack_start(self.bluetooth_name, False, False, 0)
        self.bluetooth_state = self.label('Checking connection…', 'm7-muted')
        group.pack_start(self.bluetooth_state, False, False, 0)
        actions = Gtk.Box(spacing=8)
        actions.add(self.button('Connect', self.connect_bluetooth, True))
        actions.add(self.button('Disconnect', self.disconnect_bluetooth))
        group.pack_start(actions, False, False, 0)
        details = Gtk.Expander(label='Device details')
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        box.set_border_width(12)
        box.add(self.label('Bluetooth address', 'm7-muted'))
        self.peer = Gtk.Entry(placeholder_text='00:00:00:00:00:00')
        box.add(self.peer)
        details.add(box)
        body.pack_start(details, False, False, 0)

    def refresh_bluetooth(self):
        def done(info):
            state = info['state'] if info['host'] == 'Running' else 'Disconnected'
            friendly = {'Host Active (Waiting Peer)': 'Ready to connect', 'Disconnected / Waiting': 'Waiting for your phone', 'Stopped': 'Disconnected'}
            self.bluetooth_state.set_text(friendly.get(state, state))
            if not self.peer.has_focus():
                self.peer.set_text('' if info['peer'] == '-' else info['peer'])
        self.work(self.backend.get_bt_info, done)

    def connect_bluetooth(self, *_):
        peer = self.peer.get_text().strip().lower()
        if not re.fullmatch(r'([0-9a-f]{2}:){5}[0-9a-f]{2}', peer):
            self.message.set_text('Add your phone’s Bluetooth address under Device details.')
            return
        def operation():
            self.backend.BT_PEER.write_text(peer)
            os.chmod(self.backend.BT_PEER, 0o600)
            self.backend.run_cmd(['pkill', '-x', 'm7-bt-host'])
            self.backend.run_cmd(['/sbin/m7-bt-start'], timeout=15)
            time.sleep(2)
        self.work(operation, lambda _: (self.message.set_text('Connection requested'), self.refresh_bluetooth()), 'Connecting…')

    def disconnect_bluetooth(self, *_):
        self.work(lambda: self.backend.run_cmd(['pkill', '-x', 'm7-bt-host']), lambda _: self.refresh_bluetooth())

    def build_sound(self):
        body = self.page('sound', 'Sound', 'Adjust speaker volume and mute playback.')
        group = self.group(body)
        line = Gtk.Box()
        line.pack_start(self.label('Speaker volume'), True, True, 0)
        self.volume_text = self.label('—')
        line.pack_end(self.volume_text, False, False, 0)
        group.pack_start(line, False, False, 0)
        self.volume = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 5)
        self.volume.set_draw_value(False)
        self.volume.connect('value-changed', self.volume_changed)
        group.pack_start(self.volume, False, False, 0)
        line = Gtk.Box()
        line.pack_start(self.label('Mute'), True, True, 0)
        self.mute = Gtk.Switch()
        self.mute.connect('notify::active', self.mute_changed)
        line.pack_end(self.mute, False, False, 0)
        group.pack_start(line, False, False, 0)
        test = self.button('Test sound', self.test_sound)
        test.set_halign(Gtk.Align.START)
        body.pack_start(test, False, False, 0)

    def update_sound(self, value):
        volume, muted = value
        self.refreshing_sound = True
        self.volume.set_sensitive(volume is not None)
        self.mute.set_sensitive(volume is not None)
        self.volume.set_value(min(100, volume or 0))
        self.volume_text.set_text(f'{volume}%' if volume is not None else 'Unavailable')
        self.mute.set_active(muted)
        self.refreshing_sound = False

    def poll_sound(self):
        if self.closed:
            return False
        if self.stack.get_visible_child_name() != 'sound' or self.sound_polling or self.volume_timer:
            return True
        self.sound_polling = True
        def worker():
            value = self.backend.volume_info()
            def finish():
                self.sound_polling = False
                if not self.closed and self.stack.get_visible_child_name() == 'sound' and not self.volume_timer:
                    self.update_sound(value)
                return False
            GLib.idle_add(finish)
        threading.Thread(target=worker, daemon=True).start()
        return True

    def volume_changed(self, widget):
        if self.refreshing_sound:
            return
        value = round(widget.get_value())
        self.volume_text.set_text(f'{value}%')
        if self.volume_timer:
            GLib.source_remove(self.volume_timer)
        def apply():
            self.volume_timer = None
            self.work(lambda: self.backend.run_cmd(self.backend.PULSE + ['set-sink-volume', 'm7', f'{value}%'], timeout=2), self.sound_result)
            return False
        self.volume_timer = GLib.timeout_add(180, apply)

    def sound_result(self, result):
        self.message.set_text('' if result[0] == 0 else 'The sound service is unavailable.')

    def mute_changed(self, widget, *_):
        if not self.refreshing_sound:
            value = '1' if widget.get_active() else '0'
            self.work(lambda: self.backend.run_cmd(self.backend.PULSE + ['set-sink-mute', 'm7', value], timeout=2), self.sound_result)

    def test_sound(self, *_):
        self.work(lambda: self.backend.run_cmd(['env', 'PULSE_SERVER=unix:/run/m7pulse/native', 'paplay', '/usr/share/sounds/alsa/Front_Center.wav'], timeout=8), self.sound_result, 'Playing test sound…')

    def build_display(self):
        body = self.page('display', 'Display', 'Adjust screen brightness. Your level is saved for the next startup.')
        group = self.group(body)
        self.brightness_text = self.label('Brightness')
        group.pack_start(self.brightness_text, False, False, 0)
        self.brightness = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 5, 100, 1)
        self.brightness.set_draw_value(False)
        self.brightness.connect('value-changed', self.brightness_changed)
        group.pack_start(self.brightness, False, False, 0)

    def update_brightness(self):
        try:
            base = Path('/sys/class/leds/lcd-backlight')
            self.brightness_max = int((base / 'max_brightness').read_text())
            current = int((base / 'brightness').read_text())
            self.updating_brightness = True
            self.brightness.set_value(max(5, round(current * 100 / self.brightness_max)))
            self.brightness_text.set_text(f'Brightness · {round(self.brightness.get_value())}%')
            self.brightness.set_sensitive(True)
        except (OSError, ValueError, ZeroDivisionError):
            self.brightness.set_sensitive(False)
            self.brightness_text.set_text('Brightness control unavailable')
        finally:
            self.updating_brightness = False

    def brightness_changed(self, widget):
        if getattr(self, 'updating_brightness', True):
            return
        percent = round(widget.get_value())
        self.brightness_text.set_text(f'Brightness · {percent}%')
        if self.brightness_timer:
            GLib.source_remove(self.brightness_timer)
        def apply():
            self.brightness_timer = None
            try:
                value = max(1, round(percent * self.brightness_max / 100))
                Path('/etc/m7/brightness').write_text(str(value) + '\n')
                Path('/run/m7/screen-brightness').write_text(str(value))
                if not Path('/run/m7/screen-off').exists():
                    Path('/sys/class/leds/lcd-backlight/brightness').write_text(str(value))
            except OSError as error:
                self.message.set_text(str(error))
            return False
        self.brightness_timer = GLib.timeout_add(150, apply)

    def build_storage(self):
        body = self.page('storage', 'Storage', 'Space on the tablet’s Linux and shared userdata storage.')
        group = self.group(body)
        self.storage_summary = self.label('Calculating…')
        group.pack_start(self.storage_summary, False, False, 0)
        self.storage_bar = Gtk.ProgressBar(show_text=True)
        group.pack_start(self.storage_bar, False, False, 0)
        self.storage_folders = {}
        group = self.group(body)
        for name in ('Downloads', 'Documents', 'Pictures'):
            line = Gtk.Box(spacing=12)
            value = self.label(name)
            self.storage_folders[name] = value
            line.pack_start(value, True, True, 0)
            line.pack_end(self.button('Open', lambda _, n=name: self.open_folder(n)), False, False, 0)
            group.pack_start(line, False, False, 0)
        group = self.group(body)
        self.cache_size = self.label('Browser cache: calculating…')
        group.pack_start(self.cache_size, False, False, 0)
        group.pack_start(self.label('Cache cleanup preserves bookmarks, passwords and browsing history. Close Firefox first.', 'm7-muted'), False, False, 0)
        group.pack_start(self.button('Clear browser cache…', lambda *_: self.clean_storage('cache')), False, False, 0)
        self.trash_size = self.label('Trash: calculating…')
        group.pack_start(self.trash_size, False, False, 0)
        group.pack_start(self.button('Empty Trash…', lambda *_: self.clean_storage('trash')), False, False, 0)

    @staticmethod
    def storage_targets(kind):
        if kind == 'cache':
            return [Path('/home/arman/.cache/mozilla/firefox')]
        return [Path(home) / '.local/share/Trash' / part
                for home in ('/home/arman', '/root') for part in ('files', 'info')]

    @staticmethod
    def folder_bytes(path):
        if not path.exists() or path.is_symlink():
            return 0
        result = subprocess.run(['du', '-sx', '-B1', str(path)], capture_output=True, text=True, timeout=20)
        if result.returncode:
            raise OSError('Could not measure ' + str(path))
        return int(result.stdout.split()[0])

    def refresh_storage(self):
        def measure():
            disk = shutil.disk_usage('/')
            folders = {name: self.folder_bytes(Path('/home/arman') / name) for name in self.storage_folders}
            sizes = {kind: sum(self.folder_bytes(p) for p in self.storage_targets(kind)) for kind in ('cache', 'trash')}
            return disk, folders, sizes
        def display(result):
            disk, folders, sizes = result
            reserved = max(0, disk.total - disk.used - disk.free)
            self.storage_summary.set_text(f'{disk.used / 2**30:.2f} GiB used · {disk.free / 2**30:.2f} GiB available\n{disk.total / 2**30:.2f} GiB total · {reserved / 2**30:.2f} GiB reserved by filesystem')
            self.storage_bar.set_fraction(disk.used / disk.total)
            self.storage_bar.set_text(f'{disk.used / disk.total:.0%} used')
            for name, size in folders.items():
                self.storage_folders[name].set_text(f'{name} · {size / 2**20:.1f} MiB')
            self.cache_size.set_text(f'Browser cache · {sizes["cache"] / 2**20:.1f} MiB')
            self.trash_size.set_text(f'Trash · {sizes["trash"] / 2**20:.1f} MiB')
        self.work(measure, display)

    def open_folder(self, name):
        folder = Path('/home/arman') / name
        folder.mkdir(exist_ok=True)
        os.chown(folder, 1000, 1000)
        subprocess.Popen(['pcmanfm-qt', str(folder)], start_new_session=True)

    def clean_storage(self, kind):
        title = 'Clear browser cache?' if kind == 'cache' else 'Permanently empty Trash?'
        dialog = Gtk.MessageDialog(transient_for=self, modal=True, message_type=Gtk.MessageType.QUESTION,
                                   buttons=Gtk.ButtonsType.OK_CANCEL, text=title)
        dialog.format_secondary_text('Cached website files will be removed.' if kind == 'cache' else 'Deleted files cannot be restored from Trash after this.')
        answer = dialog.run()
        dialog.destroy()
        if answer != Gtk.ResponseType.OK:
            return
        def clean():
            if kind == 'cache' and subprocess.run(['pgrep', '-u', '1000', '-f', 'firefox'], stdout=subprocess.DEVNULL).returncode == 0:
                raise ValueError('Close Firefox before clearing its cache.')
            for path in self.storage_targets(kind):
                if path.resolve() != path or path.is_symlink():
                    raise ValueError('Cleanup stopped: storage folder is a symbolic link.')
                if path.is_dir():
                    for child in path.iterdir():
                        if child.is_dir() and not child.is_symlink():
                            shutil.rmtree(child)
                        else:
                            child.unlink()
        self.work(clean, lambda _: (self.refresh_storage(), self.message.set_text('Cleanup complete')))

    def build_power(self):
        body = self.page('power', 'Power', 'Battery status and power controls.')
        group = self.group(body)
        self.battery = self.label('—', 'm7-battery')
        group.pack_start(self.battery, False, False, 0)
        self.battery_state = self.label('', 'm7-muted')
        group.pack_start(self.battery_state, False, False, 0)
        self.battery_level = Gtk.LevelBar(min_value=0, max_value=100)
        group.pack_start(self.battery_level, False, False, 0)
        group = self.group(body)
        group.pack_start(self.label('Power button'), False, False, 0)
        group.pack_start(self.label('Press to turn the screen off or on. Hold for the power menu.', 'm7-muted'), False, False, 0)
        actions = Gtk.Box(spacing=10)
        shutdown = self.button('Shut down…', lambda *_: self.power_action('poweroff'))
        shutdown.get_style_context().add_class('destructive-action')
        actions.add(shutdown)
        actions.add(self.button('Restart…', lambda *_: self.power_action('reboot')))
        body.pack_start(actions, False, False, 0)
        body.reorder_child(actions, 2)

    def update_power(self):
        capacity, state = self.backend.battery_info()
        self.battery.set_text(f'{capacity}%' if capacity is not None else '—')
        self.battery_state.set_text(state)
        self.battery_level.set_value(capacity or 0)

    def power_action(self, action):
        name = 'Shut down' if action == 'poweroff' else 'Restart'
        dialog = Gtk.MessageDialog(transient_for=self, modal=True, message_type=Gtk.MessageType.QUESTION, buttons=Gtk.ButtonsType.NONE, text=name + ' the tablet?')
        dialog.format_secondary_text('Save your work before continuing.')
        dialog.add_buttons('Cancel', Gtk.ResponseType.CANCEL, name, Gtk.ResponseType.OK)
        answer = dialog.run()
        dialog.destroy()
        if answer == Gtk.ResponseType.OK:
            subprocess.Popen(['/sbin/m7-power', action], start_new_session=True)

    def build_wallpaper(self):
        body = self.page('wallpaper', 'Wallpaper', 'Choose a picture. Your selection is saved for the next startup.')
        self.wallpaper = Gtk.Image()
        preview = self.group(body)
        preview.pack_start(self.wallpaper, False, False, 0)
        actions = Gtk.Box(spacing=10)
        actions.add(self.button('Choose picture…', self.choose_wallpaper, True))
        actions.add(self.button('Use default', lambda *_: self.apply_wallpaper('/etc/m7/wallpaper.jpg')))
        body.pack_start(actions, False, False, 0)

    def update_wallpaper(self):
        config = Path('/etc/m7/wallpaper-path')
        path = config.read_text().strip() if config.exists() else '/etc/m7/wallpaper.jpg'
        try:
            self.wallpaper.set_from_pixbuf(GdkPixbuf.Pixbuf.new_from_file_at_scale(path, 440, 160, True))
        except GLib.Error:
            self.wallpaper.set_from_icon_name('image-missing', Gtk.IconSize.DIALOG)

    def choose_wallpaper(self, *_):
        pictures = Path('/home/arman/Pictures')
        pictures.mkdir(parents=True, exist_ok=True)
        os.chown(pictures, 1000, 1000)
        dialog = Gtk.FileChooserDialog(title='Choose a wallpaper', transient_for=self, action=Gtk.FileChooserAction.OPEN)
        dialog.add_buttons('Cancel', Gtk.ResponseType.CANCEL, 'Use picture', Gtk.ResponseType.OK)
        dialog.set_current_folder(str(pictures))
        images = Gtk.FileFilter()
        images.set_name('Pictures')
        for suffix in ('png', 'jpg', 'jpeg', 'bmp'):
            images.add_pattern('*.' + suffix)
            images.add_pattern('*.' + suffix.upper())
        dialog.add_filter(images)
        answer = dialog.run()
        path = dialog.get_filename()
        dialog.destroy()
        if answer != Gtk.ResponseType.OK or not path:
            return
        folder = pictures / 'Wallpapers'
        folder.mkdir(exist_ok=True)
        os.chown(folder, 1000, 1000)
        target = folder / ('wallpaper' + Path(path).suffix.lower())
        try:
            if Path(path).resolve() != target.resolve():
                shutil.copyfile(path, target)
            os.chown(target, 1000, 1000)
        except OSError as error:
            self.message.set_text(str(error))
            return
        self.apply_wallpaper(str(target))

    def apply_wallpaper(self, path):
        def operation():
            # The desktop manager owns the visible background and shortcut icons.
            result = self.backend.run_cmd(['pcmanfm-qt', '--set-wallpaper', path, '--wallpaper-mode', 'zoom'], timeout=5)
            if result[0]:
                raise ValueError('This picture could not be opened. Choose a PNG or JPEG image.')
            Path('/etc/m7/wallpaper-path').write_text(path + '\n')
        self.work(operation, lambda _: (self.update_wallpaper(), self.message.set_text('Wallpaper saved')))

    def build_system(self):
        body = self.page('about', 'System', 'Hardware and live resource information.')
        group = self.group(body)
        self.system_values = {}
        grid = Gtk.Grid(column_spacing=20, row_spacing=14)
        for index, name in enumerate(('Operating system', 'Processor', 'Memory', 'Swap', 'Storage', 'Kernel', 'Uptime')):
            grid.attach(self.label(name, 'm7-muted'), 0, index, 1, 1)
            value = self.label('—')
            value.set_max_width_chars(49)
            grid.attach(value, 1, index, 1, 1)
            self.system_values[name] = value
        group.pack_start(grid, False, False, 0)
        manager = self.button('Open Task Manager', self.open_taskmanager, True)
        manager.set_halign(Gtk.Align.START)
        body.pack_start(manager, False, False, 0)
        body.reorder_child(manager, 2)
        body.pack_start(self.label('Live CPU and memory graphs, plus usage for each process.', 'm7-muted'), False, False, 0)

    def update_system(self):
        memory = {}
        for line in Path('/proc/meminfo').read_text().splitlines():
            key, value = line.split(':', 1)
            memory[key] = int(value.strip().split()[0])
        os_release = {}
        for line in Path('/etc/os-release').read_text().splitlines():
            if '=' in line:
                key, value = line.split('=', 1)
                os_release[key] = value.strip('"')
        processor = platform.machine()
        for line in Path('/proc/cpuinfo').read_text().splitlines():
            if line.startswith('model name'):
                processor = line.split(':', 1)[1].strip()
                break
        uptime = int(float(Path('/proc/uptime').read_text().split()[0]))
        hours, minutes = divmod(uptime // 60, 60)
        disk = shutil.disk_usage('/')
        values = {
            'Operating system': os_release.get('PRETTY_NAME', 'Debian'),
            'Processor': f'{processor} · {os.cpu_count()} cores',
            'Memory': f'{memory["MemTotal"] / 1024:.0f} MiB total · {memory.get("MemAvailable", memory["MemFree"]) / 1024:.0f} MiB available',
            'Swap': f'{memory["SwapTotal"] / 1024:.0f} MiB total · {(memory["SwapTotal"] - memory["SwapFree"]) / 1024:.0f} MiB used',
            'Storage': f'{disk.free / 2**30:.1f} GiB free of {disk.total / 2**30:.1f} GiB',
            'Kernel': platform.release(),
            'Uptime': f'{hours} h {minutes} min',
        }
        for name, value in values.items():
            self.system_values[name].set_text(value)

    def open_taskmanager(self, *_):
        try:
            subprocess.Popen(['xfce4-taskmanager'], start_new_session=True)
        except OSError:
            self.message.set_text('Task Manager is not installed yet.')


def run(backend, page):
    window = SettingsWindow(backend, page)
    window.present()
    Gtk.main()
