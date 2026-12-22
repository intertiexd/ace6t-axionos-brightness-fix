# OnePlus Ace 6T (`PLR110` / `macanc`) — Auto-Brightness & OLED Flicker Fix for AxionOS (`macan`)

A systemless **ReSukiSU / KernelSU / Magisk / APatch** module that fixes **auto-brightness hunting, instant flashes, and low-brightness dark-mode OLED refresh-rate flicker** on the **OnePlus Ace 6T (`PLR110`, `macanc`)** running **AxionOS (`macan`)**.

**Tested on:** AxionOS 2.9 (Android 16) · OnePlus Ace 6T (`PLR110`) · ReSukiSU `v4.2.0-rc3`

> **OnePlus 15R (`CPH2767`):** *Untested, same panel ID (`AA607_P_7_A0020` / `display_id_4630946700822127507`)* and identical ALS calibration (`fusionlight_Main_2_3.json`). Should work identically on AxionOS (`macan`).

---

## Why This Happens

AxionOS ships an AOSP-default `DisplayDeviceConfig` for this panel without ColorOS's proprietary `OplusAutomaticBrightnessController` smoothing:

* **Zero hysteresis & tiny debounce:** `0.0 lux` change floors and `1000 ms / 750 ms` debounce cause constant ping-ponging in dim rooms (`0–2 lux`).
* **Instant brightness snaps:** `1.0/s` ramp with a `250 ms` cap makes brightness jump abruptly (`14% → 45% → 25% → 57%`) in ~95 ms.
* **No low-brightness refresh-rate lock:** Below ~55 nits, the LTPS panel freely steps across `60 / 90 / 120 / 144 / 165 Hz`; each step causes a visible gamma-shift flash on dark-mode OLED backgrounds.

---

## What It Fixes

This module mounts a patched `DisplayDeviceConfig` XML for panel `display_id_4630946700822127507` at early boot:

| Setting | Stock AxionOS (`macan`) | With This Module (`v1.3.0`) |
| :--- | :--- | :--- |
| **Auto-brightness curve** | AOSP generic curve | **Official ColorOS `PLR110` `expressiveness` curve** (26 breakpoints across `0–4,000 lux` + smooth `7,000–40,000 lux` SDR/HBM hand-off) |
| **Ramp speed (auto / idle)** | `1.0/s` (`250 ms` max) | `0.05/s` up · `0.04/s` down (`4000 ms` / `5000 ms` max) |
| **Manual slider ramp** | `1.0/s` | `0.35/s` (responsive without harsh snaps) |
| **Light debounce & horizon** | `1000 ms / 750 ms` · `2000 ms` short | `2500 ms / 5000 ms` · `3000 ms` short / `10000 ms` long |
| **Lux hysteresis floor** | `0.0 lux` | `+6 lux` brightening · `-2 lux` darkening |
| **Low-brightness refresh rate** | Free `60–165 Hz` switching (dark-mode flashes) | **`<= 55.0 nits` (`lux = -1`) locked to `120 Hz`**; unrestricted up to your configured max refresh rate above 55 nits |

### Refresh-Rate & Scope Notes
* **Follows Settings max refresh rate:** Even with this module installed, Android's user setting (**Settings → Display → Max / Peak refresh rate**) always takes higher priority (`PRIORITY_USER_SETTING_PEAK_REFRESH_RATE`) than the low-zone vote — so if you cap the phone at 60 Hz or 90 Hz in Settings, it stays capped there, and above 55 nits it scales up to whatever max refresh rate you configured.
* **144 / 165 Hz games below 55 nits:** Games that explicitly request a display mode (`preferredDisplayModeId`) or `preferredMinRefreshRate > 120` override the low-zone vote and run at 144 / 165 Hz (within your Settings max refresh rate). Games that only pass a soft frame-rate hint (`Surface.setFrameRate` / `preferredRefreshRate`) stay locked at `120 Hz` until brightness is raised above ~55 nits (~30% slider).
* **Battery trade-off:** Holding `120 Hz` below 55 nits eliminates dark-mode gamma flashes at a small night-time power cost compared to idling at `60 Hz` on static screens.
* **ColorOS parity note:** Stock ColorOS relies on additional proprietary display XMLs and `OplusAutomaticBrightnessController` runtime logic (per-scenario curves, adaptive smoothing, OEM-only tables) that AOSP's `DisplayDeviceConfig` does not parse. This module does not replicate every ColorOS XML, but it is our best systemless AOSP approximation using the stock `PLR110` curve and tuning.

---

## How It Works

* `post-fs-data.sh` runs early at boot, **before** `DisplayManagerService` (`system_server`) loads `DisplayDeviceConfig`.
* Copies the patched XML into `/dev/` `tmpfs` (decoupled from `/data/adb/modules` so root-manager updates or `try_umount` cannot break it), matches the original SELinux label (`vendor_configs_file`), and bind-mounts it read-only over `/vendor/etc/displayconfig/display_id_4630946700822127507.xml`.
* Checks the underlying stock XML's SHA-256 at boot and logs an OTA drift warning if a future ROM update changes the stock display config.
* Never modifies `/vendor`, survives AxionOS OTAs, requires no metamodule, and supports in-app updates via `updateJson`.

---

## Installation

1. Download **`Ace6T-Brightness-Fix-v1.x.zip`** from **[Releases](https://github.com/intertiexd/ace6t-axionos-brightness-fix/releases)** *(do not use GitHub's "Source code" zip)*.
2. Flash in **ReSukiSU / KernelSU / Magisk / APatch** and reboot.
3. To revert, disable or uninstall the module in your root manager and reboot.

### Troubleshooting

Check the boot log (including stock-XML OTA drift status):
```sh
adb shell su -c 'cat /dev/.ace6t_brightness_fix.log'
```

---

## Companion Modules

* **[Ace 6T Full Camera Fix](https://github.com/intertiexd/ace6t-axionos-camera-fix)** — Fixes 0.6x, 1x, 2x, and 16MP front camera on OnePlus Ace 6T (`PLR110`) running AxionOS (`macan`).
* **[AxionOS Bubble IME Fix](https://github.com/intertiexd/axionos-bubble-ime-fix)** — Vector/LSPosed hook fixing Gboard/IME spawning behind Android Chat Bubbles.

---

## Credits

* **intertiexd** — module author, device testing, and release engineering.
* **Antigravity (Gemini)** — ALS/ColorOS curve extraction, `DisplayDeviceConfig` tuning, and module engineering.
* **Claude (Opus)** — code & architecture review that drove the `v1.3.0` XML hygiene, panel guard, and OTA drift checks.

---

## License

MIT — see [`LICENSE`](LICENSE).
