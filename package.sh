#!/usr/bin/env bash
#
# Builds the companion APK and packages the Magisk/KernelSU module zip.
#
# Usage: KS_PASS=... ./package.sh
# Optional: OUT_ZIP=/path/to/module.zip ./package.sh

set -euo pipefail

cd "$(dirname "$0")"

if [ ! -f module.prop ]; then
    echo "ERROR: module.prop not found" >&2
    exit 1
fi

VERSION="$(sed -n 's/^version=v\{0,1\}\([^[:space:]]*\).*/\1/p' module.prop | head -n 1)"
if [ -z "$VERSION" ]; then
    echo "ERROR: could not read version from module.prop" >&2
    exit 1
fi

if [ -z "${KS_PASS:-}" ]; then
    echo "ERROR: KS_PASS environment variable is required to sign the companion APK" >&2
    exit 1
fi

echo "==> version  : $VERSION"
echo "==> building companion APK"
( cd dual-sensor-apk && ./build.sh )

APK_SRC="dual-sensor-apk/dist/Ace6T-Dual-Sensor-ALS-v${VERSION}.apk"
if [ ! -f "$APK_SRC" ]; then
    APK_SRC="$(ls -1t dual-sensor-apk/dist/Ace6T-Dual-Sensor-ALS-v*.apk 2>/dev/null | head -n 1 || true)"
fi
if [ -z "$APK_SRC" ] || [ ! -f "$APK_SRC" ]; then
    echo "ERROR: built companion APK not found under dual-sensor-apk/dist" >&2
    exit 1
fi

mkdir -p apk
cp -f "$APK_SRC" apk/Ace6T-Dual-Sensor-ALS.apk
echo "==> apk      : apk/Ace6T-Dual-Sensor-ALS.apk"

OUT_DIR="../../modules"
mkdir -p "$OUT_DIR"
OUT_ZIP="${OUT_ZIP:-$OUT_DIR/Ace6T-Brightness-Fix-v${VERSION}.zip}"

mkdir -p "$(dirname "$OUT_ZIP")"
rm -f "$OUT_ZIP"

INCLUDE=(META-INF module.prop customize.sh post-fs-data.sh service.sh uninstall.sh vendor apk)
for entry in "${INCLUDE[@]}"; do
    if [ ! -e "$entry" ]; then
        echo "ERROR: required module entry missing: $entry" >&2
        exit 1
    fi
done

# -X strips extra file attributes (uid/gid, extended timestamps)
zip -r -X -q "$OUT_ZIP" "${INCLUDE[@]}" -x '*.DS_Store' '*/.DS_Store' '__MACOSX/*'

echo "==> verifying zip"
unzip -t -q "$OUT_ZIP" >/dev/null || { echo "ERROR: unzip -t failed for $OUT_ZIP" >&2; exit 1; }

SIZE="$(wc -c < "$OUT_ZIP" | tr -d ' ')"
SHA="$(shasum -a 256 "$OUT_ZIP" | awk '{print $1}')"
echo "==> output   : $OUT_ZIP"
echo "==> size     : $SIZE bytes"
echo "==> sha256   : $SHA"
