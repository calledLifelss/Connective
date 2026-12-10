//go:build !windows

package platform

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"syscall"
)

// isTrustedBinary reports whether path is safe to execute, and in
// particular safe to elevate via the privileged helper. Policy (all on
// the fully resolved path, so a symlink cannot smuggle a temp-dir or
// world-writable target past the string checks): absolute path, never
// under temp dirs, regular file owned by root or the current user and
// not group/world-writable, parent directory likewise owned and not
// group/world-writable. A malicious or sloppy settings.json must not
// turn the elevation prompt into arbitrary root execution.
func isTrustedBinary(path string) error {
	if !filepath.IsAbs(path) {
		return fmt.Errorf("not absolute: %q", path)
	}
	resolved, err := filepath.EvalSymlinks(path)
	if err != nil {
		return fmt.Errorf("cannot resolve %q: %w", path, err)
	}
	for _, tmp := range []string{"/tmp/", "/var/tmp/", "/dev/shm/"} {
		if strings.HasPrefix(resolved, tmp) || resolved == strings.TrimSuffix(tmp, "/") {
			return fmt.Errorf("temp dirs are not executable locations: %q", path)
		}
	}
	fi, err := os.Stat(resolved)
	if err != nil {
		return fmt.Errorf("cannot stat %q: %w", path, err)
	}
	if !fi.Mode().IsRegular() {
		return fmt.Errorf("not a regular file: %q", path)
	}
	if fi.Mode().Perm()&0o022 != 0 {
		return fmt.Errorf("group/world-writable binary refused: %q", path)
	}
	if err := checkTrustedOwner(fi, path); err != nil {
		return err
	}
	parent := filepath.Dir(resolved)
	di, err := os.Stat(parent)
	if err != nil {
		return fmt.Errorf("cannot stat dir of %q: %w", path, err)
	}
	if di.Mode().Perm()&0o022 != 0 {
		return fmt.Errorf("group/world-writable directory refused: %q", parent)
	}
	if err := checkTrustedOwner(di, parent); err != nil {
		return err
	}
	return nil
}

// checkTrustedOwner requires root or current-user ownership: a binary
// owned by another user (or a shipped install tree writable by a group
// an attacker controls) is not a safe elevation target. Same-uid
// ownership is accepted because same-uid processes already control the
// user's own files; the cached-password deputy is closed separately by
// clearing session auth whenever configured binary paths change.
func checkTrustedOwner(fi os.FileInfo, path string) error {
	st, ok := fi.Sys().(*syscall.Stat_t)
	if !ok {
		return nil // non-unix Stat_t: owner check not available
	}
	if st.Uid == 0 || int(st.Uid) == os.Geteuid() {
		return nil
	}
	return fmt.Errorf("binary not owned by root or the current user: %q", path)
}

// TrustedBinary validates path for execution (see isTrustedBinary).
func TrustedBinary(path string) error { return isTrustedBinary(path) }
