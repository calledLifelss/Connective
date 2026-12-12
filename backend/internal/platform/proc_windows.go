package platform

import (
	"context"
	"errors"
	"strconv"
	"strings"
)

// errUnreachable marks a PID that is alive. Windows has no signal
// probing; liveness comes from tasklist. Anything surviving Stop needs
// the elevated helper (taskkill), same division as unix.
var errUnreachable = errors.New("process alive but not signalable")

// ErrUnreachable reports whether ProcessGone found a live process.
func ErrUnreachable(err error) bool { return err == errUnreachable }

// ProcessStartTime is unavailable on Windows stdlib-only (creation
// time needs CIM/GetProcessTimes plumbing): pid-reuse identity there
// rests on the helper's cmdline verification before any kill. 0 =
// unknown, callers skip the starttime check.
func ProcessStartTime(pid int) int64 { return 0 }

// ProcessGone probes pid via tasklist: nil when reaped. Only stdlib
// process tools are used (no x/sys dependency); output parsing is
// structural so it is locale-independent: tasklist's localized
// "no tasks" message varies by Windows language, but CSV data rows
// always start with a quoted image name and carry the PID as the
// second field. No data row for the pid = gone; any parse doubt
// fails safe (reports alive).
func ProcessGone(pid int) error {
	out, err := DefaultRunner.Run(context.Background(),
		"tasklist", "/FI", "PID eq "+strconv.Itoa(pid), "/FO", "CSV", "/NH")
	if err != nil {
		// tasklist itself failing must not read as "gone": fail safe.
		return errUnreachable
	}
	alive, sawRow := tasklistCSVHasPID(out, pid)
	if sawRow {
		if alive {
			return errUnreachable
		}
		return nil
	}
	// No CSV rows at all: tasklist prints only its localized
	// "no matching tasks" info line — the process is gone in every
	// locale. (An error above already failed safe.)
	return nil
}

// tasklistCSVHasPID reports whether CSV output contains a data row
// whose PID field equals pid; sawRow reports any data row presence.
func tasklistCSVHasPID(out string, pid int) (alive, sawRow bool) {
	want := strconv.Itoa(pid)
	for _, line := range strings.Split(out, "\n") {
		line = strings.TrimSpace(line)
		if !strings.HasPrefix(line, "\"") {
			continue
		}
		sawRow = true
		fields := strings.Split(line, "\",\"")
		if len(fields) >= 2 && strings.Trim(fields[1], "\"") == want {
			return true, true
		}
	}
	return false, sawRow
}
