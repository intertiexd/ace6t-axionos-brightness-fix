#!/system/bin/sh
MODDIR=${0%/*}
SRC="$MODDIR/vendor/etc/displayconfig/display_id_4630946700822127507.xml"
DST="/vendor/etc/displayconfig/display_id_4630946700822127507.xml"
TMP="/dev/.ace6t_display_id_4630946700822127507.xml"

[ -f "$SRC" ] && [ -f "$DST" ] || exit 0

# Copy to tmpfs so bind-mount is decoupled from /data/adb/modules
cp -f "$SRC" "$TMP" || exit 0
chmod 0644 "$TMP"
chown 0:0 "$TMP"
CTX=$(ls -Z "$DST" 2>/dev/null | awk '{print $1}')
if [ -n "$CTX" ] && [ "$CTX" != "?" ]; then
    chcon "$CTX" "$TMP" 2>/dev/null
else
    chcon u:object_r:vendor_configs_file:s0 "$TMP" 2>/dev/null
fi

umount "$DST" 2>/dev/null
mount -o bind,ro "$TMP" "$DST"
