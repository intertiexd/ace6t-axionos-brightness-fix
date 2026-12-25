# Shared install policy for customize.sh and service.sh. Run in a subshell.
STATE=/data/adb/ace6t_brightness_fix
LIVE=/data/adb/modules/ace6t_brightness_fix
PKG=io.github.intertiexd.ace6tdualsensorals
TARGET_VC=$(sed -n 's/^versionCode=//p' "$MODDIR/module.prop")
APK="$MODDIR/apk/Ace6T-Dual-Sensor-ALS.apk"

record() {
    printf '%s\n' "$2" > "$STATE/$1.tmp" && mv "$STATE/$1.tmp" "$STATE/$1"
}

preferences() {
    umask 077
    mkdir -p "$STATE" && chmod 0700 "$STATE" || return 1
    for dir in "$LIVE" "$MODDIR"; do
        if [ -f "$dir/no_companion_apk" ]; then
            touch "$STATE/no_companion_apk" || return 1
        fi
        if [ ! -f "$STATE/provided" ] && [ -f "$dir/.companion_installed_vc" ]; then
            record provided "$(cat "$dir/.companion_installed_vc")" || return 1
        fi
    done
}

# Require one base APK and one install timestamp. Unknown layouts stay user-owned.
identity() {
    location=$(pm path "$PKG") || return 1
    case "$location" in package:/*) ;; *) return 1;; esac
    path=${location#package:}
    [ -f "$path" ] || return 1
    installed=$(dumpsys package "$PKG" | grep 'firstInstallTime=') || return 1
    [ "$(printf '%s\n' "$installed" | wc -l)" -eq 1 ] || return 1
    printf '%s\n' "$installed"
    sha256sum "$path"
}

install_companion() {
    preferences || { log "Cannot persist preferences, skipping"; return 1; }
    [ ! -f "$STATE/no_companion_apk" ] || { log "Companion opt-out"; return 0; }
    [ -d /data/adb/lspd ] || [ -d /data/adb/modules/zygisk_vector ] ||
        [ -d /data/adb/modules/zygisk_lsposed ] || [ -d /data/adb/modules/riru_lsposed ] || return 0
    [ "$(getprop sys.boot_completed)" = 1 ] && pm path android >/dev/null 2>&1 || return 1
    [ -s "$APK" ] && [ -n "$TARGET_VC" ] || return 1
    supplied=$(cat "$STATE/provided" 2>/dev/null)
    [ "$supplied" != "$TARGET_VC" ] || { log "Already provided $TARGET_VC"; return 0; }

    packages=$(pm list packages -u "$PKG") || return 1
    owned=0
    if printf '%s\n' "$packages" | grep -Fxq "package:$PKG"; then
        current=$(dumpsys package "$PKG" | awk '/versionCode=/{sub(/.*versionCode=/,""); sub(/[^0-9].*/,""); print; exit}')
        [ -n "$current" ] || return 1
        if [ "$current" -ge "$TARGET_VC" ]; then
            record provided "$TARGET_VC"
            return
        fi
        if [ -s "$STATE/owner" ] && before=$(identity) && [ "$before" = "$(cat "$STATE/owner")" ]; then
            owned=1
        fi
        set -- -r
    else
        # A missing package after a previous install can mean intentional removal.
        [ -z "$supplied" ] || { log "Preserving manual uninstall"; return 0; }
        [ -z "$packages" ] || return 1
        owned=1
        set --
    fi
    size=$(wc -c < "$APK" | tr -d '[:space:]')
    case "$size" in ''|*[!0-9]*) return 1;; esac
    expected=$(sha256sum "$APK") || return 1
    # The installer can also be running under a root manager's file redirection.
    result=$(pm install "$@" -S "$size" < "$APK" 2>&1) || {
        rc=$?
        log "pm install failed (rc=$rc): $result"
        return "$rc"
    }
    rm -f "$STATE/owner"
    if [ "$owned" = 1 ] && after=$(identity) &&
        printf '%s\n' "$after" | grep -q "^${expected%% *} "; then
        record owner "$after" || return 1
    fi
    record provided "$TARGET_VC" || return 1
    log "Companion installed. Enable for System Framework and reboot."
}
