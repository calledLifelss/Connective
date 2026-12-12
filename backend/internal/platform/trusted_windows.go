package platform

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"
)

// isTrustedBinary reports whether path is safe to execute, and in
// particular safe to elevate via the UAC helper. Policy (Windows
// adaptation of the unix rules):
// absolute path, existing regular .exe, never under temp/download
// locations, parent chain contains no temp dir. Unix permission bits
// are meaningless on Windows (Go reports 0666 almost everywhere), so
// DACL granularity is intentionally left to a future x/sys-based check
// (documented in docs/WINDOWS.md); the location + identity policy
// below is what blocks settings.json-driven arbitrary execution today.
func isTrustedBinary(path string) error {
	if !filepath.IsAbs(path) {
		return fmt.Errorf("not absolute: %q", path)
	}
	// Normalize separators BEFORE matching: Windows accepts
	// C:/Users/x/AppData/Local/Temp/helper.exe, which previously
	// evaded every backslash-only blocklist entry (and the TEMP
	// comparison) while resolving to exactly the refused location.
	lower := strings.ToLower(strings.ReplaceAll(path, "/", "\\"))
	// UNC paths (\\host\share\...) are remote shares — never a
	// legitimate install location for an elevated binary.
	if strings.HasPrefix(lower, "\\\\") {
		return fmt.Errorf("untrusted location (UNC path): %q", path)
	}
	tmp := os.Getenv("TEMP")
	if tmp == "" {
		tmp = os.Getenv("TMP")
	}
	// \programdata\ is user-writable by any standard account — the
	// classic plant location for a fake elevated helper.
	badDirs := []string{"\\temp\\", "\\tmp\\", "\\downloads\\", "$recycle.bin\\", "\\programdata\\"}
	if tmp != "" {
		badDirs = append(badDirs, strings.ToLower(strings.ReplaceAll(tmp, "/", "\\")))
	}
	for _, d := range badDirs {
		if strings.Contains(lower, d) {
			return fmt.Errorf("untrusted location: %q", path)
		}
	}
	if !strings.HasSuffix(lower, ".exe") {
		return fmt.Errorf("not an executable: %q", path)
	}
	fi, err := os.Stat(path)
	if err != nil {
		return fmt.Errorf("cannot stat %q: %w", path, err)
	}
	if !fi.Mode().IsRegular() {
		return fmt.Errorf("not a regular file: %q", path)
	}
	// Elevation target location: an elevated binary must live either next
	// to the running executable (shipped layout) or under an
	// admin-owned install root (Program Files / Windows). The old
	// blocklist let C:\Users\<user>\evil.exe through — a planted
	// settings.json HelperPath aimed UAC straight at it.
	if !trustedWindowsLocation(lower) {
		return fmt.Errorf("untrusted location (must ship next to the daemon or under Program Files): %q", path)
	}
	return nil
}

// trustedWindowsLocation reports whether the normalized path is in
// the executable's own directory or an admin-owned install root.
func trustedWindowsLocation(lower string) bool {
	roots := []string{}
	for _, env := range []string{"ProgramFiles", "ProgramFiles(x86)", "SystemRoot"} {
		if v := os.Getenv(env); v != "" {
			roots = append(roots, strings.ToLower(strings.ReplaceAll(v, "/", "\\"))+"\\")
		}
	}
	if exe, err := os.Executable(); err == nil {
		dir := strings.ToLower(strings.ReplaceAll(filepath.Dir(exe), "/", "\\"))
		roots = append(roots, dir+"\\")
	}
	for _, r := range roots {
		if strings.HasPrefix(lower, r) {
			return true
		}
	}
	return false
}

// TrustedBinary validates path for execution (see isTrustedBinary).
func TrustedBinary(path string) error { return isTrustedBinary(path) }
