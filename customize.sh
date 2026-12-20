#!/system/bin/sh
ui_print "- OnePlus Ace 6T Auto-Brightness Fix v1.1.0 (ColorOS curve)"
ui_print "- Patches DisplayDeviceConfig via post-fs-data bind-mount"
set_perm_recursive "$MODPATH" 0 0 0755 0644
chmod 0755 "$MODPATH/post-fs-data.sh"
