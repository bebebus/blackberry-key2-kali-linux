#!/usr/bin/env bash
# BlackBerry KEY2 (Athena) Kali Linux / Debian arm64 Installer
# Installs modular components: touchpad, keyboard, desktop, ime, system, initrd
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_USER="${SUDO_USER:-$(logname 2>/dev/null || echo "")}"

DO_TOUCHPAD=0
DO_KEYBOARD=0
DO_DESKTOP=0
DO_IME=0
DO_SYSTEM=0
DO_INITRD=0

usage() {
  cat <<'EOF'
Usage: sudo ./install.sh [OPTIONS]

Components (pick one or more, or --all):
  --touchpad          Install Synaptics Athena_01 capacitive keyboard touchpad driver
  --keyboard          Install native BlackBerry KEY2 physical keyboard remapper, XKB, StickyKeys
  --desktop           Install Xorg anti-GPU-crash/SWcursor, LightDM & 2x HiDPI XFCE4 configs
  --ime               Install fcitx5 + Rime (rime-ice / 雾凇拼音) configs & env tuned for KEY2
  --system            Install USB NCM gadget (172.16.42.1) and console font/keymap services
  --initrd            Install custom Kali initrd builder (/usr/local/sbin/build-key2-initrd.sh)
  --all               Install all offline core components (touchpad, keyboard, desktop, system, initrd)
  --user <username>   Target desktop user for XFCE4/IME configs & key2-tp sudoers (default: $SUDO_USER)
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
    --ime)      DO_IME=1 ;;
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

install_ime() {
  echo "=== Installing BlackBerry KEY2 Chinese IME (fcitx5 + fcitx5-rime + rime-ice) ==="
  install -d /etc/X11/Xsession.d /etc/profile.d /etc/xdg/autostart
  install -m 644 "$SCRIPT_DIR/ime/env/91fcitx5" /etc/X11/Xsession.d/91fcitx5
  install -m 644 "$SCRIPT_DIR/ime/env/91fcitx5" /etc/profile.d/fcitx5.sh

  for kv in \
    "GTK_IM_MODULE=fcitx" \
    "QT_IM_MODULE=fcitx" \
    "XMODIFIERS=@im=fcitx" \
    "SDL_IM_MODULE=fcitx" \
    "GLFW_IM_MODULE=ibus"; do
    key="${kv%%=*}"
    if grep -q "^${key}=" /etc/environment 2>/dev/null; then
      sed -i "s|^${key}=.*|${kv}|" /etc/environment
    else
      echo "$kv" >> /etc/environment
    fi
  done

  if [ -f /usr/share/applications/org.fcitx.Fcitx5.desktop ]; then
    install -m 644 /usr/share/applications/org.fcitx.Fcitx5.desktop /etc/xdg/autostart/org.fcitx.Fcitx5.desktop
  fi

  if [ -n "$TARGET_USER" ] && id "$TARGET_USER" >/dev/null 2>&1; then
    USER_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
    mkdir -p "$USER_HOME/.config/fcitx5/conf" "$USER_HOME/.local/share/fcitx5/rime"
    install -m 644 "$SCRIPT_DIR/ime/fcitx5/config" "$USER_HOME/.config/fcitx5/config"
    install -m 644 "$SCRIPT_DIR/ime/fcitx5/profile" "$USER_HOME/.config/fcitx5/profile"
    for f in xcb.conf classicui.conf rime.conf; do
      install -m 644 "$SCRIPT_DIR/ime/fcitx5/conf/$f" "$USER_HOME/.config/fcitx5/conf/$f"
    done

    if [ ! -f "$USER_HOME/.local/share/fcitx5/rime/rime_ice.schema.yaml" ]; then
      if command -v git >/dev/null 2>&1; then
        echo "Cloning iDvel/rime-ice (雾凇拼音)..."
        TMP_RIME="$(mktemp -d)"
        if git clone --depth 1 https://github.com/iDvel/rime-ice.git "$TMP_RIME"; then
          rm -rf "$TMP_RIME/.git" "$TMP_RIME/others"
          cp -a "$TMP_RIME/." "$USER_HOME/.local/share/fcitx5/rime/"
        else
          echo "[WARN] Failed to clone iDvel/rime-ice; install it manually into $USER_HOME/.local/share/fcitx5/rime" >&2
        fi
        rm -rf "$TMP_RIME"
      else
        echo "[WARN] git not found; install iDvel/rime-ice manually into $USER_HOME/.local/share/fcitx5/rime" >&2
      fi
    fi

    install -m 644 "$SCRIPT_DIR/ime/rime/default.custom.yaml" "$USER_HOME/.local/share/fcitx5/rime/default.custom.yaml"
    chown -R "$TARGET_USER:$TARGET_USER" "$USER_HOME/.config/fcitx5" "$USER_HOME/.local/share/fcitx5"

    if command -v rime_deployer >/dev/null 2>&1 && [ -f "$USER_HOME/.local/share/fcitx5/rime/rime_ice.schema.yaml" ]; then
      echo "Pre-compiling rime-ice dictionary as $TARGET_USER (takes ~1-2 min on SDM660)..."
      su - "$TARGET_USER" -c "rime_deployer --build '$USER_HOME/.local/share/fcitx5/rime' /usr/share/rime-data '$USER_HOME/.local/share/fcitx5/rime/build'"
    fi
    echo "[OK] Installed fcitx5 + rime-ice configs for '$TARGET_USER' (toggle EN/ZH with Ctrl+Space; re-login to activate in all apps)"
  else
    echo "[WARN] No valid --user specified; skipped per-user fcitx5/rime configs"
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
[ "$DO_IME"      -eq 1 ] && install_ime
[ "$DO_SYSTEM"   -eq 1 ] && install_system
[ "$DO_INITRD"   -eq 1 ] && install_initrd

echo "=== Done! ==="
