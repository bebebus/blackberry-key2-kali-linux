#!/usr/bin/env bash
# BlackBerry KEY2 (Athena) Kali Linux / Debian arm64 Installer
# Installs modular components: touchpad, keyboard, desktop, system, initrd
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_USER="${SUDO_USER:-$(logname 2>/dev/null || echo "")}"

DO_TOUCHPAD=0
DO_KEYBOARD=0
DO_DESKTOP=0
DO_SYSTEM=0
DO_INITRD=0

usage() {
  cat <<'EOF'
Usage: sudo ./install.sh [OPTIONS]

Components (pick one or more, or --all):
  --touchpad          Install Synaptics Athena_01 capacitive keyboard touchpad driver
  --keyboard          Install native BlackBerry KEY2 physical keyboard remapper, XKB, StickyKeys
  --desktop           Install Xorg anti-GPU-crash/SWcursor, LightDM & 2x HiDPI XFCE4 configs
  --system            Install USB NCM gadget (172.16.42.1) and console font/keymap services
  --initrd            Install custom Kali initrd builder (/usr/local/sbin/build-key2-initrd.sh)
  --all               Install all components above
  --user <username>   Target desktop user for XFCE4 configs & key2-tp sudoers (default: $SUDO_USER)
  -h, --help          Show this help message
EOF
}

if [ $# -eq 0 ]; then
  usage
  exit 1
fi

while [ $# -gt 0 ]; do
  case "$1" in
    --touchpad) DO_TOUCHPAD=1 ;;
    --keyboard) DO_KEYBOARD=1 ;;
    --desktop)  DO_DESKTOP=1 ;;
    --system)   DO_SYSTEM=1 ;;
    --initrd)   DO_INITRD=1 ;;
    --all)
      DO_TOUCHPAD=1
      DO_KEYBOARD=1
      DO_DESKTOP=1
      DO_SYSTEM=1
      DO_INITRD=1
      ;;
    --user)
      TARGET_USER="${2:-}"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage
      exit 1
      ;;
  esac
  shift
done

if [ "$(id -u)" -ne 0 ]; then
  echo "Please run as root (sudo ./install.sh ...)" >&2
  exit 1
fi

install_touchpad() {
  echo "=== Installing BlackBerry KEY2 Capacitive Touchpad Driver (Synaptics Athena_01) ==="
  install -m 755 "$SCRIPT_DIR/touchpad/key2-touchpad" /usr/local/sbin/key2-touchpad
  install -m 755 "$SCRIPT_DIR/touchpad/key2-tp" /usr/local/bin/key2-tp
  install -m 644 "$SCRIPT_DIR/touchpad/key2-touchpad.service" /etc/systemd/system/key2-touchpad.service

  if [ -n "$TARGET_USER" ] && id "$TARGET_USER" >/dev/null 2>&1; then
    echo "$TARGET_USER ALL=(root) NOPASSWD: /usr/bin/pkill -USR1 -f /usr/local/sbin/key2-touchpad" > /etc/sudoers.d/key2-tp
    chmod 440 /etc/sudoers.d/key2-tp
  fi

  systemctl daemon-reload
  systemctl enable --now key2-touchpad.service
  echo "[OK] key2-touchpad.service active (switch mode via: key2-tp mouse|scroll|cursor|off)"
}

install_keyboard() {
  echo "=== Installing Native BlackBerry KEY2 Keyboard Support ==="
  install -m 755 "$SCRIPT_DIR/keyboard/key2-remap-keys" /usr/local/sbin/key2-remap-keys
  install -m 644 "$SCRIPT_DIR/keyboard/99-key2-keypad.rules" /etc/udev/rules.d/99-key2-keypad.rules
  udevadm control --reload-rules || true
  /usr/local/sbin/key2-remap-keys || true

  install -d /usr/local/share/keymaps
  gzip -c "$SCRIPT_DIR/keyboard/us-key2.map" > /usr/local/share/keymaps/us-key2.map.gz

  if [ -d /usr/share/X11/xkb/symbols ]; then
    install -m 644 "$SCRIPT_DIR/keyboard/xkb/bbkey2" /usr/share/X11/xkb/symbols/bbkey2
  fi
  install -d /etc/X11/xorg.conf.d /etc/X11/Xsession.d /etc/xdg/autostart
  install -m 644 "$SCRIPT_DIR/keyboard/xorg/30-key2-keyboard.conf" /etc/X11/xorg.conf.d/30-key2-keyboard.conf
  install -m 755 "$SCRIPT_DIR/keyboard/key2-stickykeys" /usr/local/bin/key2-stickykeys
  ln -sf /usr/local/bin/key2-stickykeys /usr/local/bin/key2-greeter-setup.sh
  install -m 644 "$SCRIPT_DIR/keyboard/Xsession.d/95key2-keyboard" /etc/X11/Xsession.d/95key2-keyboard
  install -m 644 "$SCRIPT_DIR/keyboard/autostart/key2-stickykeys.desktop" /etc/xdg/autostart/key2-stickykeys.desktop
  echo "[OK] Keyboard remapper, bbkey2 XKB layout, and StickyKeys installed (install 'xkbset' if not already present)"
}

