#!/bin/sh
# Collects Android diagnostics into one report folder:
#
#   android-report/
#   |-- connective-session.log   (rolling session copy, newest session tail)
#   |-- logcat.txt              (device logcat, Connective + system VPN lines)
#   |-- device-info.txt         (model, android version, ABI, package info)
#   |-- build-info.txt          (debug.info from the running app)
#   +-- README.txt              (how the report was produced)
#
# Usage:
#   1. On the phone: use the app (connect, generate traffic, disconnect).
#   2. On this machine (phone connected via adb, app installed):
#        ./scripts/collect-android-debug.sh [output-dir]
#   3. Send the resulting folder back for analysis.
#
# Requirements: adb on PATH, device authorized, app installed
# (package com.connective.app). No root needed: `run-as` reads the
# app-private debug files for debuggable builds.
set -eu

PKG="${PKG:-com.connective.app}"
OUT="${1:-android-report}"
ADB="${ADB:-adb}"

die() { echo "ERROR: $*" >&2; exit 1; }
command -v "$ADB" >/dev/null 2>&1 || die "adb not found on PATH"

# PKG is interpolated into device shell commands: pin its charset.
case "$PKG" in
  *[!A-Za-z0-9._]*|'') die "invalid package name: $PKG" ;;
esac

# OUT is recursively deleted below: refuse anything that is not a
# dedicated report directory (never /, ., .., $HOME, or a pre-existing
# non-empty directory we did not create).
case "$OUT" in
  ""|"/"|"."|".."|"$HOME") die "refusing unsafe output dir: $OUT" ;;
esac
if [ -e "$OUT" ] && [ ! -f "$OUT/.connective-android-report" ] && [ -n "$(ls -A "$OUT" 2>/dev/null)" ]; then
  die "output dir exists and is not a previous report (no marker): $OUT"
fi

"$ADB" start-server >/dev/null 2>&1 || true
"$ADB" wait-for-device
echo "device: $("$ADB" shell getprop ro.product.model 2>/dev/null | tr -d '\r')"

rm -rf -- "$OUT"
mkdir -p "$OUT"
: > "$OUT/.connective-android-report"

# --- device info ---
{
  echo "model=$("$ADB" shell getprop ro.product.model | tr -d '\r')"
  echo "manufacturer=$("$ADB" shell getprop ro.product.manufacturer | tr -d '\r')"
  echo "android_release=$("$ADB" shell getprop ro.build.version.release | tr -d '\r')"
  echo "api_level=$("$ADB" shell getprop ro.build.version.sdk | tr -d '\r')"
  echo "abi=$("$ADB" shell getprop ro.product.cpu.abi | tr -d '\r')"
  echo "abis=$("$ADB" shell getprop ro.product.cpu.abilist | tr -d '\r')"
  echo "--- package ---"
  "$ADB" shell dumpsys package "$PKG" 2>/dev/null | grep -E "versionName|versionCode|lastUpdateTime|firstInstallTime|installerPackageName" | head -8 || echo "package-info-unavailable"
  echo "--- vpn state ---"
  "$ADB" shell dumpsys connectivity 2>/dev/null | grep -i -A3 -E "vpn|tun" | head -40 || echo "connectivity-unavailable"
} > "$OUT/device-info.txt" 2>&1

