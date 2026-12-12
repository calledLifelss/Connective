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
// under temp dirs, regular file not group/world-writable, and — the
// elevation-critical rule — owned by root OR located next to the
// running executable (the shipped install layout: daemon, helper and
// sing-box side by side). Same-UID ownership alone is NOT enough: a
// planted ~/evil-helper would pass it, and settings.json is
// user-writable input that must never be able to aim the elevation
// prompt at an arbitrary binary. Parent directory likewise.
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
	if err := checkTrustedOwner(fi, resolved); err != nil {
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

// executableDir is the resolved directory of the running binary
// (daemon or helper invoking this check), or "" if unavailable.
func executableDir() string {
	exe, err := os.Executable()
	if err != nil {
		return ""
	}
	if resolved, err := filepath.EvalSymlinks(exe); err == nil {
		exe = resolved
	}
	return filepath.Dir(exe)
}

// checkTrustedOwner requires root ownership, or current-user ownership
// of a file/dir located in the executable's own directory (shipped
// layout). Same-UID anywhere else (~/bin, ~/Downloads, a PATH plant)
// is refused for elevation targets.
func checkTrustedOwner(fi os.FileInfo, path string) error {
	st, ok := fi.Sys().(*syscall.Stat_t)
	if !ok {
		return nil // non-unix Stat_t: owner check not available
	}
	if st.Uid == 0 {
		return nil
	}
	if int(st.Uid) == os.Geteuid() {
		dir := path
		if fi.IsDir() {
			// path is the directory itself.
		} else {
			dir = filepath.Dir(path)
		}
		if exeDir := executableDir(); exeDir != "" && dir == exeDir {
			return nil
		}
	}
	return fmt.Errorf("binary not owned by root or shipped next to the daemon: %q", path)
}

// TrustedBinary validates path for execution (see isTrustedBinary).
func TrustedBinary(path string) error { return isTrustedBinary(path) }
