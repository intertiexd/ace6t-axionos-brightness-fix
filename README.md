# OnePlus Ace 6T (`PLR110`) — Auto-Brightness, HBM & Flicker Fix for AxionOS

Systemless **ReSukiSU / KernelSU / Magisk / APatch** module (with an optional bundled **Xposed** companion module) that fixes **auto-brightness hunting, low-brightness OLED flicker, and dim outdoor brightness** on the **OnePlus Ace 6T (`PLR110`)** running **AxionOS (`macan`)**.

**Tested on:** AxionOS 2.9 (Android 16) · OnePlus Ace 6T (`PLR110`)  
*(OnePlus 15R `CPH2767` uses the same display panel ID and should work, but is untested.)*

## What It Fixes

### Part 1 — Display & LTM Configs (Works Without Xposed)
* **True panel calibration & HBM:** Replaces AxionOS's mis-mapped brightness table with ColorOS's `2–1,772 nit` Apollo calibration, lowers the HBM threshold to `5,000 lux`, extends the HBM window to `15 min / 30 min`, and adds thermal throttling caps.
* **ColorOS auto-brightness curve & smoothing:** Uses the ColorOS `expressiveness` curve with smooth ramps, debounce, and hysteresis to stop dim-room ping-ponging and instant brightness jumps.
* **Low-brightness flicker fix:** Locks refresh rate to `120 Hz` at `<= 70 nits` to stop dark-mode OLED gamma flashes (unrestricted above `70 nits`, and always respects your Settings max refresh rate).
* **Tuned Qualcomm LTM:** Lowers hardware LTM activation from `10,000` to `2,000 lux`.

### Part 2 — Rear Light Sensor Fusion (Optional Xposed Module)
* Bundles **`Ace 6T Dual-Sensor ALS`**, which uses the rear ambient light sensor (`stk37600`) outdoors so body shadow on the front sensor doesn't hold HBM back.
* Requires **LSPosed or equivalent** (skipped automatically if no Xposed framework is installed).

## Installation

1. Download **`Ace6T-Brightness-Fix-v2.1.0.zip`** from **[Releases](https://github.com/intertiexd/ace6t-axionos-brightness-fix/releases)** *(not GitHub's "Source code" zip)*.
2. Flash in **ReSukiSU / KernelSU / Magisk / APatch**.
3. *(Optional, for Part 2)* Open **LSPosed** (or equivalent), enable **Ace 6T Dual-Sensor ALS** for **System Framework (`android`)**, and reboot.

## Notes

* **Dimmer indoors than `v1.3.0`:** Intentional — `v2.x` matches ColorOS's real nit curve instead of AxionOS's shifted scale. Manual slider adjustments are still learned by Android.
* **Scope:** Covers ColorOS panel calibration, curve, HBM, dual-sensor fusion, and LTM; ColorOS per-app brightness overrides and UIR ACL-unlock are not included.
* **Logs:** `/dev/.ace6t_brightness_fix.log`, `/dev/.ace6t_brightness_fix_service.log`, and Xposed tag `[Ace6TDualSensorALS]` (`setprop debug.ace6t.als_log 1` for verbose outdoor logs).

## Companion Modules

* **[Ace 6T Camera Fix](https://github.com/intertiexd/ace6t-axionos-camera-fix)** — Fixes 0.6x, 1x, 2x, and 16MP front camera on Ace 6T (`PLR110`).
* **[AxionOS Bubble IME Fix](https://github.com/intertiexd/axionos-bubble-ime-fix)** — Xposed module fixing Gboard floating keyboard spawning behind Chat Bubbles.

## Credits & License

* **intertiexd** — author, device testing, and releases.
* **Gemini Neon** — firmware/HAL reverse engineering, module engineering, and live verification.
* **Claude Opus and ChatGPT Astra** — code & architecture reviews since `v1.3.0` and hardening.

MIT — see [`LICENSE`](LICENSE).
