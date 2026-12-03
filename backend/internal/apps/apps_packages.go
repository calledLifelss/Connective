// Android per-app identity.
//
// Desktop split tunneling keys on executable basenames
// (apps.NormalizeAppID, e.g. "firefox") enforced via sing-box
// process_name route rules. That mechanism does not exist on Android:
// the OS identifies apps by package name (e.g. "org.mozilla.firefox")
// and the VPN layer enforces inclusion/exclusion via
// VpnService.Builder.addAllowedApplication / addDisallowedApplication.
//
// This file owns the Android identity rules. It is portable on purpose
// (no build tag): desktop builds keep compiling it and plain
// `go test` keeps covering it. The Android config generator
// (configgen.GenerateAndroid) never emits process_name rules; the
// Kotlin VpnService layer enforces package allow/disallow lists
// natively, which is the only mechanism the Android sandbox honors.
package apps

import (
	"strings"
)

// NormalizePackageName maps user input or a PackageManager-reported
// package name to its canonical id. Empty means "not a usable Android
// app entry". Rules mirror AOSP package naming: at least one dot,
// segments start with a letter, remaining chars are [a-z0-9_],
// case-insensitive input is lowercased, total length capped at 255.
func NormalizePackageName(s string) string {
	s = strings.TrimSpace(strings.ToLower(s))
	if s == "" || len(s) > 255 {
		return ""
	}
	if !strings.Contains(s, ".") {
		return ""
	}
	if strings.HasPrefix(s, ".") || strings.HasSuffix(s, ".") || strings.Contains(s, "..") {
		return ""
	}
	for _, seg := range strings.Split(s, ".") {
		if seg == "" || len(seg) > 63 {
			return ""
		}
		for i, c := range seg {
			switch {
			case c >= 'a' && c <= 'z':
			case c == '_':
			case c >= '0' && c <= '9' && i > 0:
			default:
				return ""
			}
		}
	}
	return s
}

// NormalizePackageList dedupes package names (order-preserving), drops
// unusable entries, and caps the length so a hostile settings document
// cannot bloat the VPN builder call.
func NormalizePackageList(in []string, max int) []string {
	if max <= 0 {
		max = 200
	}
	seen := map[string]bool{}
	out := make([]string, 0, len(in))
	for _, s := range in {
		id := NormalizePackageName(s)
		if id == "" || seen[id] {
			continue
		}
		seen[id] = true
		out = append(out, id)
		if len(out) >= max {
			break
		}
	}
	if out == nil {
		return []string{}
	}
	return out
}
