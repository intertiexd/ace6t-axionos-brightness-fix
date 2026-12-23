#!/system/bin/sh
# ace6t_brightness_fix v2.0.0 -- post-fs-data stage
# Runs before system_server starts: bind-mounts the patched XML payloads
# from the module directory over their /vendor counterparts (read-only).

MODDIR=${0%/*}
LOG="/dev/.ace6t_brightness_fix.log"

log() { printf '%s\n' "$*" >> "$LOG"; }

: > "$LOG"; log "=== ace6t_brightness_fix v2.0.0 post-fs-data ==="

# bind_mount_xml SRC DST TMP BASE_SHA NAME
# Copies SRC -> TMP (with stock selinux context) and bind-mounts it read-only onto DST.
bind_mount_xml() {
    SRC="$1"; DST="$2"; TMP="$3"; BASE_SHA="$4"; NAME="$5"

    if [ ! -f "$SRC" ]; then
        log "ERROR: [$NAME] missing payload $SRC"
        return 1
    fi

    # Drop any previous bind-mount so we always inspect the real stock file.
    umount "$DST" 2>/dev/null

    if [ ! -f "$DST" ]; then
        log "SKIP: [$NAME] $DST not present on this build"
        return 0
    fi

    LIVE_SHA=$(sha256sum "$DST" 2>/dev/null | awk '{print $1}')
    if [ -n "$LIVE_SHA" ]; then
        if [ "$LIVE_SHA" = "$BASE_SHA" ]; then
            log "OK: [$NAME] stock $DST matches expected base sha256"
        else
            log "WARN: [$NAME] stock $DST sha256=$LIVE_SHA differs from expected base $BASE_SHA"
        fi
    else
        log "INFO: [$NAME] sha256sum unavailable, skipping stock integrity check"
    fi

    if ! cp -f "$SRC" "$TMP"; then
        log "ERROR: cp $SRC -> $TMP failed"
        return 1
    fi

    chmod 0644 "$TMP"
    chown 0:0 "$TMP"

    CTX=$(ls -Z "$DST" 2>/dev/null | awk '{print $1}')
    if [ -z "$CTX" ] || [ "$CTX" = "?" ]; then
        CTX="u:object_r:vendor_configs_file:s0"
    fi
    chcon "$CTX" "$TMP" 2>/dev/null

    if mount -o bind,ro "$TMP" "$DST"; then
        # toybox ignores the ro flag on the initial bind; remount to enforce it.
        mount -o remount,bind,ro "$DST" 2>/dev/null || true
        log "OK: [$NAME] Mounted $TMP -> $DST (ctx=$CTX)"
    else
        log "ERROR: [$NAME] mount -o bind,ro failed for $DST"
        return 1
    fi
    return 0
}

bind_mount_xml \
    "$MODDIR/vendor/etc/displayconfig/display_id_4630946700822127507.xml" \
    "/vendor/etc/displayconfig/display_id_4630946700822127507.xml" \
    "/dev/.ace6t_display_id_4630946700822127507.xml" \
    "bead69c263a6ee888e69d2590178de3d498fbe705a08b5932b4b53bf859e3187" \
    "display_config"

bind_mount_xml \
    "$MODDIR/vendor/etc/ltm_config_AA607_P_7_A0020_dsc_cmd_mode_panel.xml" \
    "/vendor/etc/ltm_config_AA607_P_7_A0020_dsc_cmd_mode_panel.xml" \
    "/dev/.ace6t_ltm_config_AA607_P_7_A0020_dsc_cmd_mode_panel.xml" \
    "53f6d2319b802304e2fcd6482a575200c9350d3d28b2b2b34d4ad75abffa9a2f" \
    "ltm_config"

# Handshake flag: read by the Xposed hook so disabling the module also disables it.
if command -v resetprop >/dev/null 2>&1; then
    resetprop -n ace6t.brightness_fix.active 200
    log "OK: setprop ace6t.brightness_fix.active=200"
fi

log "=== ace6t_brightness_fix v2.0.0 post-fs-data done ==="
