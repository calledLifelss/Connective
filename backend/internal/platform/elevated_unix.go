//go:build !windows

package platform

import "os"

// IsElevated reports whether the process runs privileged (root).
func IsElevated() bool { return os.Geteuid() == 0 }

// HelperRunner returns the elevation prefix. Default is pkexec
// (interactive polkit prompt). Tests override via
// CONNECTIVE_HELPER_RUNNER, e.g. "sudo -n", after caching credentials.
//
// Used by the updater only. The daemon's helper invocations instead go
// through the session-password flow (SessionAuth) with
// HelperRunnerOverride consulted for tests.
func HelperRunner() []string {
	if v := os.Getenv("CONNECTIVE_HELPER_RUNNER"); v != "" {
		return splitFields(v)
	}
	return []string{"pkexec"}
}

// HelperRunnerOverride returns the explicit CONNECTIVE_HELPER_RUNNER
// prefix, or nil for the normal flow (session sudo password on Linux,
// per-action UAC on Windows). Tests set it to a non-interactive runner
// ("sudo -n") so helper calls never block on a prompt.
func HelperRunnerOverride() []string {
	if v := os.Getenv("CONNECTIVE_HELPER_RUNNER"); v != "" {
		return splitFields(v)
	}
	return nil
}

// HelperExeName is the helper binary filename.
func HelperExeName() string { return "connective-helper" }

// CoreExeName is the core binary filename.
func CoreExeName() string { return "sing-box" }
