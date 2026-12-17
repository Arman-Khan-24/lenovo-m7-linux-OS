#!/usr/bin/python3
"""Apply BusyBox udhcpc leases to the independently owned WLAN interface."""
import ipaddress
import os
from pathlib import Path
import subprocess
import sys

if os.environ.get('interface') != 'wlan0' or len(sys.argv) != 2:
    raise SystemExit(64)
action = sys.argv[1]
def run(*args, check=True):
    subprocess.run(args, check=check)
if action == 'deconfig':
    run('ip', '-4', 'addr', 'flush', 'dev', 'wlan0', 'scope', 'global')
    raise SystemExit(0)
if action not in ('bound', 'renew'):
    raise SystemExit(0)
address = str(ipaddress.IPv4Address(os.environ['ip']))
prefix = ipaddress.IPv4Network('0.0.0.0/' + os.environ['subnet']).prefixlen
routers = [str(ipaddress.IPv4Address(value)) for value in os.environ.get('router', '').split()]
dns = [str(ipaddress.IPv4Address(value)) for value in os.environ.get('dns', '').split()]
if not routers or not dns:
    raise SystemExit('DHCP lease lacks a router or DNS server')
run('ip', '-4', 'addr', 'flush', 'dev', 'wlan0', 'scope', 'global')
run('ip', '-4', 'addr', 'add', f'{address}/{prefix}', 'dev', 'wlan0')
run('ip', '-4', 'route', 'replace', 'default', 'via', routers[0], 'dev', 'wlan0')
Path('/etc/resolv.conf').write_text(''.join('nameserver ' + value + '\n' for value in dns))
Path('/run/m7/wifi-lease').write_text(f'{address}/{prefix}\n')
print('WLAN DHCP address, default route and DNS configured', flush=True)
