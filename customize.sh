#!/system/bin/sh
ui_print "- OnePlus Ace 6T Auto-Brightness Fix v1.3.0 (ColorOS curve)"
ui_print "- Patches DisplayDeviceConfig via post-fs-data bind-mount"

# Guard: only install on devices/ROMs that ship the display config we patch.
[ -f /vendor/etc/displayconfig/display_id_4630946700822127507.xml ] || abort "! Panel config (display_id_4630946700822127507.xml) not found — unsupported device or ROM."

# Guard: make sure the patched payload actually shipped inside this zip.
[ -f "$MODPATH/vendor/etc/displayconfig/display_id_4630946700822127507.xml" ] || abort "! Missing patched XML payload — download the release zip, not GitHub Source code."

set_perm_recursive "$MODPATH" 0 0 0755 0644
chmod 0755 "$MODPATH/post-fs-data.sh"
