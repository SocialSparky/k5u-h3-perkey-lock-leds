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
