# Changelog

## v2.1.0 (2026-12-25)
- **Verified display readiness (`post-fs-data.sh`):** Checks kernel mount IDs, staging inodes, SELinux labels, and read-only status before publishing `ace6t.brightness_fix.ready=1` (plus legacy `active=200` for `v2.0.0` APKs); leaves foreign mounts untouched and logs LTM failure as degraded without blocking display readiness.
- **Persistent companion preferences & conservative ownership (`companion.sh`, `service.sh`, `uninstall.sh`):** Unified install policy under `/data/adb/ace6t_brightness_fix/` (`0700`), migrating legacy `no_companion_apk` / `.companion_installed_vc`, verifying `firstInstallTime` + `base.apk` SHA-256 ownership before deferred uninstall, and capturing `pm`/`dumpsys` output through pipes in `service.sh` to avoid Android 16 SELinux `avc` denials on `/dev/` log FDs.
- **Dual-Sensor ALS hook hardening (`HookInit.java` `v2.1.0`):** Requires `ready=1`, gates partial hook registration with rollback `unhook()`, enforces a 2-sample distinct-timestamp startup gate, adds `10 s` event-driven staleness expiry + fresh-front requirement after dual silence, commits `rearWasDriving` only after successful `invoke`, and fixes timestamp bookkeeping with a `1 s` forward-skew tolerance so timestamps passed to `AutomaticBrightnessController` never move backwards.
- **Release verification:** Added `verify-apk.sh` pinning the release certificate SHA-256, `aapt2` metadata, single DEX (no stubs), `env:` keystore passwords, and nested-APK verification inside `package.sh`.
- **Credits:** Hardening & offline verification by **ChatGPT Astra** (building on **Claude Opus**'s reviews), live Android 16 SELinux/timestamp bug discovery & verification by **Gemini Neon**.

## v2.0.0 (2026-12-23)
- **True 1,772-nit Apollo `<screenBrightnessMap>`:** Replaced AxionOS's mis-mapped 61-point table (which copied ColorOS logical levels `0..4094 -> 2..783.5 nits`) with a strictly monotone 66-point hardware-DBV map extracted from ColorOS `display_apollo_list_AA607_P_7_A0020_dsc_cmd_mode_panel.xml` (`2.0 -> 783.965 -> 785.0 -> 1,772.0 nits`, `transitionPoint=0.858574`), restoring true HDR headroom and accurate nit scaling.
- **Outdoor HBM & thermal safety:** Lowered HBM `<minimumLux>` from `10000` to `5000`, extended `<timeMaxSecs>` from `300` to `900` s (15 min per 30 min window), and added `<thermalThrottling>` (`moderate -> ~1,200 nits`, `severe -> 784 nits`, `critical -> 440 nits`).
- **True-nit ColorOS `expressiveness` curve & 70-nit low-zone lock:** Rebuilt the 34-point `<luxToBrightnessMapping>` on true hardware DBV (`0..10,000 lux` exact ColorOS nits, climbing smoothly from `11,667` to `55,000 lux` / `1,772 nits`). Indoors will appear ~25–35% dimmer than `v1.3.0` because `v1.3.0` ran on AxionOS's shifted nit map. Adjusted `<lowerBlockingZoneConfigs>` to `70.0` true nits (`120 Hz`), sitting cleanly between ColorOS's dim zone (`<= 25 lux` / `67 nits`) and indoor plateau (`30–100 lux` / `80–87 nits`).
- **Tuned Qualcomm LTM config:** Bind-mounts `ltm_config_AA607_P_7_A0020_dsc_cmd_mode_panel.xml` (`LuxStartPoint=2000`, contrast ramp `0 2000 5000 15000 40000 -> 0 0 64 128 192`) read-only with OTA drift checking.
- **Bundled Xposed companion module (`Ace 6T Dual-Sensor ALS`, `io.github.intertiexd.ace6tdualsensorals`):** Auto-installed via stdin-streamed `pm install -r -S` when an Xposed framework (LSPosed or equivalent) is present (opt-out via `no_companion_apk`; installs once per `versionCode`; detached post-boot `uninstall.sh` cleanup). Non-invasively hooks `AutomaticBrightnessController` (`android` scope) to fuse rear `stk37600` (`type=33171055`) with front ALS using a `50 lux` dark-room floor, `1,500–5,000 lux` outdoor blend ramp, median-of-3 spike filter, monotonic timestamps, and `ace6t.brightness_fix.active` module-enable handshake.
- **Packaging & hygiene:** Enforced true read-only bind-mounts (`mount -o remount,bind,ro`) and added reproducible `package.sh`.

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
