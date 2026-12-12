#!/bin/sh
# Assembles a minimal fake Android NDK sufficient for `gomobile bind`.
#
# Background: dl.google.com is unreachable from this build machine, so a
# real NDK cannot be fetched. gomobile only needs from an NDK:
#   1. meta/platforms.json + meta/abis.json (version/ABI validation)
#   2. toolchains/llvm/prebuilt/linux-x86_64/bin/{clang,clang++}
#      invoked as `clang --target=<triple><api>` for cgo + linking
#   3. source.properties (cosmetic version reporting)
#
# The fake clang is a wrapper around the host clang that adds
# --sysroot pointing at bionic headers (aosp-mirror, GitHub) plus the
# JDK's jni.h, and links shared objects with -nostdlib so no bionic
# stub libraries are required: undefined symbols (libc/libdl/liblog..)
# resolve on-device from the already-loaded bionic at .so load time.
#
# Layout mirrors a real NDK closely enough to also satisfy Gradle/AGP
# if ANDROID_NDK_HOME ever points here (not needed for the APK build:
# the AARs ship prebuilt .so files, AGP never invokes the NDK).
#
# Usage: FAKE_NDK=/tmp/fake-ndk BIONIC=/tmp/bionic sh scripts/make-fake-ndk.sh
set -eu
echo "== make-fake-ndk: DEV-ONLY fake NDK (host clang + bionic headers; NEVER for release builds) ==" >&2
FAKE_NDK="${FAKE_NDK:-/tmp/fake-ndk}"
# BIONIC has no silent default: pointing the wrapper at an arbitrary
# stale /tmp checkout staged mismatched headers. Name it explicitly.
: "${BIONIC:?set BIONIC to a bionic headers checkout (e.g. BIONIC=/path/to/bionic)}"
JAVA_HOME_DEFAULT="$(java -XshowSettings:properties -version 2>&1 | grep 'java.home' | awk '{print $3}' || true)"
JAVAHOME="${JAVA_HOME:-$JAVA_HOME_DEFAULT}"

[ -d "$BIONIC/libc/include" ] || { echo "bionic headers missing at $BIONIC"; exit 1; }
[ -n "$JAVAHOME" ] || { echo "JAVA_HOME unresolved"; exit 1; }
command -v clang >/dev/null 2>&1 || { echo "host clang missing"; exit 1; }

BIN="$FAKE_NDK/toolchains/llvm/prebuilt/linux-x86_64/bin"
SYSROOT="$FAKE_NDK/toolchains/llvm/prebuilt/linux-x86_64/sysroot"
mkdir -p "$BIN" "$SYSROOT/usr/include" "$FAKE_NDK/meta"

