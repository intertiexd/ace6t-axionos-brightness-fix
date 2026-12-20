# OnePlus Ace 6T (`PLR110`) / OnePlus 15R (`CPH2767`) — Auto-Brightness Fix for AxionOS (`macan`)

A systemless **ReSukiSU / KernelSU / Magisk / APatch** module that fixes **auto-brightness hunting, ping-ponging, and instant eye-hurting brightness flashes** when running **AxionOS (`macan`)** on the **OnePlus Ace 6T (`PLR110`)** and **OnePlus 15R (`CPH2767`)**.

> **Note:** Both the **OnePlus Ace 6T (`PLR110`)** and the global **OnePlus 15R (`CPH2767`)** share the exact same panel (`AA607_P_7_A0020`) and identical under-display ALS / `fusionlight_Main_2_3.json` calibration — verified against stock **`PLR110_16.0.10.500 (CN01)`** `odm.img` and `my_product.img`. This module therefore works identically on **both** devices running AxionOS (`macan`).

---

## Symptoms on Stock AxionOS

On an unpatched device running AxionOS (`macan`), auto-brightness is unusable in low light:

1. **Sudden eye-hurting brightness jumps:** Brightness slams between values like **14% → 45% → 25% → 57%** while ambient light sits between **0.0 and 1.8 lux** — a completely normal dark room.
2. **Effectively zero buffer:** Every change lands in roughly **~95 ms**. There is no easing, no debounce, and no hysteresis, so the panel behaves like a strobe whenever a hand, pillow, or lamp flickers past the sensor.
3. **Night-time ping-pong:** Brightness oscillates continuously as the sensor's own light pollution (the panel lighting up the room) feeds back into the next reading.
4. **Low-brightness dark-mode OLED refresh-rate flashes:** In dim lighting (<= ~22 lux / <= 55 nits) the panel freely steps between **60 / 90 / 120 / 144 / 165 Hz**; each LTPS refresh-rate change causes a visible **gamma-shift flash** on dark-mode OLED content, so the screen blinks whenever brightness wobbles across a refresh-rate boundary.

---

## Root Cause

AxionOS ships an AOSP-default `DisplayDeviceConfig` for this panel:

* `mMinBrightening` / `mMinDarkening` change thresholds are **0.0 lux** — even a 0.01 lux wobble counts as a real ambient change.
* Light debounce is only **1000 ms (brightening) / 750 ms (darkening)**.
* Brightness ramp is **1.0/s** with a **250 ms** maximum duration — mathematically incapable of easing a visible jump.
* There is **no `<lowerBlockingZoneConfigs>`** in the `<refreshRate>` block, so nothing pins the panel to a stable refresh rate at low brightness — the display keeps stepping between **60 / 90 / 120 / 144 / 165 Hz**, and each step produces a gamma-shift flash on dark-mode OLED content.
* ColorOS's proprietary **`OplusAutomaticBrightnessController`** smoothing (applied on top of the XML in stock ColorOS) is **absent** from AxionOS, so nothing compensates for the tight AOSP defaults.

---

## What Our Module Changes

This module supplies a patched `DisplayDeviceConfig` XML for panel `display_id_4630946700822127507` (systemless bind-mount, see below) with a smooth, ColorOS-derived auto-brightness behaviour.

### Before vs. After

| Setting | Stock AxionOS | This module (v1.2.0) |
| --- | --- | --- |
| Ramp speed (increase / decrease) | `1.0/s` (AOSP default) | `0.05/s` up · `0.04/s` down (slow + idle ramps) |
| Max ramp duration (increase / decrease) | `250 ms` cap | `4000 ms` up · `5000 ms` down |
| Manual slider ramp (`FastIncrease` / `FastDecrease`) | `1.0/s` | `0.35/s` (still snappy, no snap) |
| Light debounce up / down (and idle) | `1000 ms / 750 ms` | `2500 ms / 5000 ms` |
| Short lux horizon | AOSP default (`2000 ms`) | `3000 ms` (`ambientLightHorizonLong` = `10000 ms`) |
| Min lux hysteresis floor (brighten / darken) | `0.0 lux` (no floor) | `+6 lux` / `-2 lux` (`minimum` thresholds) |
| Lux-to-brightness curve | AOSP generic curve | **Official ColorOS `PLR110` `expressiveness` curve** — 26 breakpoints, `0–4,000 lux` (`2.5` → `440 nits`), smooth SDR/HBM hand-off across `7,000–40,000 lux` |
| Low-brightness refresh rate | Free 60 / 90 / 120 / 144 / 165 Hz switching (dark-mode gamma-shift flashes) | **`lowerBlockingZoneConfigs`: <= 55.0 nits (`lux = -1`) locked to 120 Hz**; unrestricted 60 / 90 / 120 / 144 / 165 Hz above 55 nits |

---

## How It Works

* `post-fs-data.sh` runs early at boot, **before** `SurfaceFlinger` / the display HAL reads the display config.
* The patched `display_id_4630946700822127507.xml` is copied to **tmpfs** (`/dev/`) so the mount is decoupled from `/data/adb/modules` and cannot be unmounted by module updates.
* The temp copy is given the exact SELinux context of the original (`u:object_r:vendor_configs_file:s0`) and mounted **read-only** (`mount -o bind,ro`) over `/vendor/etc/displayconfig/display_id_4630946700822127507.xml`.
* No file in `/vendor` is ever modified, so the fix **survives AxionOS OTA updates**, needs **no metamodule**, and is cleanly reverted by disabling the module.

---

## Installation

1. Download the release zip from **[Releases](https://github.com/intertiexd/ace6t-axionos-brightness-fix/releases)** *(do not download GitHub's "Source code" zip)*.
2. Flash it in **ReSukiSU / KernelSU / Magisk / APatch**.
3. Reboot — auto-brightness is now smooth. Future updates can be picked up natively in-app via `updateJson`.

**Uninstall:** Disable or remove the module in your root manager and reboot. `/vendor` was never touched, so removal is immediate and complete.

> **Companion module:** Using an Ace 6T (`PLR110`) on AxionOS? Pair this with the **[Ace 6T Camera Fix](https://github.com/intertiexd/ace6t-axionos-camera-fix)** to fix all rear and front camera issues on `PLR110` hardware.

---

## Credits

* Diagnosed, engineered, and built with **Antigravity (Gemini)**.
