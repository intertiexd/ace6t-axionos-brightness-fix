#!/system/bin/sh
# ace6t_brightness_fix v2.0.0 -- uninstall stage
# Removes the bundled companion APK if it is still installed.
#
# Magisk/KernelSU run this script during early post-fs-data, long before `pm`
# (and system_server) exist. So detach a background helper that waits for a
# fully booted system and then uninstalls the package.

PKG="io.github.intertiexd.ace6tdualsensorals"

HELPER='
PKG="$1"
i=0
while [ "$i" -lt 90 ]; do
    if [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ] && pm path android >/dev/null 2>&1; then
        pm path "$PKG" >/dev/null 2>&1 && pm uninstall "$PKG" >/dev/null 2>&1 || true
        exit 0
    fi
    i=$((i + 1))
    sleep 2
done
exit 0
'

(
    if command -v setsid >/dev/null 2>&1; then
        setsid sh -c "$HELPER" sh "$PKG" </dev/null >/dev/null 2>&1 &
    else
        sh -c "$HELPER" sh "$PKG" </dev/null >/dev/null 2>&1 &
    fi
) </dev/null >/dev/null 2>&1 &
