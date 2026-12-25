#!/system/bin/sh
# ace6t_brightness_fix v2.1.0 -- post-fs-data stage
# Runs before system_server starts: bind-mounts the patched XML payloads
# from the module directory over their /vendor counterparts (read-only).

MODDIR=${0%/*}
LOG="/dev/.ace6t_brightness_fix.log"

log() { printf '%s\n' "$*" >> "$LOG"; }

: > "$LOG"; log "=== ace6t_brightness_fix v2.1.0 post-fs-data ==="

READY=ace6t.brightness_fix.ready
LEGACY=ace6t.brightness_fix.active
clear_flags() {
    failed=0
    for key in "$READY" "$LEGACY"; do
        if [ -n "$(getprop "$key")" ]; then
            resetprop --delete "$key" || failed=1
            [ -z "$(getprop "$key")" ] || failed=1
        fi
    done
    [ "$failed" = 0 ]
}
publish() {
    resetprop -n "$1" "$2" && [ "$(getprop "$1")" = "$2" ]
}
clear_flags || { log "ERROR: cannot clear previous readiness"; exit 1; }

# Reject ambiguous stacks. A previous bind must match both the recorded mount
# ID and the staging inode before this invocation may remove it.
mount_id() {
    awk -v p="$DST" '$5==p {id=$1; n++} END {if(n>1) exit 1; print id}' /proc/self/mountinfo
}
remove_own() {
    current=$(mount_id) && [ -n "$current" ] && [ "$current" = "$1" ] &&
        [ "$TMP" -ef "$DST" ] && umount "$DST" &&
        current=$(mount_id) && [ -z "$current" ]
}
bind_mount_xml() {
    SRC=$1 DST=$2 TMP=$3 NAME=$4
    previous=$(mount_id) || return 1
    if [ -n "$previous" ]; then
        [ -s "$TMP.id" ] && remove_own "$(cat "$TMP.id")" || {
            log "ERROR: [$NAME] leaving unknown mount untouched"
            return 1
        }
    fi
    [ -f "$SRC" ] && [ -f "$DST" ] && [ ! -L "$DST" ] || return 1
    CTX=$(ls -Zd "$DST") || return 1
    CTX=${CTX%% *}
    case "$CTX" in u:object_r:*:s0) ;; *) return 1;; esac
    cp -f "$SRC" "$TMP" && chmod 0644 "$TMP" && chown 0:0 "$TMP" &&
        chcon "$CTX" "$TMP" && mount -o bind "$TMP" "$DST" || return 1
    id=$(mount_id) && [ -n "$id" ] || { log "ERROR: unresolved mount $DST"; return 1; }
    if mount -o remount,bind,ro "$DST" &&
        awk -v id="$id" '$1==id && $6 ~ /^ro(,|$)/ {ok=1} END {exit !ok}' /proc/self/mountinfo &&
        [ "$TMP" -ef "$DST" ] && actual=$(ls -Zd "$DST") &&
        [ "${actual%% *}" = "$CTX" ] && echo "$id" > "$TMP.id"; then
        log "OK: [$NAME] verified read-only $DST"
        return 0
    fi
    remove_own "$id" || log "CRITICAL: incomplete rollback $DST"
    return 1
}

bind_mount_xml \
    "$MODDIR/vendor/etc/displayconfig/display_id_4630946700822127507.xml" \
    "/vendor/etc/displayconfig/display_id_4630946700822127507.xml" \
    "/dev/.ace6t_display_id_4630946700822127507.xml" \
    "display_config" || { log "ERROR: display not ready"; exit 1; }

bind_mount_xml \
    "$MODDIR/vendor/etc/ltm_config_AA607_P_7_A0020_dsc_cmd_mode_panel.xml" \
    "/vendor/etc/ltm_config_AA607_P_7_A0020_dsc_cmd_mode_panel.xml" \
    "/dev/.ace6t_ltm_config_AA607_P_7_A0020_dsc_cmd_mode_panel.xml" \
    "ltm_config" || log "DEGRADED: LTM unavailable"

# Keep the old flag only for compatible v2 APKs. New hooks require verified readiness.
if ! publish "$READY" 1 || ! publish "$LEGACY" 200; then
    clear_flags || log "CRITICAL: readiness cleanup failed"
    log "ERROR: property publication failed"
    exit 1
fi
log "Display ready"
