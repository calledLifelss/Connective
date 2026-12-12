package platform

import (
	"errors"
	"os"
	"syscall"
	"unsafe"
)

// ErrInstanceRunning reports that another process holds the
// single-instance lock.
var ErrInstanceRunning = errors.New("another instance is already running")

const (
	lockfileExclusiveLock     = 0x00000002
	lockfileFailImmediately   = 0x00000001
	errorLockViolationWindows = syscall.Errno(33)
)

// LockFileEx lives in golang.org/x/sys/windows, which this module
// does not depend on; call kernel32 directly (stdlib LazyDLL).
var lockFileExProc = syscall.NewLazyDLL("kernel32.dll").NewProc("LockFileEx")

// AcquireInstanceLock takes an exclusive non-blocking byte-range
// lock (LockFileEx) on path (created 0600 when absent). The lock is
// held until the returned file is closed (process exit releases it
// too). Unlike the pidfile-content + dial probe it has no
// check-then-act window two racing starters can both slip through.
func AcquireInstanceLock(path string) (*os.File, error) {
	f, err := os.OpenFile(path, os.O_CREATE|os.O_RDWR, 0o600)
	if err != nil {
		return nil, err
	}
	var overlapped syscall.Overlapped
	r1, _, errno := lockFileExProc.Call(
		f.Fd(),
		uintptr(lockfileExclusiveLock|lockfileFailImmediately),
		0, 1, 0,
		uintptr(unsafe.Pointer(&overlapped)),
	)
	if r1 == 0 {
		f.Close()
		if errno == errorLockViolationWindows {
			return nil, ErrInstanceRunning
		}
		return nil, errno
	}
	return f, nil
}
