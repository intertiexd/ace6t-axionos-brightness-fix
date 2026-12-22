#!/system/bin/sh
MODDIR=${0%/*}
SRC="$MODDIR/vendor/etc/displayconfig/display_id_4630946700822127507.xml"
DST="/vendor/etc/displayconfig/display_id_4630946700822127507.xml"
TMP="/dev/.ace6t_display_id_4630946700822127507.xml"
LOG="/dev/.ace6t_brightness_fix.log"
BASE_STOCK_SHA="bead69c263a6ee888e69d2590178de3d498fbe705a08b5932b4b53bf859e3187"

log() { printf '%s\n' "$*" >> "$LOG"; }

: > "$LOG"
log "=== ace6t_brightness_fix v1.3.0 post-fs-data ==="

if [ ! -f "$SRC" ]; then
    log "ERROR: payload missing at $SRC"
    exit 0
fi

# Drop any existing bind-mount on $DST (left by a manual re-run of this script or
# by another module) so we inspect the real, underlying stock /vendor file.
umount "$DST" 2>/dev/null

if [ ! -f "$DST" ]; then
    log "SKIP: $DST not present on this ROM"
    exit 0
fi

LIVE_SHA=$(sha256sum "$DST" 2>/dev/null | awk '{print $1}')
if [ -n "$LIVE_SHA" ] && [ "$LIVE_SHA" != "$BASE_STOCK_SHA" ]; then
    log "WARN: Stock XML SHA-256 drifted ($LIVE_SHA != $BASE_STOCK_SHA) — ROM OTA may have updated display config; applying module anyway (consider rebasing)"
elif [ -n "$LIVE_SHA" ]; then
    log "OK: Stock XML SHA-256 matches baseline ($LIVE_SHA)"
else
    log "INFO: sha256sum unavailable; skipping OTA drift check"
fi

# Copy to tmpfs so the bind-mount is decoupled from /data/adb/modules
if ! cp -f "$SRC" "$TMP"; then
    log "ERROR: cp $SRC -> $TMP failed"
    exit 0
fi
chmod 0644 "$TMP"
chown 0:0 "$TMP"

CTX=$(ls -Z "$DST" 2>/dev/null | awk '{print $1}')
if [ -z "$CTX" ] || [ "$CTX" = "?" ]; then
    CTX="u:object_r:vendor_configs_file:s0"
fi
chcon "$CTX" "$TMP" 2>/dev/null

if mount -o bind,ro "$TMP" "$DST"; then
    log "OK: Mounted $TMP -> $DST (ctx=$CTX)"
else
    log "ERROR: mount -o bind,ro failed for $DST"
    exit 0
fi
