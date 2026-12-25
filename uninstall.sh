#!/system/bin/sh
# Snapshot this installation's ownership before the module directory disappears.
STATE=/data/adb/ace6t_brightness_fix
[ -d "$STATE" ] || exit 0
umask 077
ticket="$STATE/removing.$$"
rm -f "$STATE/provided"
[ -s "$STATE/owner" ] && mv "$STATE/owner" "$ticket" || exit 0
# Pass the helper text directly because the module may be gone when pm starts.
HELPER='
ticket=$1
state=${ticket%/*}
pkg=io.github.intertiexd.ace6tdualsensorals
live=/data/adb/modules/ace6t_brightness_fix
trap "rm -f \"$ticket\"" EXIT
i=0
while [ "$i" -lt 90 ]; do
    if [ "$(getprop sys.boot_completed)" = 1 ] && pm path android >/dev/null; then
        location=$(pm path "$pkg") || exit 0
        case "$location" in package:/*) ;; *) exit 0;; esac
        path=${location#package:}
        [ -f "$path" ] || exit 0
        installed=$(dumpsys package "$pkg" | grep "firstInstallTime=") || exit 0
        actual=$(echo "$installed"; sha256sum "$path") || exit 0
        [ "$actual" = "$(cat "$ticket")" ] || exit 0
        [ ! -e "$live" ] && [ ! -e /data/adb/modules_update/ace6t_brightness_fix ] &&
            [ ! -e "$state/owner" ] && [ ! -e "$state/provided" ] || exit 0
        pm uninstall "$pkg"
        exit
    fi
    i=$((i+1))
    sleep 2
done
'
(
    if command -v setsid >/dev/null 2>&1; then
        setsid sh -c "$HELPER" sh "$ticket" &
    else
        sh -c "$HELPER" sh "$ticket" &
    fi
) </dev/null >/dev/null 2>&1
