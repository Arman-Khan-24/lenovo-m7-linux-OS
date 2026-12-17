#!/usr/bin/python3
"""Import one saved Android hotspot into a private Linux WPA-PSK profile."""
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import xml.etree.ElementTree as ET

if len(sys.argv) != 2:
    raise SystemExit('Usage: import-hotspot.py SSID')
ssid = sys.argv[1]
root = ET.parse('/.m7-storage/misc/wifi/WifiConfigStore.xml')
profiles = []
for network in root.findall('.//Network'):
    config = network.find('WifiConfiguration')
    if config is None:
        continue
    strings = {item.get('name'): item.text for item in config.findall('string')}
    saved = strings.get('SSID', '')
    if not saved.startswith('"') or json.loads(saved) != ssid:
        continue
    key = strings.get('PreSharedKey', '')
    if key.startswith('"'):
        password = json.loads(key).encode()
        if not 8 <= len(password) <= 63:
            raise SystemExit('Saved passphrase length is invalid')
        psk = hashlib.pbkdf2_hmac('sha1', password, ssid.encode(), 4096, 32).hex()
    elif re.fullmatch('[0-9a-fA-F]{64}', key):
        psk = key.lower()
    else:
        raise SystemExit('Saved network is not a usable WPA-PSK profile')
    profiles.append(psk)
if len(profiles) != 1:
    raise SystemExit('Expected exactly one matching saved hotspot')
os.umask(0o077)
path = Path('/etc/m7/wpa-standalone.conf')
with path.open('w') as output:
    output.write('ctrl_interface=/run/wpa_supplicant\nupdate_config=0\nnetwork={\n')
    output.write('    ssid=' + ssid.encode().hex() + '\n')
    output.write('    psk=' + profiles[0] + '\n    key_mgmt=WPA-PSK\n}\n')
path.chmod(0o600)
print('Private Linux hotspot profile prepared; credentials not displayed')
