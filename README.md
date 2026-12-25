# OnePlus Ace 6T (`PLR110` / `macanc`) — Auto-Brightness, HBM & OLED Flicker Fix for AxionOS (`macan`)

A systemless **ReSukiSU / KernelSU / Magisk / APatch** module (with an optional bundled **Xposed** companion module) that fixes **auto-brightness hunting, low-brightness dark-mode OLED flicker, mis-calibrated peak brightness, and dim outdoor HBM** on the **OnePlus Ace 6T (`PLR110`, `macanc`)** running **AxionOS (`macan`)**.

**Tested on:** AxionOS 2.9 (Android 16) · OnePlus Ace 6T (`PLR110`) · ReSukiSU `v4.2.0-rc3`

> **OnePlus 15R (`CPH2767`):** *Untested, same panel ID (`AA607_P_7_A0020` / `display_id_4630946700822127507`)* and identical ALS calibration (`fusionlight_Main_2_3.json`). Should work identically on AxionOS (`macan`).

---

## Why This Happens

AxionOS ships an AOSP-default `DisplayDeviceConfig` for this panel without ColorOS's hardware Apollo calibration, dual-sensor fusion, or smoothing:

* **Mis-mapped `<screenBrightnessMap>` (`2.25×` off at peak):** Stock AxionOS copied ColorOS logical levels (`0..4094 → 2..783.5 nits`) instead of ColorOS's hardware-DBV Apollo table (`3515 → 783.965 nits`, `4094 → 1,772.0 nits`), shifting indoor nit targets and breaking HDR headroom.
* **Outdoor HBM locked away:** HBM (`785–1,772 nits`) is gated behind `<minimumLux>10000</minimumLux>` and a `5 min / 30 min` cap — even dragging the manual slider to 100% stays hard-capped at `783 nits` below `10,000 lux`.
* **Rear ambient light sensor (`stk37600`) unused:** `Oplus FusionLight Sensor` only wraps the front under-screen sensor (`tcs3720`). Outdoors, your head/body shades the front sensor down to `1,400–3,300 lux` while the rear sensor facing the sky sees `15,000–65,000+ lux`.
* **Zero hysteresis, instant snaps & low-brightness flicker:** `0.0 lux` change floors, `1000/750 ms` debounce, `1.0/s` (`250 ms` cap) ramps, and no low-brightness refresh-rate blocking zone cause dim-room ping-ponging and dark-mode OLED gamma-shift flashes.

---

## What It Fixes

This module combines **Part 1 (systemless XMLs — works standalone without Xposed)** and **Part 2 (optional bundled Xposed companion module for rear-sensor fusion)**:

| Setting | Stock AxionOS (`macan`) | With This Module (`v2.1.0`) |
| :--- | :--- | :--- |
| **Panel nit calibration (`<screenBrightnessMap>`)** | `2.06 → 783.5 nits` (mis-mapped) | **True 66-point ColorOS Apollo HW DBV table (`2.0 → 783.965 → 1,772.0 nits`)** |
| **Auto-brightness curve** | AOSP generic curve | **Exact ColorOS `PLR110` `expressiveness` true nits (`0–10,000 lux`)** + smooth outdoor HBM climb (`11,667 → 55,000 lux` / `1,772 nits`) |
| **Outdoor HBM & thermal safety** | `minLux = 10,000` · `5 min / 30 min` · no thermal clamp | **`minLux = 5,000` · `15 min / 30 min`** · `<thermalThrottling>` (`~1,200` / `784` / `440 nits` at moderate / severe / critical) |
| **Rear ALS fusion (`stk37600`)** | Unused (front sensor only) | **Bundled Xposed module (`Ace 6T Dual-Sensor ALS`)** — `50 lux` dark-room floor, `1,500–5,000 lux` outdoor blend ramp, median-of-3 spike filter |
| **Ramp speed (auto / manual)** | `1.0/s` (`250 ms` max) | `0.05/s` up · `0.04/s` down (`4000 ms` / `5000 ms` max) · `0.35/s` manual |
| **Light debounce & hysteresis** | `1000/750 ms` · `0.0 lux` floor | `2500/5000 ms` · `3000 ms` short horizon · `+6 / -2 lux` floor |
| **Low-brightness refresh rate** | Free `60–165 Hz` switching | **`<= 70.0` true nits (`lux = -1`) locked to `120 Hz`**; unrestricted up to your Settings max refresh rate above `70 nits` |
| **Qualcomm hardware LTM** | `LuxStartPoint = 10,000` | Bind-mounted `ltm_config` with `LuxStartPoint = 2,000` (`0 2000 5000 15000 40000 → 0 0 64 128 192`) |

### Important Notes
* **Indoors looks dimmer than `v1.3.0`:** This is intentional. `v1.3.0` ran on AxionOS's shifted nit map and sat ~25–35% brighter than ColorOS's real nit targets indoors. `v2.0.0` matches ColorOS's actual panel luminance; Android's short-term model will still learn from any manual slider nudges you make.
* **HBM behavior:** Auto-brightness enters the hardware HBM band (`> 785 nits`) above `~11,700 lux` and reaches `1,772 nits` at `55,000 lux`. Above `5,000 lux`, dragging the manual slider to 100% also unlocks HBM — bounded by the `15 min / 30 min` window and `<thermalThrottling>`.
* **Qualcomm LTM note:** Hardware LTM (`HWCLightSensor`) reads the front ALS directly inside the vendor HAL (outside `system_server` dual-sensor fusion). Outdoor contrast impact is still pending real-sunlight before/after verification.
* **Refresh-rate behavior:** Android's user setting (**Settings → Display → Max / Peak refresh rate**) always overrides the low-zone vote (`PRIORITY_USER_SETTING_PEAK_REFRESH_RATE`). Games requesting an explicit display mode (`preferredDisplayModeId`) or `preferredMinRefreshRate > 120` also override the low zone; soft frame-rate hints stay locked at `120 Hz` below `70 nits`.
* **ColorOS parity note:** Reconstructs ColorOS's Apollo panel calibration, `expressiveness` curve, `1,772-nit` HBM ceiling, dual-sensor (`stk37600`) fusion, and Qualcomm LTM; ColorOS-only extras such as per-app brightness overrides (`display_brightness_app_list.xml`) and UIR ACL-unlock (`IDisplayPanelFeature`) are not included.

