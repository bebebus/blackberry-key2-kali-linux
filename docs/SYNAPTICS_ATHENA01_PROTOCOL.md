# BlackBerry KEY2 (`athena`) Capacitive Keyboard Touchpad Hardware & Protocol Note

Mainline Linux (`sdm660-mainline` / postmarketOS `7.2.15-sdm660`) currently enables the mechanical keyboard matrix (`stmpe1801` at `i2c-1 @ 0x40`) and display touchscreen (`ft8719` / `edt-ft5x06` at `i2c-4 @ 0x38`), but does **not** include a device tree node or driver for the capacitive touch sensor embedded under the physical keyboard keys.

This document records the exact hardware wiring and RMI4 register protocol verified live on BlackBerry KEY2 (`bbf100`, `athena`) and implemented in [`touchpad/key2-touchpad`](../touchpad/key2-touchpad).

---

## 1. Hardware Wiring (Verified against `sdm660-bbry-athena.dtsi` & Live Silicon)

| Signal | Resource | Notes |
|---|---|---|
| **Touch IC** | Synaptics RMI4 (`Athena_01`, Manufacturer `0x01`) | 9×4 electrode capacitive touchpad matrix |
| **I2C Bus** | `/dev/i2c-1` (`soc@0/i2c@c175000`, BLSP1 QUP1) | Shared with `stmpe1801` mechanical keypad (`0x40`) |
| **I2C Address** | `0x20` | 7-bit address, repeated-start `I2C_RDWR` |
| **1.8V Rail** | `pm660_s4` + TLMM **GPIO 42** | Already enabled by `keypad-vdd-regulator` for `stmpe_keypad` |
| **2.8V Rail** | `pm660l_bob` + TLMM **GPIO 70** | Active HIGH (`1` = power on) |
| **Reset** | TLMM **GPIO 45** | Active LOW pulse (`0` for 20 ms → `1`, wait 90 ms) |
| **IRQ** | TLMM **GPIO 31** | Active LOW, internal pull-up (`GPIO_V2_LINE_FLAG_EDGE_FALLING \| BIAS_PULL_UP`) |
| **GPIO Chip** | `/dev/gpiochip0` (`3100000.pinctrl`, 114 lines) | Accessed via Linux GPIO v2 character device (`CONFIG_GPIO_CDEV=y`) |

---

## 2. RMI4 Page 0 PDT (Read Live from `Athena_01`)

| PDT Addr | Function | Query Base | Cmd Base | Ctrl Base | Data Base | IRQs |
|---|---|---|---|---|---|---|
| `0xE9` | **F34** (Flash) | `0x1C` | `0x00` | `0x08` | `0x00` | 1 (bit 0) |
| `0xE3` | **F01** (Device Control) | `0x20` | `0x1B` | `0x0C` | `0x04` | 1 (bit 1) |
| `0xDD` | **F12** (2D Touch Sensor) | `0x3D` | `0x00` | `0x12` | `0x06` | 1 (bit 2, mask `0x04`) |

Page 1 also exposes **F54** (`0xE9`: query `0x31`, cmd `0x30`, ctrl `0x0E`, data `0x00`).

### Key Registers (Page 0, `0xFF = 0x00`)

- **`0x04` (`F01_DATA_0`)**: Device Status (`bit 7 = 0x80` unconfigured after reset).
- **`0x05` (`F01_DATA_1`)**: Interrupt Status (`bit 2 = 0x04` = F12 touch ready; reading clears IRQ).
- **`0x06` (`F12_DATA_1`)**: 2D Object Reports, **4 slots × 8 bytes = 32 bytes**:
  ```
  byte 0: object_type_and_status (low nibble: 0=none, 1=finger, 2=stylus, 3=palm, 5=hover, 6=gloved)
  byte 1: x_lsb
  byte 2: x_msb   -> X in [0 .. 1080]
  byte 3: y_lsb
  byte 4: y_msb   -> Y in [0 .. 525]
  byte 5: z       -> pressure
  byte 6: wx      -> major width
  byte 7: wy      -> minor width
  ```
- **`0x0C` (`F01_CTRL_0`)**: Device Control — **MUST preserve `NO_SLEEP_ON (0x04)`** when setting `CONFIGURED (0x80)`: write **`0x84`**. Writing `0x80` clears `NO_SLEEP_ON` and puts the IC into Doze sleep mode, causing severe wakeup latency.
- **`0x0D` (`F01_CTRL_1`)**: Interrupt Enable — write **`0x04`** (F12 touch IRQ).
- **`0x12` (`F12_CTRL_8`)**: Sensor geometry (`38 04 0d 02 ...` → `MaxX = 1080`, `MaxY = 525`).
- **`0x17` (`F12_CTRL_20`)**: Reporting control — default is `12 12 00` (18-unit delta suppression); official BlackBerry init writes **`[0x01, 0x01, 0x00]`** for smooth 118 Hz (`~8.5 ms`/frame) tracking.
- **`0x1A` (`F12_CTRL_28`)**: Report field mask — write **`[0xFF]`** to enable all 8 bytes per object slot.

### Important Hardware Quirks Discovered

1. **Do NOT gate reads on `F12_DATA_15` (`0x07`)**: Even the downstream BlackBerry kernel defines `F12_DATA_15_WORKAROUND`; always read all 32 bytes of `F12_DATA_1` (`0x06`) directly on F12 IRQ.
2. **Do NOT apply a high `Z` pressure floor**: Capacitive sensing operates through thick physical keycaps, so real light thumb swipes produce modest `Z` values (`~20–36`).
3. **Typing palm/thumb guard**: Because typing on mechanical keys naturally touches the capacitive surface, the daemon monitors `/dev/input/event3` (`STMPE keypad`) in the same `select()` loop and suppresses capacitive gestures for `280 ms` after any mechanical keypress.
4. **0% idle CPU + <9 ms active latency**: The daemon sleeps on `select([irq_fd, kbd_fd], timeout=1.0)` when idle (waking purely on GPIO 31 falling edge), and drops to `timeout=0.008` while a finger is down so frames track at full sensor rate (~118 Hz) without missing level-low IRQs.
