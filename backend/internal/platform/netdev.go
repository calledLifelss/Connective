package platform

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"strings"
)

// InterfacePresentEnabled parses a full `netsh interface show
// interface` table: present=true when a row's interface name matches
// (case-insensitive, name is the trailing column and may contain
// spaces); enabled=true when that row's Admin State reads Enabled.
// A non-English "Enabled" token is not recognized — enabled then
// reports true for a present interface (the pre-existing behavior),
// so localization degrades to presence-only instead of breaking.
func InterfacePresentEnabled(out, name string) (present, enabled bool) {
	lowerName := strings.ToLower(name)
	for _, line := range strings.Split(out, "\n") {
		t := strings.TrimSpace(line)
		if t == "" || !strings.HasSuffix(strings.ToLower(t), lowerName) {
			continue
		}
		present = true
		first := strings.ToLower(strings.Fields(t)[0])
		switch first {
		case "enabled":
			enabled = true
		case "disabled":
			enabled = false
		default:
			enabled = true // unknown locale token: presence semantics
		}
		return present, enabled
	}
	return false, false
}

// TunExists reports whether the named TUN interface is present AND
// enabled. Windows asks netsh (full table): a present-but-disabled
// leftover adapter must NOT verify as up — sing-box cannot use it,
// and treating it as healthy looped connects forever (false verify,
// then routing failure, then cleanup disables it again).
// Unix checks sysfs. Used by daemon connect verification on both.
func TunExists(name string) (bool, error) {
	if runtime.GOOS == "windows" {
		out, err := DefaultRunner.Run(context.Background(),
			"netsh", "interface", "show", "interface")
		if err != nil {
			return false, nil
		}
		present, enabled := InterfacePresentEnabled(out, name)
		return present && enabled, nil
	}
	// Unix: existence alone is not a working tunnel (a leftover
	// device, or a same-named physical interface, would verify).
	// Require the sysfs entry, TUN-device flags, and an operstate
	// that is up/unknown (a TUN has no carrier, so "unknown" is its
	// healthy state; "down" is a dead leftover). The daemon's
	// data-plane probe remains the proof traffic flows.
	base := sysClassNetDir + "/" + name
	if _, err := os.Stat(base + "/tun_flags"); err != nil {
		return false, nil
	}
	state, err := os.ReadFile(base + "/operstate")
	if err != nil {
		return false, nil
	}
	s := strings.TrimSpace(string(state))
	return s == "up" || s == "unknown", nil
}

// RequireWintun fails fast with an actionable error when the Windows
// TUN driver is not bundled next to the core binary. sing-box loads
// wintun.dll from its own directory; without it, TUN connects die
// deep inside the core with an obscure log line. No-op off Windows.
func RequireWintun(corePath string) error {
	if runtime.GOOS != "windows" {
		return nil
	}
	dll := filepath.Join(filepath.Dir(corePath), "wintun.dll")
	if _, err := os.Stat(dll); err != nil {
		return fmt.Errorf("TUN needs %q next to sing-box.exe (reinstall Connective or place wintun.dll alongside the core)", dll)
	}
	return nil
}
