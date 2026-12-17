#!/usr/bin/env python3
"""Local PC controls, forwarded to the paired tablet over SSH."""
import configparser
import hmac
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import shutil
import subprocess
import time
import threading

BASE = Path.home() / '.local/share/m7-control'
TOKEN = (BASE / 'token').read_text().strip()
last_cpu = None
last_net = None
stats_lock = threading.Lock()


def applications():
    found = {}
    for directory in (Path.home() / '.local/share/applications', Path('/usr/share/applications')):
        for path in directory.glob('*.desktop'):
            if path.name in found:
                continue
            parser = configparser.ConfigParser(interpolation=None, strict=False)
            try:
                parser.read(path)
                entry = parser['Desktop Entry']
                if entry.get('Type') != 'Application' or entry.get('Hidden') == 'true' or entry.get('NoDisplay') == 'true':
                    continue
                found[path.name] = {'name': entry.get('Name', path.stem), 'icon': entry.get('Icon', '')}
            except (configparser.Error, KeyError):
                continue
    return found


def stats(include_processes=False):
    global last_cpu, last_net
    values = list(map(int, Path('/proc/stat').read_text().splitlines()[0].split()[1:9]))
    total, idle = sum(values), values[3] + values[4]
    cpu = 0.0
    if last_cpu and total > last_cpu[0]:
        cpu = 100 * (1 - (idle - last_cpu[1]) / (total - last_cpu[0]))
    last_cpu = total, idle
    mem = {line.split(':')[0]: int(line.split()[1]) * 1024 for line in Path('/proc/meminfo').read_text().splitlines()}
    disk = shutil.disk_usage(Path.home())
    # PSS avoids counting shared memory in every process. Report only readable apps.
    groups = {}
    for process in (Path('/proc').glob('[0-9]*') if include_processes else ()):
        try:
            if process.stat().st_uid != os.getuid():
                continue
            name = (process / 'comm').read_text().strip()
            if name in ('Isolated Web Co', 'Web Content', 'Socket Process', 'RDD Process', 'Utility Process', 'Privileged Cont', 'forkserver'):
                name = 'Firefox'
            elif name.startswith('firefox'):
                name = 'Firefox'
            size = next(int(line.split()[1]) * 1024 for line in (process / 'smaps_rollup').read_text().splitlines() if line.startswith('Pss:'))
            groups[name] = groups.get(name, 0) + size
        except (OSError, ValueError, StopIteration):
            continue
    received = sent = 0
    for line in Path('/proc/net/dev').read_text().splitlines()[2:]:
        name, fields = line.split(':')
        if name.strip() != 'lo':
            parts = fields.split()
            received += int(parts[0]); sent += int(parts[8])
    now = time.monotonic()
    rx = tx = 0
    if last_net:
        elapsed = max(.1, now - last_net[0])
        rx = max(0, received - last_net[1]) / elapsed
        tx = max(0, sent - last_net[2]) / elapsed
    last_net = now, received, sent
    return dict(cpu=max(0, min(100, cpu)), memory_used=mem['MemTotal'] - mem['MemAvailable'],
                memory_total=mem['MemTotal'], disk_used=disk.used, disk_total=disk.total, disk_free=disk.free,
                rx=rx, tx=tx, processes=sorted(groups.items(), key=lambda pair: pair[1], reverse=True)[:8])


ACTIONS = {
    'terminal': ['xfce4-terminal'], 'files': ['thunar'], 'browser': ['exo-open', '--launch', 'WebBrowser'],
    'taskmanager': [str(Path.home() / '.local/bin/xfce4-taskmanager')],
    'settings': ['xfce4-settings-manager'], 'volume-up': ['pactl', 'set-sink-volume', '@DEFAULT_SINK@', '+5%'],
    'volume-down': ['pactl', 'set-sink-volume', '@DEFAULT_SINK@', '-5%'],
    'mute': ['pactl', 'set-sink-mute', '@DEFAULT_SINK@', 'toggle'],
    'play-pause': ['playerctl', 'play-pause'], 'next': ['playerctl', 'next'],
    'previous': ['playerctl', 'previous'], 'lock': ['xflock4'],
}


