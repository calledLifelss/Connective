//go:build !windows

package platform

import (
	"errors"
	"os"
	"syscall"
)

// ErrInstanceRunning reports that another process holds the
// single-instance lock.
var ErrInstanceRunning = errors.New("another instance is already running")

// AcquireInstanceLock takes an exclusive non-blocking flock on path
// (created 0600 when absent). The lock is held until the returned
// file is closed (process exit releases it too). flock is advisory
// and atomic: unlike the pidfile-content + dial probe it has no
// check-then-act window two racing starters can both slip through.
func AcquireInstanceLock(path string) (*os.File, error) {
	f, err := os.OpenFile(path, os.O_CREATE|os.O_RDWR, 0o600)
	if err != nil {
		return nil, err
	}
	if err := syscall.Flock(int(f.Fd()), syscall.LOCK_EX|syscall.LOCK_NB); err != nil {
		f.Close()
		if errors.Is(err, syscall.EWOULDBLOCK) {
			return nil, ErrInstanceRunning
		}
		return nil, err
	}
	return f, nil
}
