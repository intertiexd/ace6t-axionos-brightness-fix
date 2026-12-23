#!/system/bin/sh
# ace6t_brightness_fix v2.0.0 -- late_start service stage
# Ensures the bundled companion APK is installed / up to date after boot.

MODDIR=${0%/*}
APK="$MODDIR/apk/Ace6T-Dual-Sensor-ALS.apk"
PKG="io.github.intertiexd.ace6tdualsensorals"
TARGET_VC=200
VC_FILE="$MODDIR/.companion_installed_vc"
LOG="/dev/.ace6t_brightness_fix_service.log"

log() { printf '%s\n' "$*" >> "$LOG"; }

has_xposed() {
    [ -d /data/adb/lspd ] || [ -d /data/adb/modules/zygisk_vector ] || [ -d /data/adb/modules/zygisk_lsposed ] || [ -d /data/adb/modules/riru_lsposed ]
}

: > "$LOG"; log "=== ace6t_brightness_fix v2.0.0 service ==="

if [ -f "$MODDIR/no_companion_apk" ]; then
    log "INFO: opt-out flag no_companion_apk present, skipping companion APK"
    exit 0
fi

if ! has_xposed; then
    log "INFO: no LSPosed/Vector framework detected, skipping companion APK"
    exit 0
fi

i=0
while [ "$i" -lt 60 ]; do
    if [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ] && pm path android >/dev/null 2>&1; then
        break
    fi
    i=$((i + 1))
    sleep 2
done

if [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ]; then
    log "WARN: boot not completed after wait, aborting"
    exit 0
fi

if [ ! -f "$APK" ]; then
    log "INFO: no companion APK bundled, nothing to do"
    exit 0
fi

RECORDED_VC=$(tr -cd '0-9' 2>/dev/null < "$VC_FILE")
if [ -n "$RECORDED_VC" ] && [ "$RECORDED_VC" -ge "$TARGET_VC" ] 2>/dev/null; then
    # Already handled by an earlier boot (or intentionally uninstalled by the user).
    log "INFO: companion APK already provided (recorded versionCode=$RECORDED_VC >= $TARGET_VC), not reinstalling"
    exit 0
fi

CUR_VC=$(dumpsys package "$PKG" 2>/dev/null | awk '/versionCode=/{sub(/.*versionCode=/,""); sub(/[^0-9].*/,""); print; exit}')
if [ -n "$CUR_VC" ] && [ "$CUR_VC" -ge "$TARGET_VC" ] 2>/dev/null; then
    printf '%s\n' "$TARGET_VC" > "$VC_FILE"
    chmod 0644 "$VC_FILE" 2>/dev/null
    log "OK: $PKG already installed (versionCode=$CUR_VC >= $TARGET_VC)"
    exit 0
fi

APK_SIZE=$(wc -c < "$APK" | tr -d ' ')
log "INFO: installing $PKG (current=${CUR_VC:-none}, target=$TARGET_VC, size=$APK_SIZE)"
if pm install -r -S "$APK_SIZE" < "$APK" >> "$LOG" 2>&1; then
    printf '%s\n' "$TARGET_VC" > "$VC_FILE"
    chmod 0644 "$VC_FILE" 2>/dev/null
    log "OK: $PKG installed"
else
    log "ERROR: pm install failed for $PKG"
fi

log "=== ace6t_brightness_fix v2.0.0 service done ==="
