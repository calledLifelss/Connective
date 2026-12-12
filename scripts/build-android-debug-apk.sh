#!/bin/sh
# One-shot build of the Connective Android DEBUG prototype APK.
#
# Designed to run on the build machine OR inside a container that
# provides Flutter + Android SDK + NDK + JDK 17, e.g.:
#
#   podman run --rm -v "$PWD:/work" -w /work \
#     -e FLUTTER_ROOT=/opt/flutter -e ANDROID_HOME=/opt/android-sdk \
#     ghcr.io/cirruslabs/flutter:stable \
#     sh scripts/build-android-debug-apk.sh
#
# Required env (or matching defaults below):
#   FLUTTER_ROOT  - Flutter SDK root (provides flutter, dart)
#   ANDROID_HOME  - Android SDK root (platform 34, build-tools, NDK)
#   ANDROID_NDK_HOME - NDK root ( else $ANDROID_HOME/ndk/<ver> auto-pick )
#
# Produces: frontend/build/app/outputs/flutter-apk/app-debug.apk
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

: "${FLUTTER_ROOT:?set FLUTTER_ROOT to the Flutter SDK root}"
: "${ANDROID_HOME:=${ANDROID_SDK_ROOT:?set ANDROID_HOME or ANDROID_SDK_ROOT}}"
export PATH="$FLUTTER_ROOT/bin:$PATH"

if [ -z "${ANDROID_NDK_HOME:-}" ]; then
  # Auto-pick the newest installed NDK.
  CANDIDATE="$(ls -d "$ANDROID_HOME"/ndk/* 2>/dev/null | sort -V | tail -1 || true)"
  if [ -n "$CANDIDATE" ]; then
    export ANDROID_NDK_HOME="$CANDIDATE"
  fi
fi
: "${ANDROID_NDK_HOME:?set ANDROID_NDK_HOME (no NDK found under $ANDROID_HOME/ndk)}"

echo "== versions =="
flutter --version
java -version 2>&1 | head -2
go version
gomobile version 2>/dev/null || echo "(gomobile via go run)"

echo "== 0. build identification =="
sh "$ROOT/scripts/gen-android-debug-meta.sh"

echo "== 1. native libs (libbox.aar + engine.aar) =="
sh "$ROOT/scripts/build-android-libs.sh"

echo "== 2. backend checks =="
cd "$ROOT/backend"
go build ./...
go vet ./...
go test ./...

echo "== 3. flutter checks =="
cd "$ROOT/frontend"
flutter pub get
# Info-level lints are pre-existing and acceptable; only errors and
# warnings gate the build (same policy as CI: --no-fatal-infos keeps
# warnings fatal).
flutter analyze --no-fatal-infos

# Live-lab tests (tagged "lab") boot a real daemon + sing-box and
# assert host routing; they need a clean host (no active VPN/TUN — a
# dev machine running the desktop app fails them) and prebuilt lab
# binaries. They are desktop integration coverage, not Android
# prototype gates: run them via plain `flutter test` on a clean host.
flutter test --exclude-tags=lab

# Desktop-only transitive plugin (tray_manager -> nativeapi ->
# cnativeapi) ships a broken Android native build (CMakeLists missing).
# It is unused on Android, so drop it from the *generated, gitignored*
# native plugin list. Dart packages stay resolved; only the Android
# native module is skipped. MUST run after the last `pub get` and the
# build MUST use --no-pub so flutter does not regenerate the file.
python3 - "$ROOT/frontend/.flutter-plugins-dependencies" <<'EOF'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["plugins"]["android"] = [
    x for x in d["plugins"]["android"] if x["name"] != "cnativeapi"
]
open(p, "w").write(json.dumps(d, indent=2))
print("android native plugins:",
      [x["name"] for x in d["plugins"]["android"]])
EOF

echo "== 4. debug APK (arm64; --no-pub preserves the plugin strip) =="
flutter build apk --debug --no-pub --target-platform android-arm64
APK="$ROOT/frontend/build/app/outputs/flutter-apk/app-debug.apk"
ls -la "$APK"

echo "== 5. APK verification =="
# Assertions, not eyeballing: capture first, grep -q gate, display
# after. (The old pipeline printed through `head`, whose exit code
# masked every failure — a broken APK "verified" green.)
# Multiple build-tools versions may be installed; pick one explicitly
# so the glob never expands into several tool paths as arguments.
BT="$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)"
BADGING="$("$BT/aapt" dump badging "$APK")"
echo "$BADGING" | grep -E "^package: name='com\.connective\.app'" >/dev/null \
  || { echo "VERIFICATION FAILED: APK package is not com.connective.app" >&2; exit 1; }
echo "$BADGING" | grep -q "application-debuggable" \
  || { echo "VERIFICATION FAILED: debug APK is not debuggable (wrong build type?)" >&2; exit 1; }
printf '%s\n' "$BADGING" | head -8
echo "--- native libs ---"
LIBS_LIST="$(unzip -l "$APK" | grep -E "lib/(arm64-v8a|x86_64)/.*\.so" || true)"
[ -n "$LIBS_LIST" ] \
  || { echo "VERIFICATION FAILED: no native .so libraries in APK" >&2; exit 1; }
printf '%s\n' "$LIBS_LIST" | head -20
echo "--- signature ---"
CERT_OUT="$("$BT/apksigner" verify --print-certs "$APK" 2>&1)" \
  || { echo "VERIFICATION FAILED: apksigner verify failed: $CERT_OUT" >&2; exit 1; }
printf '%s\n' "$CERT_OUT" | grep -qi "signer" \
  || { echo "VERIFICATION FAILED: no signer certificate reported" >&2; exit 1; }
printf '%s\n' "$CERT_OUT" | head -4

echo "BUILD OK: $APK"
