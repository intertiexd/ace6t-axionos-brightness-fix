#!/usr/bin/env bash
# Build a release candidate without modifying an existing release archive.
set -euo pipefail
cd "$(dirname "$0")"
version=$(sed -n 's/^version=v//p' module.prop)
[[ -n "$version" ]]
out=${OUT_ZIP:-../../modules/Ace6T-Brightness-Fix-v$version.zip}
[[ ! -e "$out" ]] || { echo "Refusing to overwrite $out" >&2; exit 1; }
mkdir -p "$(dirname "$out")"
stage=$(mktemp -d "$(dirname "$out")/.brightness.XXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/apk"
cp -R META-INF module.prop companion.sh customize.sh post-fs-data.sh service.sh uninstall.sh vendor "$stage/"
(cd dual-sensor-apk && ./build.sh)
apk="dual-sensor-apk/dist/Ace6T-Dual-Sensor-ALS-v$version.apk"
entry=apk/Ace6T-Dual-Sensor-ALS.apk
cp "$apk" "$stage/$entry"
(cd "$stage" && zip -Xq -r candidate.zip META-INF module.prop *.sh vendor "$entry" -x '*.DS_Store')
zipfile="$stage/candidate.zip"
unzip -tq "$zipfile"
[[ "$(unzip -Z1 "$zipfile" | grep -Ei '[.]apk$')" == "$entry" ]]
unzip -p "$zipfile" "$entry" > "$stage/nested.apk"
cmp "$stage/nested.apk" "$apk"
tools="${ANDROID_SDK:-$HOME/Library/Android/sdk}/build-tools"
tools="$tools/$(ls "$tools" | sort -V | tail -n 1)"
if [[ -z "${JAVA_HOME:-}" ]]; then
  for j in "$HOME"/Library/Android/jdk17/*/Contents/Home; do
    if [[ -x "$j/bin/java" ]]; then export JAVA_HOME=$j; break; fi
  done
fi
bash dual-sensor-apk/verify-apk.sh "$stage/nested.apk" "$tools"
mv "$zipfile" "$out"
shasum -a 256 "$out"
