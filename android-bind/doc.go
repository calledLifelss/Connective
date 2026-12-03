// Package androidbind pins the two Go packages shipped in the single
// Android AAR (see scripts/build-android-libs.sh) so `go mod tidy`
// retains both module requirements:
//
//	connective/backend/mobile (the Connective engine)
//	github.com/sagernet/sing-box/experimental/libbox (the data plane)
//
// Both are bound in ONE `gomobile bind` invocation so the APK contains
// exactly ONE Go runtime / go.Seq bridge. Two separately-bound AARs
// each embed their own runtime; the second library loaded hijacks the
// shared go.Seq JNI registrations and the next Go<->Kotlin call aborts
// the process (JNI DETECTED ERROR ... NULL jclass). This single-AAR
// layout is what makes in-process Go+libbox coexistence safe.
package androidbind

import (
	_ "connective/backend/mobile"
	_ "github.com/sagernet/sing-box/experimental/libbox"
)
