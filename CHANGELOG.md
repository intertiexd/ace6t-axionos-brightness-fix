# Changelog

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
