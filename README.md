# Keychron K5 Ultra 8K (ANSI RGB) — Per-Key Lock LEDs Firmware

Custom ZMK firmware for the **Keychron K5 Ultra 8K (ANSI RGB)** that enables and synchronizes **per-key Caps Lock and Num Lock LED indicators** across **Wired (USB)**, **2.4GHz**, and **Bluetooth** modes, with proper idle/sleep and wake behavior.

## Firmware Variants

Download prebuilt `.bin` files (with Realtek MP header pre-applied) from the [Releases](https://github.com/SocialSparky/k5u-h3-perkey-lock-leds/releases) page:

* **`k5u-ansi-perkey-leds-with-bezel.bin`** (`main` branch — recommended): Per-key Caps Lock and Num Lock LEDs across all modes, **with** the 2.4GHz and Bluetooth bezel status LEDs enabled.
* **`k5u-ansi-perkey-leds-no-bezel.bin`** (`no-wireless-bezel` branch): Per-key Caps Lock and Num Lock LEDs across all modes, **with** the bright 2.4GHz and Bluetooth bezel status LEDs disabled.

## Compatibility

* **Compatible:** Keychron **K5 Ultra 8K ANSI RGB** (`keychron_k5_ultra_ansi` / Realtek RTL87x2G ZMK hardware, e.g., `K5U-H3`, any switch variant).
* **NOT Compatible (do not flash):**
  * Keychron K5 Ultra **ISO** or **JIS** layouts (different key matrix and LED indices).
  * Keychron **K5 Max**, **K5 Pro**, or **K5 QMK** (different STM32/QMK hardware).
  * Non-RGB / single-color white backlight variants.

## What Changed vs. Stock Keychron Firmware

* Removed hard-coded `ZMK_TRANSPORT_USB` guards in the RGB and LED drivers so per-key lock indicators (`os_state_indicate()`) stay active on 2.4GHz and Bluetooth.
* Patched `rgb_underglow_event_listener()` so the RGB thread wakes on wireless idle/wake transitions even when the main backlight is turned off, ensuring lock LEDs sleep and restore cleanly.
* Restored USB lock indicator state on `USB_DC_RESUME` and documented the 74HC595 shift register bit mapping in the board overlay.

## Upstream

Forked from [Keychron/zmk](https://github.com/Keychron/zmk) and licensed under the MIT License.

## How to Flash

Keychron Launcher does not support uploading custom `.bin` files for the K5 Ultra 8K, so flashing is done via the included Python HID DFU script (`flash_k5u_h3.py`) on Linux.

1. Download either `k5u-ansi-perkey-leds-with-bezel.bin` or `k5u-ansi-perkey-leds-no-bezel.bin` from the [Releases](https://github.com/SocialSparky/k5u-h3-perkey-lock-leds/releases) page, along with `flash_k5u_h3.py` from this repository.
2. **Close Keychron Launcher** (if open), **unplug the 2.4GHz wireless dongle**, set the keyboard's mode switch to **Cable (Wired)**, and connect it directly via USB-C.
3. Run the flasher from a terminal:
   ~~~bash
   sudo python3 flash_k5u_h3.py flash k5u-ansi-perkey-leds-with-bezel.bin
   ~~~
   *(Replace the filename with `k5u-ansi-perkey-leds-no-bezel.bin` for the no-bezel-LED variant.)*
4. Wait for `CRC verified OK by device.` and `switch command sent.`—the keyboard will reboot automatically onto the new firmware.

## Notes
* Skip official Firmware Updates in Keychron Launcher after flashing, or it will overwrite this mod.
* Base firmware: [Keychron/zmk (rtl8762g)](https://github.com/Keychron/zmk/tree/rtl8762g)
* Linux flasher: [naaraxi/zmk (openrgb)](https://github.com/naaraxi/zmk/tree/openrgb)

## Linux Troubleshooting: Lock LEDs Turning Off When Docking or Connecting USB Devices

### Symptom
On Linux X11 desktops (such as Linux Mint / Cinnamon, MATE, or Xfce), the **Num Lock** (or **Caps Lock**) per-key LED turns off spontaneously—most noticeably when docking a wireless mouse or hotplugging certain USB peripherals—even though Num Lock still works when typing (`xset q` still reports `Num Lock: on`).

### Cause
This is a Linux host behavior rather than a firmware issue:
* Many modern wireless mice and charging docks (for example, the **Logitech G502 X LIGHTSPEED**, `046d:c098`) register as composite USB devices that include a secondary HID keyboard interface (`:1.1`) for onboard macro or media bindings.
* When the Linux kernel enumerates that secondary keyboard interface, it broadcasts a host-wide `EV_LED` (`0x00`) reset across all attached keyboards, clearing the physical lock LEDs on the Keychron K5 Ultra while X11 keeps its logical lock state enabled.

### Quick Fix (Automated Script)

If you prefer not to run the manual steps below, download and run [`fix-numlock-x11.sh`](fix-numlock-x11.sh) from the root of this repository on X11 desktops (run it as your normal desktop user—not with `sudo`; it prompts for `sudo` only when writing system files):

1. **Install the universal X11 Num Lock auto-resync service (recommended first step):**
   ```bash
   curl -fsSL [https://raw.githubusercontent.com/SocialSparky/k5u-h3-perkey-lock-leds/main/fix-numlock-x11.sh](https://raw.githubusercontent.com/SocialSparky/k5u-h3-perkey-lock-leds/main/fix-numlock-x11.sh) -o fix-numlock-x11.sh
   chmod +x fix-numlock-x11.sh
   ./fix-numlock-x11.sh
   ```
   *(Alternatively, download `fix-numlock-x11.sh` directly from this repository page alongside `flash_k5u_h3.py`.)*

2. **Optional — detect and unbind a specific conflicting USB peripheral:**
   If a mouse dock or other composite USB device still causes repeated flickers or leaves an unused lock LED stuck off, re-run with `--detect-unbind` and follow the prompt to disconnect and reconnect only that device:
   ```bash
   ./fix-numlock-x11.sh --detect-unbind
   ```

3. **Remove everything installed by the script:**
   ```bash
   ./fix-numlock-x11.sh --uninstall
   ```

> **Note:** The script exits without making changes on Wayland sessions, since Wayland compositors manage keyboard lock states independently.

### Manual Workaround (X11)

#### 1. Unbind the Peripheral's Dummy Keyboard Interface (Optional)
If your mouse or dock exposes an unused keyboard sub-interface (`bInterfaceNumber=="01"`), add a `udev` rule to unbind `usbhid` from that interface while keeping pointer tracking (`00`) and battery/charging (`02`) active. Replace `046d` and `c098` if your device has a different `ID` in `lsusb`:

```bash
sudo tee /etc/udev/rules.d/99-ignore-mouse-kbd.rules >/dev/null <<'EOF'
ACTION=="bind", SUBSYSTEM=="usb", DRIVER=="usbhid", ATTRS{idVendor}=="046d", ATTRS{idProduct}=="c098", ATTR{bInterfaceNumber}=="01", RUN+="/bin/sh -c 'echo -n %k > /sys/bus/usb/drivers/usbhid/unbind'"
EOF
sudo udevadm control --reload-rules
```

#### 2. Create the X11 Lock Indicator Re-Sync Script
Because the kernel binds `usbhid` before `udev` rules execute, create a helper script that watches for `/sys/class/leds/*numlock*/brightness` dropping to `0` and pulses X11's `Num Lock` modifier (`off` to `on`) only when X11 already has Num Lock enabled:

```bash
sudo tee /usr/local/bin/resync-numlock-led.sh >/dev/null <<'EOF'
#!/bin/bash

DROP_DETECTED=0
for _ in $(seq 1 25); do
    if grep -qx "0" /sys/class/leds/*numlock*/brightness 2>/dev/null; then
        DROP_DETECTED=1
        break
    fi
    sleep 0.05
done

if [ "$DROP_DETECTED" -eq 0 ]; then
    exit 0
fi

sleep 0.05

DISP="${DISPLAY}"
XAUTH="${XAUTHORITY}"

if [ -z "$DISP" ] || [ -z "$XAUTH" ]; then
    SESSION_PID=$(pgrep -u "$USER" -n -f "cinnamon-session|mate-session|xfce4-session|csd-keyboard" || true)
    if [ -n "$SESSION_PID" ] && [ -r "/proc/$SESSION_PID/environ" ]; then
        [ -z "$DISP" ] && DISP=$(tr '\0' '\n' < "/proc/$SESSION_PID/environ" | sed -n 's/^DISPLAY=//p' | head -n1)
        [ -z "$XAUTH" ] && XAUTH=$(tr '\0' '\n' < "/proc/$SESSION_PID/environ" | sed -n 's/^XAUTHORITY=//p' | head -n1)
    fi
fi

DISP="${DISP:-:0}"
XAUTH="${XAUTH:-$HOME/.Xauthority}"

DISPLAY="$DISP" XAUTHORITY="$XAUTH" python3 -c '
import ctypes
x11 = ctypes.cdll.LoadLibrary("libX11.so.6")
x11.XOpenDisplay.argtypes = [ctypes.c_char_p]
x11.XOpenDisplay.restype = ctypes.c_void_p
x11.XkbKeysymToModifiers.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
x11.XkbKeysymToModifiers.restype = ctypes.c_uint
x11.XkbGetIndicatorState.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.POINTER(ctypes.c_uint)]
x11.XkbLockModifiers.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.c_uint, ctypes.c_uint]
dpy = x11.XOpenDisplay(None)
if dpy:
    mask = x11.XkbKeysymToModifiers(dpy, 0xff7f)
    state = ctypes.c_uint()
    x11.XkbGetIndicatorState(dpy, 0x0100, ctypes.byref(state))
    if state.value & 0x02:
        x11.XkbLockModifiers(dpy, 0x0100, mask, 0)
        x11.XFlush(dpy)
        x11.XkbLockModifiers(dpy, 0x0100, mask, mask)
        x11.XFlush(dpy)
    x11.XCloseDisplay(dpy)
'
EOF
sudo chmod +x /usr/local/bin/resync-numlock-led.sh
```

#### 3. Run a `systemd --user` Udev Watcher
Running the watcher inside your user session avoids `systemd-udevd` sandboxing and restores the Num Lock LED within ~200 ms whenever the device connects or disconnects (update `46d/c098/` to match your peripheral's `VID/PID` without leading zeros):

```bash
mkdir -p ~/.config/systemd/user

tee ~/.config/systemd/user/numlock-dock-sync.service >/dev/null <<'EOF'
[Unit]
Description=Re-sync X11 Num Lock LED on composite USB device hotplug
After=graphical-session.target

[Service]
Type=simple
ExecStart=/bin/bash -c 'stdbuf -oL udevadm monitor --udev --subsystem-match=usb --property | grep --line-buffered -E "^PRODUCT=46d/c098/" | while read -r _; do flock -n "${XDG_RUNTIME_DIR:-/tmp}/resync-numlock.lock" /usr/local/bin/resync-numlock-led.sh; done'
Restart=always
RestartSec=2

[Install]
WantedBy=default.target
EOF

systemctl --user daemon-reload
systemctl --user enable --now numlock-dock-sync.service
```

> **Note:** This re-sync helper targets X11 desktop sessions (`libX11`). Wayland compositors manage keyboard lock states independently.
