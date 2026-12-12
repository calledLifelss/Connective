package platform

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"strings"
	"sync"
	"time"
)

// Session-scoped sudo password (Linux desktop elevation).
//
// The app asks for the user's password ONCE per session in its own UI,
// the daemon validates it against sudo and caches it in memory. Every
// privileged helper call in the session then runs through
// `sudo -S -k -p ''` with the cached password piped on stdin — no
// per-action polkit dialogs. The password is never persisted, never
// logged and never included in IPC responses; Clear zeroes the buffer.
//
// Windows never uses this path: UAC elevates per action by design.

// ErrAuthRequired marks "a privileged operation needs the session
// password, and none is cached". The UI maps this to its password
// dialog instead of an error banner.
var ErrAuthRequired = errors.New("auth: elevation password required")

// ErrBadPassword marks a password sudo rejected.
var ErrBadPassword = errors.New("auth: password rejected")

// SessionAuth is the daemon's in-memory password cache.
type SessionAuth struct {
	mu sync.Mutex
	pw []byte
}

// Has reports whether a validated password is cached.
func (a *SessionAuth) Has() bool {
	a.mu.Lock()
	defer a.mu.Unlock()
	return len(a.pw) > 0
}

// Clear drops the cached password, zeroing the buffer first, AND
// invalidates the sudo timestamp ticket (`sudo -k`): zeroing memory
// alone left a minutes-valid ticket any same-uid process could ride
// after the session credential was supposedly cleared.
func (a *SessionAuth) Clear() {
	a.mu.Lock()
	had := len(a.pw) > 0
	// Zero the whole allocation, not just len(pw): a previous, longer
	// password can still sit in the spare capacity after a safe
	// overwrite, and Clear must not leave it behind in memory.
	buf := a.pw[:cap(a.pw)]
	for i := range buf {
		buf[i] = 0
	}
	a.pw = nil
	a.mu.Unlock()
	if had {
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		_ = exec.CommandContext(ctx, SudoBin(), "-k").Run()
	}
}

// stdin returns a fresh reader carrying "password\n" for one sudo -S
// call. A new reader per call: sudo consumes it once.
func (a *SessionAuth) stdin() io.Reader {
	a.mu.Lock()
	defer a.mu.Unlock()
	return bytes.NewReader(append(append([]byte{}, a.pw...), '\n'))
}

// SudoArgs wraps a helper invocation for sudo -S:
// `sudo -S -p ” helper args...` — password from stdin, empty prompt
// (clean stderr). Deliberately NO -k: helperCommand validates the
// cached password immediately before (Validate, one PAM round-trip
// with -k), so the real call either rides that fresh timestamp ticket
// or falls back to the password on stdin — never a second PAM
// authentication per helper call (a disconnect cleanup previously
// burned ~6, courting faillock lockout with a stale password).
func SudoArgs(helper string, args []string) []string {
	out := []string{"-S", "-p", "", helper}
	return append(out, args...)
}

// SudoBin resolves the sudo binary by absolute path where possible:
// a PATH-planted `sudo` in a user-writable dir would otherwise capture
// the cached session password from stdin on every helper call.
func SudoBin() string {
	if _, err := os.Stat("/usr/bin/sudo"); err == nil {
		return "/usr/bin/sudo"
	}
	if p, err := exec.LookPath("sudo"); err == nil {
		return p
	}
	return "sudo"
}

// Set validates the password with `sudo -v` and caches it on success.
// Failures: ErrBadPassword when sudo rejects it, a plain error when
// sudo is unavailable or the user lacks sudo rights.
func (a *SessionAuth) Set(password string) error {
	if password == "" {
		return ErrBadPassword
	}
	if _, err := exec.LookPath("sudo"); err != nil {
		return fmt.Errorf("auth: sudo is not available on this system")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, SudoBin(), "-S", "-k", "-p", "", "-v")
	cmd.Stdin = strings.NewReader(password + "\n")
	out, err := cmd.CombinedOutput()
	if err == nil {
		a.mu.Lock()
		// Reuse the buffer only after wiping the full capacity, so a
		// shorter new password cannot expose bytes of the old one.
		buf := a.pw[:cap(a.pw)]
		for i := range buf {
			buf[i] = 0
		}
		a.pw = append(buf[:0], password...)
		a.mu.Unlock()
		return nil
	}
	if BadPasswordOutput(string(out)) {
		return ErrBadPassword
	}
	msg := strings.TrimSpace(string(out))
	if msg == "" {
		msg = err.Error()
	}
	if strings.Contains(msg, "not in the sudoers") {
		return fmt.Errorf("auth: this user is not allowed to use sudo")
	}
	return fmt.Errorf("auth: sudo validation failed: %s", msg)
}

// Stdin returns the password reader for a sudo -S child process the
// caller manages itself (the long-running core via core.Manager).
func (a *SessionAuth) Stdin() io.Reader { return a.stdin() }

// Validate re-checks the cached password without replacing it. Used
// before the long-running core launch, whose async stderr makes
// after-the-fact password detection unreliable.
func (a *SessionAuth) Validate(ctx context.Context) error {
	if !a.Has() {
		return ErrAuthRequired
	}
	cmd := exec.CommandContext(ctx, SudoBin(), "-S", "-k", "-p", "", "-v")
	cmd.Stdin = a.stdin()
	out, err := cmd.CombinedOutput()
	if err != nil {
		if BadPasswordOutput(string(out)) {
			a.Clear()
			return ErrAuthRequired
		}
		return fmt.Errorf("auth: sudo validation failed: %s", strings.TrimSpace(string(out)))
	}
	return nil
}

// BadPasswordOutput reports whether sudo's combined output marks a
// rejected password (any of sudo's phrasings across versions).
func BadPasswordOutput(out string) bool {
	return strings.Contains(out, "Sorry, try again") ||
		strings.Contains(out, "incorrect password") ||
		strings.Contains(out, "authentication failure")
}
