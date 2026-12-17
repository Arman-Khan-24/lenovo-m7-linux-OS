#!/usr/bin/env python3
"""Replace only /init in a preserved Android-v1 RAM boot image; never access devices."""
import argparse
import gzip
import hashlib
import struct
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("baseline", type=Path)
parser.add_argument("output", type=Path)
args = parser.parse_args()
if args.output.exists():
    parser.error("output exists; preserve previous artifacts")
image = args.baseline.read_bytes()
if image[:8] != b"ANDROID!":
    parser.error("baseline is not an Android boot image")
ks, ka, rs, ra, ss, sa, tags, page, version, osversion = struct.unpack_from("<10I", image, 8)
if (page, version, ss) != (2048, 1, 0):
    parser.error("expected the proven stock v1 layout")
roundup = lambda n: (n + page - 1) // page * page
ramoffset = page + roundup(ks)
oldram = image[ramoffset:ramoffset + rs]
archive = gzip.decompress(oldram)
entries = []
offset = 0
while offset < len(archive):
    if archive[offset:offset + 6] != b"070701":
        raise ValueError("invalid newc archive")
    fields = [int(archive[offset + 6 + i * 8:offset + 14 + i * 8], 16) for i in range(13)]
    start = offset + 110
    name = archive[start:start + fields[11] - 1].decode()
    start = (start + fields[11] + 3) & ~3
    data = archive[start:start + fields[6]]
    offset = (start + fields[6] + 3) & ~3
    if name == "TRAILER!!!":
        break
    if name == "init":
        data = (Path(__file__).parent / "early-init").read_bytes()
        fields[6] = len(data)
    entries.append((name, fields, data))
if sum(name == "init" for name, _, _ in entries) != 1:
    raise ValueError("expected exactly one /init")
new = bytearray()
for name, fields, data in entries + [("TRAILER!!!", [0] * 13, b"")]:
    fields[11] = len(name.encode()) + 1
    new.extend(b"070701" + b"".join(f"{n:08x}".encode() for n in fields))
    new.extend(name.encode() + b"\0")
    new.extend(b"\0" * (-len(new) % 4))
    new.extend(data)
    new.extend(b"\0" * (-len(new) % 4))
new.extend(b"\0" * (-len(new) % 512))
ram = gzip.compress(bytes(new), mtime=0)
dtsize, dtoffset, header_size = struct.unpack_from("<IQI", image, 1632)
if header_size != 1648:
    raise ValueError("unexpected v1 header size")
kernel = image[page:page + ks]
if hashlib.sha256(kernel).hexdigest() != "2643d6cdad9ef256ba9af71be478f2b4ac71bb30aea3716cf7398d5140154b8f":
    raise ValueError("kernel differs from exact preserved stock kernel")
dtbo = image[dtoffset:dtoffset + dtsize]
if len(dtbo) != dtsize:
    raise ValueError("truncated DTBO")
header = bytearray(image[:page])
struct.pack_into("<I", header, 16, len(ram))
struct.pack_into("<Q", header, 1636, page + roundup(ks) + roundup(len(ram)))
# Retain the proven RAM placement; update its explicit command-line size.
cmd = f"bootopt=64S3,32S1,32S1 buildvariant=user rdinit=/init root=/dev/ram loglevel=7 initrd=0x{ra:x},0x{len(ram):x}".encode()
if len(cmd) >= 512 or ra != 0x88000000:
    raise ValueError("unexpected RAM placement")
header[64:576] = cmd.ljust(512, b"\0")
h = hashlib.sha1()
for data in (kernel, ram, b"", dtbo):
    h.update(data)
    h.update(struct.pack("<I", len(data)))
header[576:608] = h.digest() + bytes(12)
result = bytes(header) + kernel + bytes(-len(kernel) % page) + ram + bytes(-len(ram) % page) + dtbo + bytes(-len(dtbo) % page)
with args.output.open("xb") as f:
    f.write(result)
print(hashlib.sha256(result).hexdigest(), args.output)