---

## How It Works

### Part 1 — Systemless XML Mounts (Works Without Xposed)
* `post-fs-data.sh` runs before `DisplayManagerService` and `composer-service` start, copies both patched XMLs into `/dev/` `tmpfs` (decoupled from `/data/adb/modules`), preserves their original `vendor_configs_file` SELinux labels, and enforces read-only bind-mounts (`mount -o remount,bind,ro`).
* Verifies mount IDs, staging inodes, SELinux labels, and read-only status before publishing `ace6t.brightness_fix.ready=1` (plus legacy `ace6t.brightness_fix.active=200` for `v2.0.0` APK compatibility). Foreign mounts are left untouched; a failed display mount blocks readiness, while missing LTM logs degraded mode without blocking the main display curve.

### Part 2 — Bundled Xposed Companion Module (`Ace 6T Dual-Sensor ALS`)
* **Requirements:** LSPosed or equivalent installed (if no Xposed framework is detected, the installer skips the APK and Part 1 runs standalone).
* Unified installer/service policy (`companion.sh`) with persistent preferences and ownership tracking under `/data/adb/ace6t_brightness_fix/` (existing module-local `no_companion_apk` flags migrate automatically; remove both flags to re-enable auto-install). Disabling an already-installed hook is controlled separately in your Xposed manager.
* Requires `ace6t.brightness_fix.ready=1`, gates both hooks behind all-or-nothing registration with rollback cleanup, requires two distinct timely rear samples before fusion, bounds forward timestamp skew (`±1 s`) with strictly non-decreasing controller timestamps, expires stale front/rear samples after a provisional `10 s` on the next sensor event, and requires fresh front input after dual silence.
* Non-invasively hooks `AutomaticBrightnessController` (`setLightSensorEnabled` + `handleLightSensorEvent`) in `android` (`system_server`) with strict pre-hook reflection signature checks. Subscribes to rear `stk37600` (`type=33171055`, `250 ms`) on the controller's own `mHandler` thread only while auto-brightness is active, ignores rear light below `50 lux` front (dark-room guard), filters single-frame glitches with a median-of-3 window, and blends rear lux linearly across `1,500–5,000 lux`.
* **APK signing certificate SHA-256:** `03:C2:0A:B2:34:92:5F:17:72:AE:06:7A:75:0A:02:E6:94:3F:97:54:EB:EB:37:63:B5:F7:13:23:81:E9:52:EF`

---

## Installation

1. Download **`Ace6T-Brightness-Fix-v2.1.0.zip`** from **[Releases](https://github.com/intertiexd/ace6t-axionos-brightness-fix/releases)** *(do not use GitHub's "Source code" zip)*.
2. Flash in **ReSukiSU / KernelSU / Magisk / APatch**.
3. *(Optional, for Part 2 rear-sensor fusion)* Open your Xposed manager (**LSPosed or equivalent**), enable **Ace 6T Dual-Sensor ALS** for **System Framework (`android`)**, and reboot.
4. **Uninstall or downgrade:** Companion cleanup is best-effort and only removes an APK whose recorded install snapshot matches module ownership (preserving independently installed or newer copies). Remove a leftover companion manually if desired.

### Troubleshooting

Check the boot mount and companion installation logs.
```sh
adb shell su -c 'cat /dev/.ace6t_brightness_fix.log; echo ---; cat /dev/.ace6t_brightness_fix_service.log'
```

Check Xposed logs for `[Ace6TDualSensorALS]` (run `adb shell su -c 'setprop debug.ace6t.als_log 1'` to log every outdoor fusion boost beyond the first 3 per boot). Note: if a future ROM build inlines private `AutomaticBrightnessController.handleLightSensorEvent`, front-event fusion will stop firing even though boot signature checks pass.

---

## Companion Modules

* **[Ace 6T Full Camera Fix](https://github.com/intertiexd/ace6t-axionos-camera-fix)** — Fixes 0.6x, 1x, 2x, and 16MP front camera on OnePlus Ace 6T (`PLR110`) running AxionOS (`macan`).
* **[AxionOS Bubble IME Fix](https://github.com/intertiexd/axionos-bubble-ime-fix)** — Xposed module fixing floating Gboard spawning behind Android Chat Bubbles.

---

## Credits

* **intertiexd** — module author, device testing, and release engineering.
* **Gemini Neon** — firmware/HAL reverse engineering, module engineering, and live device verification.
* **Claude Opus and ChatGPT Astra** — code & architecture reviews across versions since `v1.3.0`, mount-readiness / companion-ownership / sensor-freshness hardening, and release verification checks.

---

## License

MIT — see [`LICENSE`](LICENSE).

## Building from Source

For offline inspection, run `./build.sh --unsigned` inside `dual-sensor-apk/`. For signed release packaging, place the release `keystore.jks` in `dual-sensor-apk/`, export `KS_PASS` (and optionally `KEY_PASS`), and run `./package.sh` from the repo root — the packager verifies the pinned signing certificate, manifest metadata, DEX stub exclusion, and the nested APK inside the final ZIP.
