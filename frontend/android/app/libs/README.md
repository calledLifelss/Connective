# Native libraries for the Android prototype.
#
# These AARs are build artifacts, intentionally NOT committed:
#
# - libs/combined.aar — ONE gomobile bind containing both the
#   Connective Go mobile engine (backend/mobile → connective.mobile)
#   and the sing-box data plane (experimental/libbox →
#   connective.libbox, same upstream version the desktop drives as an
#   external binary; see docs/ANDROID_PROTOTYPE.md). A single bind is
#   required: two separately-bound AARs each embed their own Go
#   runtime/go.Seq bridge and crash the process (see
#   scripts/build-android-libs.sh).
#
# Build them with (needs Android SDK + NDK + Go + gomobile):
#
#   ./scripts/build-android-libs.sh
#
# The Gradle build references them via files("libs/*.aar"); without
# them `flutter build apk` fails loudly at dependency resolution —
# never with a fake or stubbed core.
