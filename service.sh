#!/system/bin/sh
MODDIR=${0%/*}
LOG=/dev/.ace6t_brightness_fix_service.log
log() { printf '%s\n' "$*" >> "$LOG"; }
. "$MODDIR/companion.sh" || exit 1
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

# Android cmd passes stdout/stderr to system_server over Binder. Keep both
# on a pipe while pm/dumpsys run. Only this shell may append to the log.
status=0
output=$(install_companion 2>&1) || status=$?
if [ -n "$output" ]; then
    log "$output"
fi
if [ "$status" -ne 0 ]; then
    log "Companion installation failed (rc=$status)"
fi
