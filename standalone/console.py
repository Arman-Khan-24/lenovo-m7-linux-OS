#!/usr/bin/env python3
"""Bounded serial command/file transfer for the physical diagnostic console."""
import base64
import gzip
import os
import select
import secrets
import re
import sys
import termios
import time
from pathlib import Path

node = Path('/sys/class/tty/ttyACM0/device').resolve()
for parent in node.parents:
    if (parent/'idVendor').exists():
        if ((parent/'idVendor').read_text().strip(), (parent/'idProduct').read_text().strip()) != ('1d6b', '0104'):
            raise RuntimeError('Refusing a USB device other than the Linux diagnostic gadget')
        break
else:
    raise RuntimeError('Linux USB console identity unavailable')
fd = os.open('/dev/ttyACM0' , os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
t = termios.tcgetattr(fd)
t[0] = t[1] = t[3] = 0
t[2] = termios.CS8 | termios.CLOCAL | termios.CREAD
t[4] = t[5] = termios.B115200
termios.tcsetattr(fd, termios.TCSANOW, t)
def send(data):
    deadline = time.monotonic() + 60
    while data:
        if time.monotonic() > deadline:
            raise TimeoutError('serial write timeout')
        readable, writable, _ = select.select([fd], [fd], [], .1)
        if readable:
            os.read(fd, 65536)
        if writable:
            try:
                n = os.write(fd, data[:1024])
                data = data[n:]
            except BlockingIOError:
                pass
def read(seconds):
    result = bytearray()
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        if select.select([fd], [], [], .1)[0]:
            try:
                result.extend(os.read(fd, 65536))
            except BlockingIOError:
                pass
    return result
read(.2)
if sys.argv[1] == 'put':
    source, target = Path(sys.argv[2]), sys.argv[3]
    if not target.startswith(('/sbin/', '/etc/m7/', '/opt/hybris/android/lib/', '/opt/m35/desktop-shell/')) or any(c not in '/+-._abcdefghijklmnopqrstuvwxyz0123456789' for c in target):
        raise ValueError('unsupported destination')
    data = base64.b64encode(gzip.compress(source.read_bytes(), mtime=0))
    send(b'\x03\n')
    read(.3)
    send(("\n/bin/busybox base64 -d <<'M7_UPLOAD_END' | /bin/busybox gzip -d > " + target + ".new\n").encode())
    for start in range(0, len(data), 768):
        send(data[start:start+768] + b'\n')
    send(('M7_UPLOAD_END\nchmod 755 ' + target + '.new && mv ' + target + '.new ' + target + '; /bin/busybox sha256sum ' + target + '\n').encode())
else:
    marker = 'M7_DONE_' + secrets.token_hex(8)
    payload = base64.b64encode(sys.argv[2].encode()).decode()
    command = "\n/bin/bash -c \"$(printf '%s' " + payload + " | /bin/busybox base64 -d)\"; m7_status=$?; printf '\\n" + marker + ":%s\\n' \"$m7_status\"\n"
    send(command.encode())
    result = bytearray()
    deadline = time.monotonic() + 30
    match = None
    while time.monotonic() < deadline:
        result.extend(read(.15))
        match = re.search((marker + r':([0-9]+)\r?\n').encode(), result)
        if match:
            break
    output = result[:match.start()] if match else result
    print(re.sub(r'\x1b\[[0-?]*[ -/]*[@-~]', '', output.decode(errors='replace')).replace('\r', ''))
    if not match:
        termios.tcflush(fd, termios.TCIOFLUSH)
    os.close(fd)
    if not match:
        raise TimeoutError('Remote command still running after 30 seconds; it was not killed')
    raise SystemExit(int(match[1]))
print(read(3).decode(errors='replace'))
os.close(fd)
