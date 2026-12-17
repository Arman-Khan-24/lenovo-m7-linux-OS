#!/bin/sh
# Standalone WMT, NVRAM, and Wi-Fi driver initialization.
# Never unload WMT modules or repeat wmt_loader within the same boot.
set -eu
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[ "$(cat /proc/1/comm)" = m7-init ] || { echo 'Requires standalone Linux PID1'; exit 1; }
mkdir /run/m7/wmt-attempt || { echo 'WMT already attempted this boot; refusing'; exit 1; }
mkdir -p /var/log/m7-standalone /var/lib/m7 /mnt/vendor/nvdata
exec >>/var/log/m7-standalone/wmt-init.log 2>&1
date
if grep -q '^wmt_drv ' /proc/modules; then
 echo 'WMT module already present; refusing to initialize unknown state'; exit 1
fi

find_part() {
 device=
 for entry in /sys/class/block/mmcblk0p*; do
  grep -qx "PARTNAME=$1" "$entry/uevent" || continue
  [ -z "$device" ] || { echo "Ambiguous partition name $1"; exit 1; }
  device=/dev/${entry##*/}
 done
 [ -b "$device" ] || { echo "Missing $1 device"; exit 1; }
 printf '%s\n' "$device"
}

mountpoint -q /vendor || { mkdir -p /vendor; mount -t ext4 -o ro,noload "$(find_part vendor)" /vendor; }
mountpoint -q /mnt/stock-system || { mkdir -p /mnt/stock-system /system; mount -t ext4 -o ro,noload "$(find_part system)" /mnt/stock-system; mount --bind /mnt/stock-system/system /system; }

# Keep raw nvdata read-only and copy once into /var/lib/m7/vendor-nvdata for isolated writable state.
if [ ! -f /var/lib/m7/vendor-nvdata/APCFG/APRDEB/WIFI ]; then
 mkdir -p /mnt/nvdata-ro /var/lib/m7/vendor-nvdata
 mountpoint -q /mnt/nvdata-ro || mount -t ext4 -o ro,noload "$(find_part nvdata)" /mnt/nvdata-ro
 cp -a /mnt/nvdata-ro/. /var/lib/m7/vendor-nvdata/
 umount /mnt/nvdata-ro
 rmdir /mnt/nvdata-ro 2>/dev/null || :
fi
mountpoint -q /mnt/vendor/nvdata || mount --bind /var/lib/m7/vendor-nvdata /mnt/vendor/nvdata

/bin/busybox insmod /vendor/lib/modules/wmt_drv.ko
/bin/busybox mdev -s
set +e
/vendor/bin/wmt_loader
result=$?
set -e
printf 'loader_exit=%s\n' "$result"
/bin/busybox mdev -s
dmesg > /var/log/m7-standalone/wmt-kernel.log
[ -c /dev/stpwmt ] || { echo 'WMT transport absent'; exit 1; }
printf '%s\n' "$result" > /run/m7/wmt-loader-exit

mkdir -p /dev/__properties__ /dev/socket
cp /etc/m7/property-info /dev/__properties__/property_info
bdaddr=94:be:46:d2:7a:aa
[ ! -f /etc/m7/bdaddr ] || bdaddr=$(cat /etc/m7/bdaddr)
/sbin/m7-vendor-properties \
 persist.vendor.connsys.chipid 6580 \
 vendor.connsys.driver.ready yes \
 hwservicemanager.ready true \
 vendor.service.nvram_init Ready \
 persist.service.bdroid.bdaddr "$bdaddr" \
 ro.bt.bdaddr_path /etc/m7/bdaddr

/vendor/bin/wmt_launcher -p /vendor/firmware/ >>/var/log/m7-standalone/wmt-launcher.log 2>&1 &
echo $! > /run/m7/wmt-launcher.pid
if [ -f /vendor/lib/modules/bt_drv.ko ]; then
 /bin/busybox insmod /vendor/lib/modules/bt_drv.ko || :
fi
for i in $(seq 1 30); do
 /bin/busybox mdev -s
 [ -c /dev/stpbt ] && break
 sleep 0.3
done

/bin/busybox insmod /vendor/lib/modules/wmt_chrdev_wifi.ko
/bin/busybox insmod /vendor/lib/modules/wlan_drv_gen2.ko
/bin/busybox mdev -s
[ -c /dev/wmtWifi ] || { echo 'Wi-Fi control node absent'; exit 1; }

# Push 1024-byte Wi-Fi calibration NVRAM before powering on wlan0.
python3 - << 'PY'
import os
from pathlib import Path
nv = Path('/mnt/vendor/nvdata/APCFG/APRDEB/WIFI').read_bytes()[:1024]
if len(nv) != 1024:
    raise SystemExit('Unexpected WIFI NVRAM length')
fd = os.open('/dev/wmtWifi', os.O_WRONLY)
os.write(fd, b'WR-BUF:NVRAM' + nv)
os.close(fd)
PY

echo 1 > /dev/wmtWifi
sleep 1
echo STA > /dev/wmtWifi
for i in 1 2 3 4 5 6 7 8 9 10; do
 [ -d /sys/class/net/wlan0 ] && break
 sleep 0.3
done
echo ',CAM 1' > /proc/net/wlan/setCAM 2>/dev/null || :
echo 'WMT, Wi-Fi NVRAM, and wlan0 initialized'
