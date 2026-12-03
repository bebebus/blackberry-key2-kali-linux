#!/bin/sh
set -e
pkill -f udhcpd-usb0.conf 2>/dev/null || true
G=/sys/kernel/config/usb_gadget/g1
mountpoint -q /sys/kernel/config || mount -t configfs none /sys/kernel/config

UDC_DEV=""
for i in $(seq 1 15); do
  UDC_DEV=$(ls /sys/class/udc 2>/dev/null | head -n1)
  [ -n "$UDC_DEV" ] && break
  sleep 1
done
[ -n "$UDC_DEV" ] || { echo "No UDC found"; exit 1; }

if [ ! -d "$G" ]; then
  mkdir -p "$G"
  echo 0x18d1 > "$G/idVendor"
  echo 0xd001 > "$G/idProduct"
  echo 0x0702 > "$G/bcdDevice"
  echo 0x0201 > "$G/bcdUSB"
  mkdir -p "$G/strings/0x409"
  echo "BlackBerry" > "$G/strings/0x409/manufacturer"
  echo "BlackBerry KEY2 (Kali)" > "$G/strings/0x409/product"
  echo "key2-kali" > "$G/strings/0x409/serialnumber"
  mkdir -p "$G/configs/c.1/strings/0x409"
  echo "NCM Network" > "$G/configs/c.1/strings/0x409/configuration"
  mkdir -p "$G/functions/ncm.usb0"
  ln -sf "$G/functions/ncm.usb0" "$G/configs/c.1/ncm.usb0"
fi
if [ -z "$(cat "$G/UDC" 2>/dev/null)" ]; then
  echo "$UDC_DEV" > "$G/UDC"
fi
for i in $(seq 1 10); do
  ip link show usb0 >/dev/null 2>&1 && break
  sleep 1
done
ip link set usb0 up
ip addr replace 172.16.42.1/24 dev usb0
mkdir -p /run
touch /run/udhcpd-usb0.leases
