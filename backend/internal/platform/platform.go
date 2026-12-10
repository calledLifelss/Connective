// Package platform abstracts OS differences (Linux first, Windows
// later) and the privilege boundary: the UI and daemon run unprivileged;
// TUN/routing/firewall operations execute in a small privileged helper
// authorized per-action via polkit (Linux) so the whole app never runs
// as root. The helper protocol is implemented in cmd/connective-helper;
// this package fixes the
// abstraction and data directories now.
package platform

import (
	"os"
	"path/filepath"
	"runtime"
)

// OS returns the runtime operating system.
func OS() string { return runtime.GOOS }

// IsLinux reports whether this is the primary target platform.
func IsLinux() bool { return runtime.GOOS == "linux" }

// DataDir returns the per-user state directory, creating it:
// ~/.local/share/connective on Linux, %LOCALAPPDATA%/Connective on
// Windows (roaming profiles must not carry sockets/caches).
// CONNECTIVE_DATA_DIR overrides both (tests and portable installs).
func DataDir() (string, error) {
	if override := os.Getenv("CONNECTIVE_DATA_DIR"); override != "" {
		if err := os.MkdirAll(override, 0o700); err != nil {
			return "", err
		}
		return override, nil
	}
	var dir string
	if runtime.GOOS == "windows" {
		base := os.Getenv("LOCALAPPDATA")
		if base == "" {
			home, err := os.UserHomeDir()
			if err != nil {
				return "", err
			}
			base = home
		}
		dir = filepath.Join(base, "Connective")
	} else {
		home, err := os.UserHomeDir()
		if err != nil {
			return "", err
		}
		dir = filepath.Join(home, ".local", "share", "connective")
	}
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return "", err
	}
	// MkdirAll does not chmod a pre-existing dir: a data dir created
	// looser by older tooling would leave credentials world-readable.
	// The dir holds secrets (core.json, servers.json); enforce 0700.
	if runtime.GOOS != "windows" {
		_ = os.Chmod(dir, 0o700)
	}
	return dir, nil
}

// IsWindows reports whether this is the Windows target.
func IsWindows() bool { return runtime.GOOS == "windows" }

// IsAndroid reports whether this is the Android target. Android shares
// the Linux kernel but must never take desktop Linux paths (no
// ~/.local/share, no unix-socket IPC, no helper, no nftables, no
// auto_route TUN). Every desktop-only call site that branches on
// IsLinux must also exclude Android explicitly.
func IsAndroid() bool { return runtime.GOOS == "android" }

// DataDirFor returns dir as the state directory, creating it. It is the
// injectable variant of DataDir for Android, where the Kotlin layer
// passes the app-private files directory (Context.getFilesDir) through
// the mobile engine instead of relying on $HOME (which does not exist
// meaningfully in the app sandbox). Desktop code keeps using DataDir.
func DataDirFor(dir string) (string, error) {
	if dir == "" {
		return DataDir()
	}
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return "", err
	}
	return dir, nil
}

// SocketPath returns the daemon IPC socket path. CONNECTIVE_SOCK
// overrides it (the UI launcher honors the same variable — ignoring it
// here made the UI poll a path the daemon never binds).
func SocketPath() (string, error) {
	if override := os.Getenv("CONNECTIVE_SOCK"); override != "" {
		if dir := filepath.Dir(override); dir != "." && dir != "" {
			if err := os.MkdirAll(dir, 0o700); err != nil {
				return "", err
			}
		}
		return override, nil
	}
	dir, err := DataDir()
	if err != nil {
		return "", err
	}
	return filepath.Join(dir, "connectived.sock"), nil
}
