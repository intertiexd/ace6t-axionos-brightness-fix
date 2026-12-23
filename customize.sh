#!/system/bin/sh
# ace6t_brightness_fix v2.0.0 -- Magisk installer customization

ui_print " "
ui_print "*********************************************"
ui_print " OnePlus Ace 6T / 15R Auto-Brightness Fix"
ui_print " Version v2.0.0 (versionCode 200)"
ui_print "*********************************************"
ui_print " "

DISPLAY_ID="/vendor/etc/displayconfig/display_id_4630946700822127507.xml"
DISPLAY_ID_PAYLOAD="$MODPATH/vendor/etc/displayconfig/display_id_4630946700822127507.xml"
LTM_PAYLOAD="$MODPATH/vendor/etc/ltm_config_AA607_P_7_A0020_dsc_cmd_mode_panel.xml"

if [ ! -f "$DISPLAY_ID" ]; then
    abort "! Unsupported device: $DISPLAY_ID not found on stock /vendor."
fi

if [ ! -f "$DISPLAY_ID_PAYLOAD" ]; then
    abort "! Corrupt module zip: missing payload $DISPLAY_ID_PAYLOAD"
fi

if [ ! -f "$LTM_PAYLOAD" ]; then
    abort "! Corrupt module zip: missing payload $LTM_PAYLOAD"
fi

ui_print "- Device and payload checks passed."

set_perm_recursive "$MODPATH" 0 0 0755 0644
chmod 0755 "$MODPATH/post-fs-data.sh" "$MODPATH/service.sh" "$MODPATH/uninstall.sh"
ui_print "- Permissions applied."

has_xposed() {
    [ -d /data/adb/lspd ] || [ -d /data/adb/modules/zygisk_vector ] || [ -d /data/adb/modules/zygisk_lsposed ] || [ -d /data/adb/modules/riru_lsposed ]
}

TARGET_VC=200
APK="$MODPATH/apk/Ace6T-Dual-Sensor-ALS.apk"
if [ -f "$APK" ]; then
    ui_print "- Bundled companion APK detected."
    if [ -f "$MODPATH/no_companion_apk" ]; then
        ui_print "- Opt-out flag present (no_companion_apk); skipping companion APK."
    elif ! has_xposed; then
        ui_print "- No LSPosed/Vector detected; skipping companion APK (Part 1 XML/LTM still active)."
    elif [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ] || ! command -v pm >/dev/null 2>&1; then
        ui_print "- Companion APK install deferred to next boot (service.sh)."
    else
        # Stream the APK through stdin so system_server never needs to read /data/adb.
        APK_SIZE=$(wc -c < "$APK" | tr -d ' ')
        if pm install -r -S "$APK_SIZE" < "$APK" >/dev/null 2>&1; then
            ui_print "- Installed companion APK: Ace 6T Dual-Sensor ALS (v2.0.0)"
            ui_print "- Enable 'Ace 6T Dual-Sensor ALS' for System Framework (android) in LSPosed/Vector, then reboot."
            printf '%s\n' "$TARGET_VC" > "$MODPATH/.companion_installed_vc"
            chmod 0644 "$MODPATH/.companion_installed_vc"
        else
            ui_print "- Companion APK install deferred to next boot (service.sh)."
        fi
    fi
fi

ui_print "- Install complete. Reboot to activate the brightness fix."
