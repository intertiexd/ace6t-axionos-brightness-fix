# Changelog

## v1.3.0 (2026-12-22)
- **XML hygiene:** Converted the stray C-style `//` comments inside `<timing>` in `display_id_4630946700822127507.xml` into valid XML `<!-- -->` comments (the wrapped `timeMinSecs` note is now a single comment instead of trailing past `</timing>`), and normalized the whole file to consistent 2-space indentation. The brightness curve, ramp / hysteresis tuning, and the `<= 55 nit` `120 Hz` low-brightness blocking zone are **completely unchanged** (verified semantically identical against the previous file).
- **Install-time guards in `customize.sh`:** Aborts with a clear message if `/vendor/etc/displayconfig/display_id_4630946700822127507.xml` is missing (unsupported device / ROM) or if the patched XML payload was not bundled in the zip (e.g. installed from a GitHub source tarball instead of a release zip).
- **Better boot diagnostics in `post-fs-data.sh`:** Logs every step to `/dev/.ace6t_brightness_fix.log`, checks the live stock XML's SHA-256 against a known baseline so an OTA that changed the display config is reported (module still applies, rebase recommended), and error-checks `cp` / `mount` instead of failing silently. Any existing bind-mount on the target is unmounted first so the stock file is inspected cleanly.
- **Metadata:** Shortened `module.prop` description, plus README accuracy updates for the new logging / guard behavior.

## v1.2.0 (2026-12-20)
- **Low-brightness 120 Hz blocking zone:** Added Android `DisplayDeviceConfig` `<lowerBlockingZoneConfigs>` locking the panel to **120 Hz** whenever screen brightness is **<= 55.0 nits** (`lux = -1`, ~30% linear brightness / <= ~22 lux dim lighting), eliminating dark-mode OLED gamma-shift flashes when stepping between 60 / 90 / 120 / 144 / 165 Hz at low brightness.
- Dynamic LTPS refresh-rate switching (60 / 90 / 120 / 144 / 165 Hz) remains **completely unrestricted above 55 nits**.
- Retains the official ColorOS `PLR110` `expressiveness` curve and the full smooth ramp / debounce / hysteresis tuning **unchanged**.

## v1.1.0 (2026-12-20)
- **Official ColorOS `PLR110` `expressiveness` curve:** Mapped all 26 breakpoints across `0–4,000 lux` (`2.5` → `440 nits`) directly from stock ColorOS `PLR110_16.0.10.500 (CN01)` `my_product/vendor/etc/multimedia_display_brightness_config.xml` against the panel's exact 61-point `<screenBrightnessMap>`, with smooth SDR/HBM transition across `7,000–40,000 lux`.
- Kept the full anti-hunting & smooth ramp buffer (`0.05/s` up, `0.04/s` down, `4–5 s` max duration, `2.5 s / 5 s` debounce, `3 s` short lux horizon, `+6.0 / -2.0 lux` hysteresis floor).
- Added `updateJson` in `module.prop` for native in-app updates in ReSukiSU / KernelSU / Magisk.

## v1.0.0 (2026-12-20)
- Initial release fixing AxionOS night-time auto-brightness ping-pong and instant `250 ms` brightness snaps via a systemless `DisplayDeviceConfig` bind-mount (`display_id_4630946700822127507.xml`).
- Includes a dimmer, eye-comfort `0–60 lux` night curve (`2 lux = 3.2 nits`, `10 lux = 12 nits`) for users who prefer darker low-light brightness.
