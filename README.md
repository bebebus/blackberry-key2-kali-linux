# BlackBerry KEY2 (`athena`) — Untethered Native Kali Linux (`arm64`) Solution

Complete, hardware-verified open-source stack for running **native Kali Linux Rolling (`arm64`)** untethered on the **BlackBerry KEY2 (`bbf100`, `athena`, SDM660)** internal eMMC — including a **from-scratch userspace driver for the capacitive touch-sensitive physical keyboard (Synaptics `Athena_01`)**, native BlackBerry one-shot `StickyKeys` keyboard ergonomics, a custom initrd solving the `_oot=` kernel cmdline quirk, a lightweight 2× HiDPI XFCE4 desktop with Adreno 512 GPU-hang & cursor fixes, and the `kibo` macOS arm64 / null-termination patch for permanent `FACTORY_MODE` bootloader unlock.

> Tested live on **BlackBerry KEY2 CN (`bbf100cnchina`, `PRD-63827-003`, `ACQ160`, BOE/Livata 1080×1620 panel)** running mainline kernel **`7.2.15-sdm660`** on internal 109 GB eMMC (`userdata` `/dev/mmcblk1p77`), keeping microSD `postmarketOS` (`/dev/mmcblk2`) intact as dual-boot rescue.

---

## Highlights / 核心特性

1. **自研键盘表面电容触控驱动（主线 Linux 首发用户态驱动）**
   - 直接驱动 `/dev/i2c-1 @ 0x20` 上的 **Synaptics RMI4 (`Athena_01`)** 电容触控芯片（TLMM GPIO 70 供电、GPIO 45 复位、GPIO 31 下降沿硬件中断），无需重编内核；
   - 实测 **~118 Hz（8.5 ms/帧）** 跟手响应，抬手空闲 **`0% CPU`**，内置 `STMPE keypad` 打字防误触屏蔽；
   - 支持 **鼠标触控板（默认，支持单轻拍左键、连拍双击、双指轻拍右键、双指滚轮）** / **黑莓滚屏** / **方向键** / **关闭** 四种模式一键切换（`key2-tp mouse|scroll|cursor|off`）。
   - 详见 [docs/SYNAPTICS_ATHENA01_PROTOCOL.md](docs/SYNAPTICS_ATHENA01_PROTOCOL.md)。
2. **原生黑莓实体键盘手感（TTY + X11 全适配）**
   - 解决 X11 丢弃 `keycode > 247` 导致物理 **`$` 键（434）** 与 **`0`/麦克风键（586）** 失效的问题（[`keyboard/key2-remap-keys`](keyboard/key2-remap-keys) + udev 规则开机自动重映射）；
   - 自定义 XKB 布局 [`keyboard/xkb/bbkey2`](keyboard/xkb/bbkey2) + `xkbset` / XFCE `StickyKeys + LatchToLock`：**轻按一下 `Alt`/`Shift`/`SYM`/`Ctrl` 松手即粘滞生效，双击锁定、再按解锁**，并在 `SYM` 层补齐 **↑←↓→ 方向键（`E/S/D/F`）**、`Tab`、`Esc`、`Delete`、`Home/End/PgUp/PgDn` 和全部 ASCII 编程符号。
