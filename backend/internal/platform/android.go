// Android storage and platform constraints.
//
// This file is portable (no build tag) so desktop builds and plain
// `go test` keep covering it. Runtime Android detection lives in
// platform.IsAndroid (runtime.GOOS == "android").
//
// Android rules enforced by convention and referenced from the mobile
// engine (mobile) and docs/ANDROID_PROTOTYPE.md:
//
//   - No unix-socket IPC: the Flutter UI talks to the Kotlin layer via
//     MethodChannel/EventChannel; Kotlin drives the Go mobile engine
//     in-process (gomobile/JNI), never over a socket.
//   - No sibling-executable discovery, no os/exec core supervision, no
//     pkexec/UAC helper, no firewall/nftables, no /etc/resolv.conf or
//     netsh DNS handling, no auto_route TUN creation. Android's
//     VpnService owns the TUN file descriptor; sing-box consumes it
//     through the libbox Android integration.
//   - Persistence root is injected: Kotlin passes
//     Context.getFilesDir() to MobileEngine.Open(dataDir). There is no
//     ~/.local/share and no %LOCALAPPDATA% on Android.
package platform

// AndroidMinSDK is the minimum Android API level Connective targets
// (Android 8.0, API 26). Kept as a constant so the Gradle config
// (frontend/android/app/build.gradle) and Go code agree.
const AndroidMinSDK = 26

// AndroidDataDir documents the only supported persistence root source
// on Android: the app-private files directory supplied by the Kotlin
// layer. It returns dir unchanged so call sites stay explicit; empty
// means "not provided" and the mobile engine must fail loudly rather
// than fall back to a desktop path.
func AndroidDataDir(dir string) string { return dir }