def display_identity(enabled):
    """Keep original diagnostic identity except while the display watchdog needs the physical serial."""
    target = 'HA1D2YN8' if enabled else 'M7LINUXDIAG'
    script = ('g=/run/config/usb_gadget/m7linux; '
              'test -d "$g" || exit 1; '
              'test "$(cat "$g/strings/0x409/serialnumber")" = ' + target + ' && exit 0; '
              'echo "" > "$g/UDC"; echo ' + target + ' > "$g/strings/0x409/serialnumber"; '
              'echo musb-hdrc > "$g/UDC"')
    pair = BASE
    subprocess.run(['ssh', '-i', str(pair / 'tablet_key'), '-o', 'BatchMode=yes',
                    '-o', 'StrictHostKeyChecking=yes', '-o', 'UserKnownHostsFile=' + str(pair / 'known_hosts'),
                    '-o', 'ConnectTimeout=5', 'root@10.168.148.145', script],
                   check=True, timeout=12, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def reply(self, status, value):
        data = json.dumps(value).encode()
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(data)))
        self.send_header('Cache-Control', 'no-store')
        self.end_headers()
        self.wfile.write(data)

    def authorized(self):
        return not self.headers.get('Origin') and hmac.compare_digest(self.headers.get('Authorization', ''), 'Bearer ' + TOKEN)

    def do_GET(self):
        if not self.authorized():
            return self.reply(403, {'error': 'Pairing required'})
        if self.path in ('/stats', '/stats?memory=1'):
            with stats_lock:
                value = stats(self.path.endswith('memory=1'))
            return self.reply(200, value)
        if self.path == '/apps':
            return self.reply(200, applications())
        self.reply(404, {'error': 'Unknown request'})

    def do_POST(self):
        if not self.authorized():
            return self.reply(403, {'error': 'Pairing required'})
        try:
            length = int(self.headers.get('Content-Length', '0'))
            if not 0 < length <= 2048 or self.path != '/action':
                return self.reply(400, {'error': 'Invalid request'})
            request = json.loads(self.rfile.read(length))
            action = request.get('action')
            if action in ('display-start', 'display-stop'):
                marker = Path(os.environ.get('XDG_RUNTIME_DIR', '/run/user/1000')) / 'tablet-display/linux-request'
                if action == 'display-start':
                    display_identity(True)
                    marker.touch(mode=0o600)
                else:
                    marker.unlink(missing_ok=True)
                    display_identity(False)
                return self.reply(200, {'ok': True})
            if action == 'launch' and request.get('app') in applications():
                command = ['gtk-launch', request['app']]
            elif action in ACTIONS:
                command = ACTIONS[action]
            else:
                return self.reply(400, {'error': 'Unknown control'})
            if action in ('volume-up', 'volume-down', 'mute', 'play-pause', 'next', 'previous', 'lock'):
                result = subprocess.run(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                        stderr=subprocess.PIPE, text=True, timeout=5)
                if result.returncode:
                    error = 'Open a media player on the PC first.' if action in ('play-pause', 'next', 'previous') else (result.stderr.strip()[:180] or 'PC control failed.')
                    return self.reply(400, {'error': error})
            else:
                process = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                           stderr=subprocess.DEVNULL, start_new_session=True)
                try:
                    code = process.wait(timeout=.2)
                    if code:
                        return self.reply(400, {'error': 'Application could not be opened.'})
                except subprocess.TimeoutExpired:
                    pass
            self.reply(200, {'ok': True, 'message': 'PC control completed'})
        except (OSError, ValueError, TypeError, subprocess.SubprocessError) as error:
            self.reply(400, {'error': str(error)})


if __name__ == '__main__':
    ThreadingHTTPServer(('127.0.0.1', 8768), Handler).serve_forever()
