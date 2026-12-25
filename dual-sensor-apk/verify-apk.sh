#!/usr/bin/env bash
# Usage: bash verify-apk.sh APK [build-tools directory]
set -euo pipefail
apk=$1
tools=${2:-$(dirname "$(command -v apksigner)")}
meta="$(dirname "$0")/../module.prop"
version=$(sed -n 's/^version=v//p' "$meta")
code=$(sed -n 's/^versionCode=//p' "$meta")
pkg=io.github.intertiexd.ace6tdualsensorals
expected=03c20ab234925f1772ae067a750a02e6943f9754ebeb3763b5f7132381e952ef
report=$("$tools/apksigner" verify --print-certs "$apk")
actual=$(printf '%s\n' "$report" | sed -n 's/^Signer #[0-9]* certificate SHA-256 digest: //p')
[[ "$actual" == "$expected" ]] || { echo "Unexpected signing certificate" >&2; exit 1; }
badging=$("$tools/aapt2" dump badging "$apk")
[[ "$badging" == "package: name='$pkg' versionCode='$code' versionName='$version' "* ]] ||
    { echo "APK metadata mismatch" >&2; exit 1; }
[[ "$(unzip -p "$apk" assets/xposed_init)" == "$pkg.HookInit" ]]
[[ "$(unzip -Z1 "$apk" | grep -E '[.]dex$')" == classes.dex ]]
classes=$("$tools/dexdump" "$apk" | sed -n "s/.*Class descriptor  : '//p")
[[ "$classes" == *"/HookInit;"* && "$classes" != *"Lde/robv/android/xposed/"* ]]