# --- app debug log (app-private files, debuggable build => run-as works) ---
if "$ADB" shell "run-as $PKG ls files/debug/" >/dev/null 2>&1; then
  echo "pulling debug files..."
  rm -rf "$OUT/app-session" && mkdir -p "$OUT/app-session"
  # Pull each file individually (adb pull of a dir via run-as is unreliable).
  # Read line-wise (filenames may contain spaces) and reject anything
  # with a path separator: a device-side name must never become a
  # host-side path traversal ("../x" in the redirect target).
  "$ADB" shell "run-as $PKG ls files/debug/" | tr -d '\r' | while IFS= read -r f; do
    case "$f" in
      ""|*/*|*\\*|"."|"..") continue ;;
    esac
    # Simplest reliable route: adb exec-out run-as cat > file.
    "$ADB" exec-out "run-as $PKG cat files/debug/$f" > "$OUT/app-session/$f" 2>/dev/null || echo "FAILED: $f" >&2
  done
  # Promote the rolling copy to top level for convenience.
  cp -f "$OUT/app-session/connective-session.log" "$OUT/connective-session.log" 2>/dev/null || true
  ls -la "$OUT/app-session/" | tail -n +2 >> "$OUT/device-info.txt" 2>&1 || true
else
  echo "NOTE: run-as unavailable (app not debuggable or not installed?)" | tee "$OUT/app-session-NOTE.txt"
fi

# --- logcat (own process + VPN-relevant system tags ONLY) ---
# The old "*:V" dump captured every app's verbose logs (other apps'
# tokens, may exceed any reasonable size). Bound it: our PID via
# pidof (covers Go engine + Kotlin + Flutter + libbox lines, the
# lines analysis actually needs) plus the few system tags that
# report VPN state. Fallback when pidof is unavailable: tag-filtered.
APPPID="$("$ADB" shell pidof "$PKG" 2>/dev/null | tr -d '\r' | awk '{print $1}')"
if [ -n "$APPPID" ]; then
  "$ADB" logcat -d -v threadtime --pid="$APPPID" -t 20000 > "$OUT/logcat.txt" 2>&1 \
    || echo "logcat-unavailable" > "$OUT/logcat.txt"
  "$ADB" logcat -d -v brief -s "ConnectivityService:V" "Vpn:V" "AndroidRuntime:E" >> "$OUT/logcat.txt" 2>&1 || true
else
  "$ADB" logcat -d -v threadtime -t 20000 -s "AndroidRuntime:E" "ConnectivityService:V" "Vpn:V" > "$OUT/logcat.txt" 2>&1 \
    || echo "logcat-unavailable" > "$OUT/logcat.txt"
fi
{
  echo "--- Connective lines ---"
  grep -i -E "connective|libbox|sing-box|VpnService|TUN|tun" "$OUT/logcat.txt" | tail -200 || true
} > "$OUT/logcat-filtered.txt" 2>&1

# --- crash tombstones touching our package (best effort, needs no root for own crashes via logcat already) ---
"$ADB" shell "ls /data/tombstones/ 2>/dev/null" > "$OUT/tombstones.txt" 2>&1 || echo "tombstone-list-unavailable" > "$OUT/tombstones.txt"

cat > "$OUT/README.txt" <<EOF
Connective Android report
=========================================
Produced: $(date -u +%Y-%m-%dT%H:%M:%SZ) by scripts/collect-android-debug.sh
Package: $PKG

Contents:
- connective-session.log : rolling copy of the in-app session log
                         (Kotlin + Go + Flutter lines, redacted).
- app-session/           : every session file from files/debug/
                         (connective-session-<timestamp>.log per run).
- logcat.txt           : Connective-process logcat (own PID, bounded)
                         plus VPN-relevant system tags — NOT a full
                         device dump (other apps' logs are excluded).
- logcat-filtered.txt  : Connective/VPN/TUN-relevant tail of the above.
- device-info.txt      : model, android/API, ABI, package + VPN state.
- tombstones.txt       : crash tombstone listing (names only).
- build-info.txt       : MISSING unless filled from the in-app
                         Session Logs screen header (version/commit/API).

Privacy: session logs are redacted (uuid/password/token/secret/keys
and URL credentials masked), but may contain server hostnames, package
names and timings. Review before forwarding if that matters to you.
EOF

# build-info is best captured live; record how:
echo "(fill from the app's Session Logs header, or: adb shell dumpsys package $PKG | grep versionName)" > "$OUT/build-info.txt"

echo "report ready: $OUT/"
ls -la "$OUT/"