# --- sysroot headers (bionic + JDK jni) ---
cp -r "$BIONIC"/libc/include/* "$SYSROOT/usr/include/"
mkdir -p "$SYSROOT/usr/include/linux" "$SYSROOT/usr/include/asm-generic"
cp -r "$BIONIC"/libc/kernel/uapi/linux/* "$SYSROOT/usr/include/linux/" 2>/dev/null || true
# Some uapi headers (e.g. linux/compiler_types.h) live in the
# parallel kernel/android/uapi tree; merge it the same way.
if [ -d "$BIONIC/libc/kernel/android/uapi/linux" ]; then
  cp -rn "$BIONIC"/libc/kernel/android/uapi/linux/* "$SYSROOT/usr/include/linux/" 2>/dev/null || true
fi
cp -r "$BIONIC"/libc/kernel/uapi/asm-generic/* "$SYSROOT/usr/include/asm-generic/" 2>/dev/null || true
# asm/ differs per ABI (asm-arm64 vs asm-x86): one sysroot variant each.
# The clang wrapper below selects by --target.
for ABI_PAIR in "arm64:asm-arm64" "x86_64:asm-x86" "arm:asm-arm" "x86:asm-x86"; do
  ABI="${ABI_PAIR%%:*}"
  ASMDIR="${ABI_PAIR##*:}"
  VDIR="${SYSROOT}-${ABI}"
  mkdir -p "$VDIR/usr/include"
  cp -r "$SYSROOT"/usr/include/* "$VDIR/usr/include/" 2>/dev/null || true
  mkdir -p "$VDIR/usr/include/asm"
  # uapi layout nests headers one level down: asm-<arch>/asm/*.h
  cp "$BIONIC/libc/kernel/uapi/$ASMDIR"/asm/*.h "$VDIR/usr/include/asm/" 2>/dev/null || true
  # jni.h lives in the shared tree; link it into each variant.
  mkdir -p "$VDIR/jni"
  cp "$SYSROOT"/jni/* "$VDIR/jni/" 2>/dev/null || true
done
# android/log.h lives in AOSP system/logging (Apache 2.0, header kept
# verbatim with its license notice): place a genuine copy if provided
# via ANDROID_LOG_H, else the build fails loudly rather than using a
# hand-written imitation.
mkdir -p "$SYSROOT/usr/include/android"
if [ -n "${ANDROID_LOG_H:-}" ]; then
  cp "$ANDROID_LOG_H" "$SYSROOT/usr/include/android/log.h"
fi
[ -f "$SYSROOT/usr/include/android/log.h" ] || {
  echo "missing genuine android/log.h (set ANDROID_LOG_H=)"
  exit 1
}

# JDK JNI headers (bionic has none; the JDK's are platform-independent
# C). Any JDK's headers do: system devel package, Temurin, etc.
mkdir -p "$SYSROOT/jni"
JNI_H="$(find /usr/lib/jvm /tmp/jdkdev/x /tmp/jdk17 -name jni.h -path "*include*" 2>/dev/null | head -1)"
[ -n "$JNI_H" ] || { echo "jni.h not found (need a JDK devel package or Temurin)"; exit 1; }
cp "$JNI_H" "$SYSROOT/jni/"
JNI_MD="$(dirname "$JNI_H")/$(uname -m >/dev/null && echo linux)/jni_md.h"
[ -f "$JNI_MD" ] || JNI_MD="$(find "$(dirname "$JNI_H")" -name jni_md.h 2>/dev/null | head -1)"
cp "$JNI_MD" "$SYSROOT/jni/"

# --- linker for the wrapper (Fedora lld driver + backend libs) ---
LLDDIR="$FAKE_NDK/hosttools"
mkdir -p "$LLDDIR"
LLD_BIN="$(find /tmp/lld/x/usr/bin /usr/bin -maxdepth 1 -name 'ld.lld' 2>/dev/null | head -1)"
if [ -z "$LLD_BIN" ]; then
  echo "ld.lld driver not found (expected in /tmp/lld/x/usr/bin)"; exit 1
fi
ln -sf "$LLD_BIN" "$LLDDIR/ld.lld"
LLDLIB="$(dirname "$(find /tmp/lld/x2 -name 'liblldELF.so*' 2>/dev/null | head -1)")"
if [ -z "$LLDLIB" ]; then
  echo "lld backend libs not found (expected under /tmp/lld/x2)"; exit 1
fi

# --- stub system libs (fixes dlopen "cannot locate symbol") ---
# Lesson learned on-device (UnsatisfiedLinkError for `stderr`): a .so
# linked with NO DT_NEEDED entries cannot resolve even libc DATA
# symbols on Android — the loader does not fall back to global scope
# the way desktop Linux does. So keep -lc/-ldl/-lm/-llog/-landroid on
# the link line and satisfy them with minimal stub DSOs (valid empty
# ELF shared objects with the right SONAMEs). On device, DT_NEEDED
# names resolve to the real bionic libraries in /system/lib64.
export PATH="$LLDDIR:$PATH"
export LD_LIBRARY_PATH="$LLDLIB:${LD_LIBRARY_PATH:-}"
STUBBASE="$FAKE_NDK/stublibs"
mkdir -p "$STUBBASE"
: > /tmp/empty-stub.c
# NOTE: host clang directly (the wrapper does not exist yet here).
# Per-ABI stub dirs: the linker validates ELF arch when resolving -l.
for ABI_TRIPLE in "arm64:aarch64-linux-android21" "x86_64:x86_64-linux-android21"; do
  ABI="${ABI_TRIPLE%%:*}"
  TRIPLE="${ABI_TRIPLE##*:}"
  mkdir -p "$STUBBASE/$ABI"
  for _lib in c dl m pthread log android; do
    clang --target="$TRIPLE" -shared -nostdlib \
      -Wl,-soname,lib${_lib}.so \
      /tmp/empty-stub.c -o "$STUBBASE/$ABI/lib${_lib}.so"
  done
done
STUBLIBS="$STUBBASE"

# --- clang wrapper ---
cat > "$BIN/clang" <<EOF
#!/bin/sh
# Fake-NDK clang: host clang + bionic sysroot + JDK jni.h.
# Links -nostdlib (no NDK crt files needed) but KEEPS -lc/-ldl/-lm/
# -llog/-landroid so DT_NEEDED records the real system libraries;
# they resolve to $STUBLIBS stubs at link time and to bionic on
# device. Dropping them breaks dlopen on Android (no global-scope
# fallback for data symbols like stderr) — verified on hardware.
export PATH="$LLDDIR:\$PATH"
export LD_LIBRARY_PATH="$LLDLIB:\$LD_LIBRARY_PATH"
STUBLIBS="$STUBLIBS"
SYSROOT="$SYSROOT"
# Select the per-ABI sysroot variant from --target= (asm/ differs).
# (Paths below are baked at generation time from $SYSROOT.)
STUBDIR="\$STUBLIBS"
for a in "\$@"; do
  case "\$a" in
    --target=aarch64*) SYSROOT="$SYSROOT-arm64"; STUBDIR="\$STUBLIBS/arm64" ;;
    --target=x86_64*) SYSROOT="$SYSROOT-x86_64"; STUBDIR="\$STUBLIBS/x86_64" ;;
    --target=armv7*|--target=arm-*) SYSROOT="$SYSROOT-arm"; STUBDIR="\$STUBLIBS/arm64" ;;
    --target=i686*|--target=i386*) SYSROOT="$SYSROOT-x86"; STUBDIR="\$STUBLIBS/x86_64" ;;
  esac
done
ARGS="--sysroot=\$SYSROOT -I\$SYSROOT/jni"
LINK=0
for a in "\$@"; do
  case "\$a" in
    -c|-E|-S|-M|-MM) LINK=0; break;;
    -shared) LINK=1;;
  esac
done
OUT=""
for a in "\$@"; do
  OUT="\$OUT '\$a'"
done
if [ "\$LINK" = "1" ]; then
  # -nostdlib drops the driver's implicit libs AND crt files (neither
  # exists in this sysroot). Re-add the core libs explicitly so
  # DT_NEEDED records the real system libraries; anything else the
  # caller passed (-llog, -landroid, ...) resolves via -L stubs.
  OUT="\$OUT -nostdlib -L\$STUBDIR -lc -ldl -lm"
fi
# Host clang-22 treats JNIEnv** -> void** (a long-standing JNI idiom
# upstream ships against NDK clangs) as a hard error, which -Wno-error
# alone does not demote. Suppress that diagnostic specifically; other
# warnings stay visible. Debug-toolchain shim only.
OUT="\$OUT -Wno-error -Wno-incompatible-pointer-types"
eval exec clang \$ARGS \$OUT
EOF
chmod +x "$BIN/clang"
cp "$BIN/clang" "$BIN/clang++"

# llvm-strip: AGP's stripDebugSymbols task shells this (it never
# compiles anything). Host binutils strip is x86_64-only, so dispatch
# by ELF machine: Fedora's binutils-aarch64-linux-gnu for arm64,
# host strip for x86_64. Go crash traces keep working (pclntab
# survives stripping).
# AARCH64_STRIP: absolute path to an aarch64-capable `strip` binary
# (extracted from the binutils-aarch64-linux-gnu RPM).
AARCH64_STRIP="${AARCH64_STRIP:-/tmp/ba/x/usr/bin/aarch64-linux-gnu-strip}"
cat > "$BIN/llvm-strip" <<EOF
#!/bin/sh
# Pick per-input-file strip tool by ELF machine.
for a in "\$@"; do
  case "\$a" in
    -*) ;;
    *)
      if [ -f "\$a" ]; then
        M=\$(od -An -t x1 -j 18 -N 1 "\$a" 2>/dev/null | tr -d ' ')
        if [ "\$M" = "b7" ]; then
          exec "$AARCH64_STRIP" "\$@"
        fi
      fi
      ;;
  esac
done
exec strip "\$@"
EOF
chmod +x "$BIN/llvm-strip"

# --- NDK metadata gomobile validates ---
cat > "$FAKE_NDK/meta/platforms.json" <<'EOF'
{"Min": 21, "Max": 34}
EOF
cat > "$FAKE_NDK/meta/abis.json" <<'EOF'
{"armeabi-v7a": {}, "arm64-v8a": {}, "x86": {}, "x86_64": {}}
EOF
cat > "$FAKE_NDK/source.properties" <<'EOF'
Pkg.Desc = Android NDK (fake, locally assembled for gomobile bind)
Pkg.Revision = 26.1.10909125
EOF

echo "fake NDK at $FAKE_NDK"
ls "$BIN"
echo "--- smoke: compile trivial TU for both ABIs ---"
echo 'int connective_fake_ndk_probe;' > /tmp/probe.c
"$BIN/clang" --target=aarch64-linux-android21 -c /tmp/probe.c -o /tmp/probe-arm64.o && echo "arm64 compile OK"
"$BIN/clang" --target=x86_64-linux-android21 -c /tmp/probe.c -o /tmp/probe-x64.o && echo "x86_64 compile OK"
echo 'int f(void){return 0;}' > /tmp/probe2.c
"$BIN/clang" --target=aarch64-linux-android21 -shared /tmp/probe2.c -o /tmp/probe-arm64.so && file /tmp/probe-arm64.so