install_desktop() {
  echo "=== Installing KEY2 Xorg Software Rendering, SWcursor, LightDM & 2x HiDPI XFCE4 Configs ==="
  install -d /etc/X11/xorg.conf.d /etc/X11/Xsession.d /etc/profile.d /etc/lightdm/lightdm.conf.d
  install -m 644 "$SCRIPT_DIR/desktop/xorg/20-modesetting.conf" /etc/X11/xorg.conf.d/20-modesetting.conf
  install -m 644 "$SCRIPT_DIR/desktop/env/force-swrast.sh" /etc/profile.d/force-swrast.sh
  install -m 644 "$SCRIPT_DIR/desktop/env/force-swrast.sh" /etc/X11/Xsession.d/90force-swrast

  for kv in \
    "LIBGL_ALWAYS_SOFTWARE=1" \
    "QT_XCB_FORCE_SOFTWARE_OPENGL=1" \
    "MESA_LOADER_DRIVER_OVERRIDE=kms_swrast" \
    "WLR_RENDERER_ALLOW_SOFTWARE=1" \
    "QT_SCALE_FACTOR=2" \
    "XCURSOR_THEME=Adwaita" \
    "XCURSOR_SIZE=48"; do
    grep -qxF "$kv" /etc/environment 2>/dev/null || echo "$kv" >> /etc/environment
  done

  install -m 644 "$SCRIPT_DIR/desktop/lightdm/50-key2.conf" /etc/lightdm/lightdm.conf.d/50-key2.conf
  install -m 644 "$SCRIPT_DIR/desktop/lightdm/lightdm-gtk-greeter.conf" /etc/lightdm/lightdm-gtk-greeter.conf

  if [ -n "$TARGET_USER" ] && id "$TARGET_USER" >/dev/null 2>&1; then
    USER_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
    mkdir -p "$USER_HOME/.config/xfce4/xfconf/xfce-perchannel-xml" \
             "$USER_HOME/.config/xfce4/terminal" \
             "$USER_HOME/.config/xfce4/panel" \
             "$USER_HOME/.config/xfce4/desktop"
    for xml in xsettings.xml xfwm4.xml xfce4-desktop.xml xfce4-panel.xml accessibility.xml keyboard-layout.xml; do
      install -m 644 "$SCRIPT_DIR/desktop/xfce4/$xml" "$USER_HOME/.config/xfce4/xfconf/xfce-perchannel-xml/$xml"
    done
    install -m 644 "$SCRIPT_DIR/desktop/xfce4/terminalrc" "$USER_HOME/.config/xfce4/terminal/terminalrc"
    printf "[Desktop]\nSession=xfce\n" > "$USER_HOME/.dmrc"
    chown -R "$TARGET_USER:$TARGET_USER" "$USER_HOME/.config" "$USER_HOME/.dmrc"
    echo "[OK] Applied 2x HiDPI XFCE4 configs for user '$TARGET_USER'"
  else
    echo "[WARN] No valid --user specified; skipped per-user XFCE4 configs"
  fi
}

install_system() {
  echo "=== Installing USB NCM Gadget (172.16.42.1) and Console Services ==="
  install -m 755 "$SCRIPT_DIR/system/key2-usb-gadget.sh" /usr/local/sbin/key2-usb-gadget.sh
  install -m 644 "$SCRIPT_DIR/system/udhcpd-usb0.conf" /etc/udhcpd-usb0.conf
  install -m 644 "$SCRIPT_DIR/system/key2-usb-gadget.service" /etc/systemd/system/key2-usb-gadget.service
  install -m 644 "$SCRIPT_DIR/system/key2-console.service" /etc/systemd/system/key2-console.service
  systemctl daemon-reload
  systemctl enable key2-usb-gadget.service key2-console.service
  echo "[OK] System services installed and enabled"
}

install_initrd() {
  echo "=== Installing Custom KEY2 Initrd Builder ==="
  install -m 755 "$SCRIPT_DIR/boot/build-key2-initrd.sh" /usr/local/sbin/build-key2-initrd.sh
  echo "[OK] Installed /usr/local/sbin/build-key2-initrd.sh (run manually to rebuild initrd)"
}

[ "$DO_TOUCHPAD" -eq 1 ] && install_touchpad
[ "$DO_KEYBOARD" -eq 1 ] && install_keyboard
[ "$DO_DESKTOP"  -eq 1 ] && install_desktop
[ "$DO_SYSTEM"   -eq 1 ] && install_system
[ "$DO_INITRD"   -eq 1 ] && install_initrd

echo "=== Done! ==="
