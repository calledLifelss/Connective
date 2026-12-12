//go:build !windows

package platform

import (
	"errors"
	"os"
	"strconv"
	"strings"
	"syscall"
)

// errUnreachable marks a PID that is alive but beyond our signals
// (root-owned elevated core: EPERM). Only the privileged helper can
// end it.
var errUnreachable = errors.New("process alive but not signalable")

// ErrUnreachable reports whether ProcessGone found a live process.
func ErrUnreachable(err error) bool { return err == errUnreachable }

// ProcessStartTime returns the process's start time (field 22 of
// /proc/<pid>/stat, clock ticks since boot) or 0 when unavailable.
// (pid, starttime) is a reuse-proof identity: a recycled pid has a
// different start time. Compared against a value captured at launch,
// it distinguishes "our core still alive" from "pid reused by an
// innocent process" — a bare kill(pid,0) cannot.
func ProcessStartTime(pid int) int64 {
	raw, err := os.ReadFile("/proc/" + strconv.Itoa(pid) + "/stat")
	if err != nil {
		return 0
	}
	// comm (field 2) may contain spaces/parens: parse after LAST ')'.
	s := string(raw)
	i := strings.LastIndex(s, ")")
	if i < 0 {
		return 0
	}
	fields := strings.Fields(s[i+1:])
	// Remainder starts at field 3 (state); starttime is field 22.
	if len(fields) < 20 {
		return 0
	}
	v, err := strconv.ParseInt(fields[19], 10, 64)
	if err != nil {
		return 0
	}
	return v
}

// ProcessGone probes pid with signal 0: nil when reaped.
func ProcessGone(pid int) error {
	err := syscall.Kill(pid, 0)
	if err == nil || err == syscall.EPERM {
		return errUnreachable
	}
	if err == syscall.ESRCH {
		return nil
	}
	return err
}
