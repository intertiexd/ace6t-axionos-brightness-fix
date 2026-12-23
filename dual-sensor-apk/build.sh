#!/usr/bin/env bash
#
# Ace 6T Dual-Sensor ALS - zero-Gradle build script for the LSPosed/Vector companion module.
#
# Requirements: JDK 17 (javac/keytool), Android SDK build-tools (d8/aapt2/zipalign/apksigner),
#               platforms/android-34+ (android.jar).
# Usage: KS_PASS=... ./build.sh

set -euo pipefail

cd "$(dirname "$0")"

PROJECT_NAME="Ace6T-Dual-Sensor-ALS"
MODULE_PKG="io.github.intertiexd.ace6tdualsensorals"
KS_ALIAS="ace6tdualsensorals"

# ---------------------------------------------------------------------------
# Version: single-sourced from AndroidManifest.xml (android:versionName)
# ---------------------------------------------------------------------------
MANIFEST="AndroidManifest.xml"
if [ ! -f "$MANIFEST" ]; then
  echo "ERROR: manifest not found: $MANIFEST" >&2
  exit 1
fi

VERSION="$(sed -n 's/.*android:versionName="\([^"]*\)".*/\1/p' "$MANIFEST" | head -n 1)"
if [ -z "$VERSION" ]; then
  # Fallback for manifests where the attribute spans a line break.
  VERSION="$(python3 - "$MANIFEST" <<'PYEOF' 2>/dev/null || true
import re, sys
data = open(sys.argv[1], encoding="utf-8").read()
m = re.search(r'android:versionName\s*=\s*"([^"]*)"', data)
print(m.group(1) if m else "")
PYEOF
)"
fi
if [ -z "$VERSION" ]; then
  echo "ERROR: could not determine version: android:versionName is missing or empty in $MANIFEST" >&2
  exit 1
fi

# Signing password must be supplied by the caller; there is no hardcoded default.
if [ -z "${KS_PASS:-}" ]; then
  echo "ERROR: KS_PASS environment variable is required" >&2
  exit 1
fi
KEY_PASS="${KEY_PASS:-$KS_PASS}"

# ---------------------------------------------------------------------------
# JDK 17 auto-detection (only when JAVA_HOME is unset)
# ---------------------------------------------------------------------------
if [ -z "${JAVA_HOME:-}" ]; then
  if detected="$(/usr/libexec/java_home -v 17 2>/dev/null)" && [ -x "$detected/bin/javac" ]; then
    JAVA_HOME="$detected"
  else
    for candidate in "$HOME"/Library/Android/jdk17/*/Contents/Home; do
      if [ -x "$candidate/bin/javac" ]; then
        JAVA_HOME="$candidate"
        break
      fi
    done
    if [ -z "${JAVA_HOME:-}" ] \
        && [ -x /opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home/bin/javac ]; then
      JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
    fi
  fi
  if [ -z "${JAVA_HOME:-}" ]; then
    echo "ERROR: JDK 17 not found. Set JAVA_HOME to a JDK 17 installation." >&2
    echo "       Tried: /usr/libexec/java_home -v 17, $HOME/Library/Android/jdk17/*/Contents/Home, /opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home" >&2
    exit 1
  fi
fi

ANDROID_SDK="${ANDROID_SDK:-$HOME/Library/Android/sdk}"

export JAVA_HOME
export PATH="$JAVA_HOME/bin:$PATH"

if [ ! -x "$JAVA_HOME/bin/javac" ]; then
  echo "ERROR: javac not found under JAVA_HOME=$JAVA_HOME" >&2
  exit 1
fi

if [ ! -d "$ANDROID_SDK/build-tools" ] || [ ! -d "$ANDROID_SDK/platforms" ]; then
  echo "ERROR: ANDROID_SDK=$ANDROID_SDK does not look like an Android SDK" >&2
  exit 1
fi

BUILD_TOOLS="$ANDROID_SDK/build-tools/$(ls "$ANDROID_SDK/build-tools" | sort -V | tail -n 1)"
PLATFORM_DIR="$ANDROID_SDK/platforms/$(ls "$ANDROID_SDK/platforms" | sort -V | tail -n 1)"
ANDROID_JAR="$PLATFORM_DIR/android.jar"

D8="$BUILD_TOOLS/d8"
AAPT2="$BUILD_TOOLS/aapt2"
ZIPALIGN="$BUILD_TOOLS/zipalign"
APKSIGNER="$BUILD_TOOLS/apksigner"

for tool in "$D8" "$AAPT2" "$ZIPALIGN" "$APKSIGNER"; do
  if [ ! -x "$tool" ]; then
    echo "ERROR: missing build-tool: $tool" >&2
    exit 1
  fi
done

if [ ! -f "$ANDROID_JAR" ]; then
  echo "ERROR: missing android.jar: $ANDROID_JAR" >&2
  exit 1
fi

echo "==> JAVA_HOME     : $JAVA_HOME"
echo "==> build-tools   : $BUILD_TOOLS"
echo "==> android.jar   : $ANDROID_JAR"
echo "==> module        : $MODULE_PKG v$VERSION"
echo "==> output        : dist/${PROJECT_NAME}-v${VERSION}.apk"

rm -rf build/stubs-classes build/app-classes build/dex
mkdir -p build/stubs-classes build/app-classes build/dex dist
rm -f build/res.zip build/unsigned.apk build/aligned.apk

# ---------------------------------------------------------------------------
# Step 1: compile the compile-only Xposed stubs
# ---------------------------------------------------------------------------
echo "==> [1/7] compiling stubs"
find stubs -name '*.java' > build/stubs-sources.txt
"$JAVA_HOME/bin/javac" --release 11 -nowarn -d build/stubs-classes @build/stubs-sources.txt

# ---------------------------------------------------------------------------
# Step 2: compile the module sources against android.jar + stubs
# ---------------------------------------------------------------------------
echo "==> [2/7] compiling module sources"
find src -name '*.java' > build/app-sources.txt
"$JAVA_HOME/bin/javac" --release 11 -nowarn \
  -cp "$ANDROID_JAR:build/stubs-classes" \
  -d build/app-classes @build/app-sources.txt

# ---------------------------------------------------------------------------
# Step 3: dex ONLY the module classes (stubs must never end up in classes.dex)
# ---------------------------------------------------------------------------
echo "==> [3/7] dexing (stubs excluded)"
find build/app-classes -name '*.class' > build/dex-classes.txt
if [ ! -s build/dex-classes.txt ]; then
  echo "ERROR: no compiled classes found in build/app-classes" >&2
  exit 1
fi
"$D8" --min-api 34 --lib "$ANDROID_JAR" --classpath build/stubs-classes \
  --output build/dex $(cat build/dex-classes.txt)

if [ ! -f build/dex/classes.dex ]; then
  echo "ERROR: d8 did not produce build/dex/classes.dex" >&2
  exit 1
fi

# ---------------------------------------------------------------------------
# Step 4: compile + link resources / manifest / assets
# ---------------------------------------------------------------------------
echo "==> [4/7] aapt2 compile + link"
"$AAPT2" compile --dir res -o build/res.zip
"$AAPT2" link \
  -I "$ANDROID_JAR" \
  --manifest AndroidManifest.xml \
  -A assets \
  -o build/unsigned.apk \
  build/res.zip

# ---------------------------------------------------------------------------
# Step 5: add classes.dex to the APK
# ---------------------------------------------------------------------------
echo "==> [5/7] adding classes.dex"
if command -v zip >/dev/null 2>&1; then
  (cd build/dex && zip -q -0 -j ../unsigned.apk classes.dex)
else
  python3 - <<'PY'
import zipfile
with zipfile.ZipFile("build/unsigned.apk", "a", zipfile.ZIP_DEFLATED) as z:
    z.write("build/dex/classes.dex", "classes.dex")
PY
fi

# ---------------------------------------------------------------------------
# Step 6: align
# ---------------------------------------------------------------------------
echo "==> [6/7] zipalign"
"$ZIPALIGN" -f 4 build/unsigned.apk build/aligned.apk

# ---------------------------------------------------------------------------
# Step 7: sign + verify
# ---------------------------------------------------------------------------
echo "==> [7/7] sign + verify"
if [ ! -f keystore.jks ]; then
  echo "    generating keystore.jks"
  "$JAVA_HOME/bin/keytool" -genkeypair -v \
    -keystore keystore.jks \
    -alias "$KS_ALIAS" \
    -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass "$KS_PASS" -keypass "$KEY_PASS" \
    -dname "CN=intertiexd, OU=AxionOS, O=intertiexd, C=US" >/dev/null
fi

OUT="dist/${PROJECT_NAME}-v${VERSION}.apk"
"$APKSIGNER" sign \
  --ks keystore.jks \
  --ks-key-alias "$KS_ALIAS" \
  --ks-pass "pass:$KS_PASS" \
  --key-pass "pass:$KEY_PASS" \
  --min-sdk-version 34 \
  --v4-signing-enabled false \
  --out "$OUT" \
  build/aligned.apk

# v4 signing (.apk.idsig) is disabled above; make sure no stale sidecar is left behind.
rm -f "${OUT}.idsig"

"$APKSIGNER" verify --verbose "$OUT"

# Publish a stable-named copy next to the flashable module zip folder.
mkdir -p ../apk && cp -f "$OUT" "../apk/${PROJECT_NAME}.apk"

echo ""
echo "==> BUILD OK: $OUT"
echo "==> COPIED  : ../apk/${PROJECT_NAME}.apk"
"$BUILD_TOOLS/aapt2" dump badging "$OUT" | head -n 3 || true