3. **完全脱机冷启动（无需插电脑跑漏洞脚本）**
   - 修复上游 [`BotchedRPR/kibo`](https://github.com/BotchedRPR/kibo) 响应缓冲区未补 `\0` 导致误报 `INVALID` 的 Bug，并适配 macOS arm64 编译（[`bootloader/kibo-macos-nullterm.patch`](bootloader/kibo-macos-nullterm.patch)）；
   - 解锁进入 `FACTORY_MODE` 后将 `uboot2nd.img` 刷入 `boot` 分区，实测 **12 秒**脱机冷启直进 Kali Linux（`ABL FACTORY_MODE` → `uboot2nd` → `systemd-boot` → Kali）。
4. **定制单流 initrd（解决 `_oot=` 内核参数改写）**
   - 主线 `sdm660` 内核启用了 `CONFIG_CMDLINE_DROP_DANGEROUS_ANDROID_OPTIONS=y`，会把 `root=` 改写为 `_oot=` 导致标准 Debian `initramfs-tools` 启动失败；[`boot/build-key2-initrd.sh`](boot/build-key2-initrd.sh) 自动构造 ~5.5 MB 自定义 initrd，默认定位 `/dev/mmcblk1p77`（`PARTNAME=userdata` 兜底），并在早期阶段拉起 `usb0`（`172.16.42.1`）+ 端口 `2323` 紧急救援 Shell。
5. **轻量 2× HiDPI XFCE4 桌面（防 GPU 死机 + 防缺字 + 防光标消失）**
   - 绕过 Adreno 512 主线硬解死机 Bug（`sdm660-mainline/linux#96`）与 X11 缺字 Bug（`pmaports#3495`）：强制 `llvmpipe` 软件渲染 + `AccelMethod "none"` + 关闭 `xfwm4` 合成器；
   - 启用 **`Option "SWcursor" "on"`** 修复高通 MSM DRM 硬件光标消失问题；
   - 适配 4.5 寸 `1080×1620` 竖屏的 2× HiDPI 缩放（`540×810` 逻辑分辨率）与 `Adwaita-dark` 深色主题、`Noto Sans CJK SC` 中文字体、单条全宽顶部栏。
6. **专为 KEY2 实体键盘调优的离线中文输入法（`fcitx5` + `fcitx5-rime` + 雾凇拼音）**
   - 关闭 `Allow Overriding System XKB Settings` 与 `AlwaysSetToGroupLayout`，确保 `fcitx5` 永不破坏 `bbkey2` 的 `Alt` 数字层和 `SYM` 方向键；
   - 清空 `fcitx5` 默认 `AltTriggerKeys (Shift_L)` 并禁用 Rime 单按 `Shift`/`Ctrl` 切英文，与黑莓单按粘滞键（`StickyKeys`）**零冲突**；
   - 竖排 5 词深色候选栏（完美适配竖屏）、`Ctrl+Space` 一键中英切换、内置 `Alt+I` (`-`) / `Alt+O` (`+`) 与 `SYM+N/M` 翻页、完整启用 `librime-plugin-lua`（日期/时间/中英空格等）。

---

## Repository Structure / 目录结构

```text
.
├── install.sh                         # 模块化一键安装脚本（--touchpad / --keyboard / --desktop / --ime / --system / --initrd / --all）
├── touchpad/                          # 自研 Synaptics Athena_01 键盘电容触控驱动
│   ├── key2-touchpad                  # GPIO v2 硬件中断 + I2C_RDWR + uinput 守护进程
│   ├── key2-tp                        # 运行时模式切换 CLI（mouse / scroll / cursor / off / status）
│   └── key2-touchpad.service          # systemd 开机自启服务
├── keyboard/                          # BlackBerry KEY2 实体键盘底层与 X11 适配
│   ├── key2-remap-keys                # EVIOCSKEYCODE_V2 激活 $ (0x3e) 与 0/Mic (0x1d) 实体键
│   ├── 99-key2-keypad.rules           # udev 热插拔/开机自动重映射规则
│   ├── us-key2.map                    # Linux TTY 控制台键位表
│   ├── key2-stickykeys                # 黑莓单击粘滞 + 双击锁定（StickyKeys + LatchToLock）
│   ├── xkb/bbkey2                     # X11 8 层键位布局（Alt 数字/符号 + SYM 方向键/编程符号）
│   ├── xorg/30-key2-keyboard.conf     # 仅匹配 STMPE keypad 的 Xorg InputClass
│   ├── autostart/key2-stickykeys.desktop
│   └── Xsession.d/95key2-keyboard
├── desktop/                           # 轻量 2x HiDPI XFCE4 + Xorg + LightDM 配置
│   ├── xorg/20-modesetting.conf       # AccelMethod "none" + SWcursor "on"
│   ├── env/force-swrast.sh            # 强制 Mesa llvmpipe 软件渲染 + Qt 2x + 48px 光标
│   ├── lightdm/                       # LightDM（密码登录、无自动登录、HiDPI Greeter）
│   └── xfce4/                         # XFCE4 2x HiDPI、关合成器、单顶栏、双击容错、终端配置
├── ime/                               # 中文输入法（fcitx5 + fcitx5-rime + 雾凇拼音 KEY2 专属调优）
│   ├── fcitx5/                        # 禁用 XKB 覆盖与 Shift_L 误切、竖排深色候选栏
│   ├── rime/default.custom.yaml       # 仅启用 rime_ice、5 候选、禁用 Shift 切英文、+ 键翻页
│   └── env/91fcitx5                   # GTK/QT/XMODIFIERS/SDL 全局输入法环境变量
├── boot/                              # Kali 引导与自定义 initrd 构建
│   ├── build-key2-initrd.sh           # 单流自定义 initrd 构造脚本（处理 _oot= 与早启 USB 网络）
│   ├── loader.conf                    # systemd-boot 默认引导配置
│   └── kali.conf                      # systemd-boot Kali 条目模板
├── system/                            # 系统底层服务
│   ├── key2-usb-gadget.sh             # USB NCM 网卡（172.16.42.1/24）
│   ├── key2-usb-gadget.service
│   ├── udhcpd-usb0.conf
│   └── key2-console.service           # TTY 字体与键位自动加载
├── bootloader/
│   └── kibo-macos-nullterm.patch      # 针对 BotchedRPR/kibo 的 macOS arm64 与空终止修复补丁
└── docs/
    └── SYNAPTICS_ATHENA01_PROTOCOL.md # Synaptics Athena_01 硬件引脚与 RMI4 寄存器实测文档
```

---

## Quick Install (On KEY2 Linux) / 快速安装

如果你已经装好 Kali / Debian / postmarketOS 主线系统，可以直接按需安装全部或单个模块（例如**只装键盘电容触控驱动**）：

```bash
git clone https://github.com/bebebus/blackberry-key2-kali-linux.git
cd blackberry-key2-kali-linux

# 仅安装键盘表面电容触控驱动（推荐所有 KEY2 Linux 用户直接用！）
sudo ./install.sh --touchpad --user "$USER"

# 安装触控板 + 实体键盘原生手感 + 2x HiDPI XFCE4 桌面配置
sudo ./install.sh --touchpad --keyboard --desktop --user "$USER"

# 安装全部离线核心模块（含触控、键盘、桌面、USB NCM 网卡、控制台服务、自定义 initrd 生成器）
sudo ./install.sh --all --user "$USER"

# 安装中文输入法（fcitx5 + fcitx5-rime + 雾凇拼音，需先 apt 安装 fcitx5 依赖）
sudo apt-get install -y --no-install-recommends fcitx5 fcitx5-rime fcitx5-frontend-gtk2 fcitx5-frontend-gtk3 librime-bin librime-plugin-lua
sudo ./install.sh --ime --user "$USER"
```

> 若使用桌面模式，建议先安装精简依赖包：
> ```bash
> sudo apt-get install -y --no-install-recommends \
>   xserver-xorg-core xserver-xorg-input-libinput x11-xserver-utils x11-utils \
>   xinit dbus-x11 xkb-data xinput xkbset libgl1-mesa-dri mesa-utils \
>   xfce4-session xfce4-panel xfwm4 xfdesktop4 xfce4-settings xfce4-terminal \
>   xfce4-power-manager xfce4-notifyd thunar mousepad network-manager-applet \
>   lxpolkit lightdm lightdm-gtk-greeter adwaita-icon-theme \
>   fonts-dejavu-core fonts-noto-core fonts-noto-cjk
> ```

---

## Usage Cheat Sheet / 日常操作速查

### 1. 键盘电容触控板 (`key2-touchpad`)
| 命令 | 模式 | 操作说明 |
|---|---|---|
| `key2-tp mouse` | **触控板鼠标（默认）** | 单指滑动移动指针、单指轻拍=左键、连拍两下=双击、双指轻拍=右键、双指上下滑=滚轮 |
| `key2-tp scroll` | **黑莓原生滚屏** | 单指上下/左右滑动滚轮翻页（严格单轴锁定，防斜滑抖动） |
| `key2-tp cursor` | **纯方向键** | 单指上下左右滑动输出 `↑ ↓ ← →`（终端 & TTY 均可用） |
| `key2-tp off` | **临时关闭** | 暂停电容手势输出 |
| `key2-tp status` | **查看状态** | 显示当前模式与 `key2-touchpad.service` 运行状态 |

### 2. 实体键盘原生手感 (`bbkey2` + `StickyKeys`)
- **单击粘滞 / 双击锁定**：轻按一下 `Alt` / `Shift` / `SYM` / 右下 `Speed Key (Ctrl)` 松手后对下一键生效；**连按两下锁定**（例如连按两下 `Alt` 连续输数字，连按两下 `SYM` 把 `ESDF` 当十字方向键），再按一下解锁。
- **数字与常用符号（`Alt` 层）**：完全对应 KEY2 键帽白字印刷（`Alt+W/E/R/S/D/F/Z/X/C` = `1–9`，`Alt+Space` 或 `Alt+0/麦` = `0`，`Alt+G` = `/`，`Alt+I` = `-`，`Alt+N/M` = `,/.` 等）。
- **激活的两个底层实体键**：
  - **`$` 键（M 右边）**：直按 `$`，`Shift` 为 `%`，`Alt` 为 `\`，`SYM` 为 `~`
  - **`0`/麦克风键（空格左边）**：直按 **`Esc`**，`Alt` 为 **`0`**，`Shift`/`SYM` 为 **`Tab`**
- **方向键与编程符号（`SYM` 层）**：
  - `SYM + E / S / D / F` = **↑ / ← / ↓ / →**
  - `SYM + V / B / N / M` = `Home` / `End` / `PageUp` / `PageDown`
  - `SYM + R` = `Esc`｜`SYM + Space` = `Tab`｜`SYM + BackSpace` = `Delete`
  - `SYM + Q(~) W(\`) T([) Y(]) Z({) X(}) U(<) I(>) O(^) P(%) A(=) G(\) H(|) J(&) C($)`

### 3. 中文输入法（`fcitx5` + 雾凇拼音 `rime-ice`）
| 操作 | 按键 / 触控方式 | 说明 |
|---|---|---|
| **切换中 / 英文** | **`Ctrl + Space`**（右下角 9 点 Speed Key + 空格） | 支持粘滞键：轻按一下 `Ctrl` 松手再按 `Space` 即可切换；单按 `Shift` 不会误切 |
| **选第 1 个候选词** | **`Space`** | 绝大多数词直接空格上屏 |
| **选第 1–5 候选词** | **直接触屏点选**，或 `Alt + W/E/R/S/D`（`1–5`） | 竖排 5 词深色候选栏，也可 `SYM + E/D`（↑/↓）上下移动再按 `Space` |
| **候选翻页** | **`Alt + I`（`-`）/ `Alt + O`（`+`）**，或 `SYM + N/M`（PgUp/PgDn） | 双指在键盘触控板上下滑动同样支持翻页；`,` / `.` 保留直接上屏中文标点 `，` / `。` |
| **输入原英文编码** | **`Enter`** | 直接上屏已键入的字母 |
| **快捷日期 / 时间** | 拼音输 **`rq`** / **`sj`** | 由 `librime-plugin-lua` 动态生成当前日期/时间 |

---

## Bootloader Permanent Unlock (`kibo` on macOS / Linux) / 永久解锁与脱机引导流程

> **警告 / Warning**：操作 BlackBerry KEY2 Bootloader 与底层分区具有永久变砖风险。操作前请务必完整备份 `boot`、`recovery`、`devinfo`、`bootsig`、`recoverysig`、`abl_a` 及重要数据。

1. **前置核查（强制）**：
   - 确认双槽 Bootchain（Primary BC & Backup BC）均为 **`ACQ160`**（KEY2 `athena`），且设备未开启 FRP 锁；
   - 建议先将实机 `abl_a` 解压出的 `LinuxLoader` 与 `acq160.exe` 做字节级比对（国行 `bbf100cnchina` `ACQ160` 实测 827,392 字节 0 差异）。
2. **编译打过补丁的 `kibo`**（需要上游 [`BotchedRPR/kibo`](https://github.com/BotchedRPR/kibo) 与 [`agreenbhm/Blackberry_Key2_Unlocker`](https://github.com/agreenbhm/Blackberry_Key2_Unlocker) 里的 `160` 载荷，本仓库不二次分发专有二进制）：
   ```bash
   git clone https://github.com/BotchedRPR/kibo
   cd kibo
   git apply /path/to/blackberry-key2-kali-linux/bootloader/kibo-macos-nullterm.patch
   cmake -B build && cmake --build build
   mkdir -p build/ldr
   cp /path/to/Blackberry_Key2_Unlocker/160 build/ldr/acq160.exe
   ```
3. **只读校验 → 永久解锁**：
   ```bash
   cd build
   ./kibo devinfo   # 必须看到 Primary BC = ACQ160, Backup BC = ACQ160, Your device is vulnerable.
   ./kibo unlock    # 在手机屏幕上用音量键选 Unlock 并按电源键确认
   ```
4. **验证 `FACTORY_MODE` 并刷入 U-Boot 到 `boot` 分区实现脱机启动**：
   ```bash
   fastboot getvar all 2>&1 | grep bootmode   # 必须确认 bootmode:FACTORY_MODE
   fastboot flash boot uboot2nd.img
   fastboot reboot
   ```
   *(若将来需要刷回原厂 Android 8.1，需在 Fastboot 刷回原厂 `stock-boot` 并运行 `./kibo lock` 切回 `PRODUCT_MODE`。)*

---

## Credits & References

- [`sdm660-mainline/linux`](https://github.com/sdm660-mainline/linux) & [`sdm660-mainline/u-boot`](https://github.com/sdm660-mainline/u-boot)
- [Nura / postmarketOS BlackBerry KEY2 Generic Wiki](https://wiki.nura.eco/wiki/BlackBerry_KEY2_Generic_(blackberry-key2-generic))
- [`BotchedRPR/kibo`](https://github.com/BotchedRPR/kibo) & [`Lineage-BBKey2/android_kernel_blackberry_sdm660`](https://github.com/Lineage-BBKey2/android_kernel_blackberry_sdm660)
- [`fcitx/fcitx5`](https://github.com/fcitx/fcitx5) & [`iDvel/rime-ice`](https://github.com/iDvel/rime-ice)（雾凇拼音）

## License

Original scripts, configurations, documentation, and the `key2-touchpad` userspace driver in this repository are licensed under the **MIT License** (see [`LICENSE`](LICENSE)). The patch in `bootloader/kibo-macos-nullterm.patch` targets upstream `BotchedRPR/kibo` and is provided under **GPL-2.0-only** to match upstream.
