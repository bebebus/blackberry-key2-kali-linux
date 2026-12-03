#!/bin/sh
set -e

KVER="${1:-7.2.15-sdm660}"
OUT="${2:-/boot/initrd-kali-key2.img}"
WORK="$(mktemp -d /tmp/key2-initrd.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/usr/bin" "$WORK/usr/sbin" "$WORK/usr/lib/aarch64-linux-gnu" \
         "$WORK/etc" "$WORK/dev" "$WORK/proc" "$WORK/sys" "$WORK/run" "$WORK/root" "$WORK/tmp" \
         "$WORK/usr/local/share/keymaps"
ln -s usr/bin "$WORK/bin"
ln -s usr/sbin "$WORK/sbin"
ln -s usr/lib "$WORK/lib"

copy_lib() {
  lib="$1"
  [ -f "$lib" ] || return 0
  rel="${lib#/}"
  case "$rel" in
    lib/*) rel="usr/$rel" ;;
  esac
  mkdir -p "$WORK/$(dirname "$rel")"
  cp -L "$lib" "$WORK/$rel"
}

copy_bin_with_libs() {
  bin="$1"
  dst="$2"
  cp -L "$bin" "$WORK/$dst"
  chmod 755 "$WORK/$dst"
  for lib in $(ldd "$bin" | awk '/=> \//{print $3} /^[ \t]*\//{print $1}' | sort -u); do
    copy_lib "$lib"
  done
}

copy_lib /lib/ld-linux-aarch64.so.1
copy_bin_with_libs /usr/bin/busybox usr/bin/busybox
ln -s busybox "$WORK/usr/bin/sh"
copy_bin_with_libs /usr/bin/kmod usr/bin/kmod
ln -s ../bin/kmod "$WORK/usr/sbin/modprobe"

MODROOT="/lib/modules/$KVER"
mkdir -p "$WORK/usr/lib/modules/$KVER"
for meta in modules.dep modules.dep.bin modules.alias modules.alias.bin modules.symbols modules.symbols.bin modules.builtin modules.builtin.bin modules.builtin.modinfo modules.order; do
  [ -f "$MODROOT/$meta" ] && cp -a "$MODROOT/$meta" "$WORK/usr/lib/modules/$KVER/"
done

EARLY_MODS="msm panel_boe_bv045fhm_l00 matrix_keymap stmpe_keypad edt_ft5x06 pmi8998_fg qcom_smbx qcom_spmi_rradc"
for m in $EARLY_MODS; do
  modprobe -S "$KVER" --show-depends "$m" 2>/dev/null | awk '$1=="insmod"{print $2}' | while read -r ko; do
    [ -f "$ko" ] || continue
    rel="${ko#/}"
    case "$rel" in
      lib/*) rel="usr/$rel" ;;
    esac
    mkdir -p "$WORK/$(dirname "$rel")"
    cp -a "$ko" "$WORK/$rel"
  done
done

cp -a /usr/local/share/keymaps/us-key2.bmap.gz "$WORK/usr/local/share/keymaps/"
cp -a /etc/udhcpd-usb0.conf "$WORK/etc/"

cat > "$WORK/init" <<'INITSH'
#!/bin/sh
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
BB=/bin/busybox

$BB mkdir -p /proc /sys /dev /run /root /tmp
[ -e /proc/cmdline ] || $BB mount -t proc proc /proc
[ -d /sys/class ]    || $BB mount -t sysfs sysfs /sys
[ -c /dev/null ]     || $BB mount -t devtmpfs devtmpfs /dev
$BB mount -t tmpfs -o mode=0755 tmpfs /run 2>/dev/null || true
$BB mkdir -p /dev/pts
$BB mount -t devpts devpts /dev/pts 2>/dev/null || true

log() {
  echo "[kali-initrd] $*" > /dev/kmsg 2>/dev/null || true
  echo "[kali-initrd] $*" > /dev/tty0 2>/dev/null || true
}

log "Starting Kali KEY2 initrd (cmdline: $($BB cat /proc/cmdline))"

# 1. Load BlackBerry KEY2 display, physical keyboard, and battery drivers
for m in msm panel_boe_bv045fhm_l00 matrix_keymap stmpe_keypad edt_ft5x06 pmi8998_fg qcom_smbx qcom_spmi_rradc; do
  /sbin/modprobe -q "$m" 2>/dev/null || true
done
if [ -f /usr/local/share/keymaps/us-key2.bmap.gz ]; then
  $BB gunzip -c /usr/local/share/keymaps/us-key2.bmap.gz | $BB loadkmap 2>/dev/null || true
fi

# 2. Bring up USB NCM gadget (172.16.42.1/24) + udhcpd IMMEDIATELY
$BB mkdir -p /sys/kernel/config
[ -d /sys/kernel/config/usb_gadget ] || $BB mount -t configfs none /sys/kernel/config 2>/dev/null || true
G=/sys/kernel/config/usb_gadget/g1
UDC_DEV=""
for i in 1 2 3 4 5; do
  UDC_DEV=$($BB ls /sys/class/udc 2>/dev/null | $BB head -n1)
  [ -n "$UDC_DEV" ] && break
  $BB sleep 1
done
if [ -n "$UDC_DEV" ] && [ ! -d "$G" ]; then
  $BB mkdir -p "$G"
  echo 0x18d1 > "$G/idVendor"
  echo 0xd001 > "$G/idProduct"
  echo 0x0702 > "$G/bcdDevice"
  echo 0x0201 > "$G/bcdUSB"
  $BB mkdir -p "$G/strings/0x409"
  echo "BlackBerry" > "$G/strings/0x409/manufacturer"
  echo "BlackBerry KEY2 (Kali)" > "$G/strings/0x409/product"
  echo "key2-kali" > "$G/strings/0x409/serialnumber"
  $BB mkdir -p "$G/configs/c.1/strings/0x409"
  echo "NCM Network" > "$G/configs/c.1/strings/0x409/configuration"
  $BB mkdir -p "$G/functions/ncm.usb0"
  $BB ln -sf "$G/functions/ncm.usb0" "$G/configs/c.1/ncm.usb0"
  echo "$UDC_DEV" > "$G/UDC" 2>/dev/null || true
fi
for i in 1 2 3 4 5; do
  [ -d /sys/class/net/usb0 ] && break
  $BB sleep 1
done
if [ -d /sys/class/net/usb0 ]; then
  $BB ifconfig usb0 172.16.42.1 netmask 255.255.255.0 up 2>/dev/null || true
  $BB touch /run/udhcpd-usb0.leases
  $BB udhcpd /etc/udhcpd-usb0.conf 2>/dev/null || true
  log "USB NCM ready on 172.16.42.1"
fi

rescue_shell() {
  log "RESCUE MODE: $*"
  $BB nc -ll -p 2323 -e /bin/sh </dev/null >/dev/null 2>&1 &
  log "Rescue shell on 172.16.42.1:2323 and tty1"
  exec $BB setsid /bin/sh -c 'exec /bin/sh -i <>/dev/tty1 1>&0 2>&1'
}

# 3. Locate Kali root partition (/dev/mmcblk1p77 or PARTNAME=userdata fallback)
ROOTDEV="/dev/mmcblk1p77"
for x in $($BB cat /proc/cmdline); do
  case "$x" in
    root=/dev/*) ROOTDEV="${x#root=}" ;;
  esac
done

log "Waiting for root device $ROOTDEV ..."
i=0
while [ ! -b "$ROOTDEV" ] && [ "$i" -lt 15 ]; do
  for uev in /sys/block/mmcblk*/mmcblk*p*/uevent; do
    [ -f "$uev" ] || continue
    if $BB grep -q '^PARTNAME=userdata$' "$uev" 2>/dev/null; then
      dn=$($BB sed -n 's/^DEVNAME=//p' "$uev")
      if [ -b "/dev/$dn" ]; then
        ROOTDEV="/dev/$dn"
        break 2
      fi
    fi
  done
  $BB sleep 1
  i=$((i + 1))
done
[ -b "$ROOTDEV" ] || rescue_shell "Block device $ROOTDEV not found!"

# 4. Mount Kali rootfs read-write
log "Mounting $ROOTDEV -> /root (ext4, rw)..."
if ! $BB mount -t ext4 -o rw,noatime "$ROOTDEV" /root 2>/run/mount.err; then
  log "Mount error: $($BB cat /run/mount.err)"
  rescue_shell "Failed to mount $ROOTDEV"
fi

# 5. Verify /root/sbin/init & write boot handoff log
if [ ! -e /root/sbin/init ]; then
  rescue_shell "/root/sbin/init missing on $ROOTDEV!"
fi
if [ -d /root/var/log ]; then
  {
    echo "=== KALI CUSTOM INITRD HANDOFF OK ==="
    $BB cat /proc/cmdline
    $BB mount
    $BB ls -la /root/sbin/init /root/etc/hostname /sys/class/net
  } > /root/var/log/initrd-boot.log 2>&1 || true
  $BB sync
fi

# 6. Hand off cleanly to Kali systemd (usb0 stays UP on 172.16.42.1!)
$BB killall udhcpd 2>/dev/null || true
$BB mount --move /dev /root/dev
$BB mount --move /proc /root/proc
$BB mount --move /sys /root/sys
$BB mount --move /run /root/run
log "Switching root to /root /sbin/init..."
exec $BB switch_root -c /dev/console /root /sbin/init
rescue_shell "switch_root failed!"
INITSH
chmod 755 "$WORK/init"

(cd "$WORK" && find . -print0 | cpio --null -ov --format=newc 2>/dev/null | gzip -9) > "$OUT"
ls -lh "$OUT"
