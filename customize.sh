#!/system/bin/sh
# ace6t_brightness_fix v2.1.0 -- Magisk installer customization

ui_print " "
ui_print "*********************************************"
ui_print " OnePlus Ace 6T / 15R Auto-Brightness Fix"
ui_print " Version v2.1.0 (versionCode 210)"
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

(
    MODDIR=$MODPATH
    log() { ui_print "- $*"; }
    . "$MODDIR/companion.sh" || exit 1
    install_companion
) || ui_print "- Companion unavailable, retrying after boot."
ui_print "- Install complete. Reboot to activate the brightness fix."
