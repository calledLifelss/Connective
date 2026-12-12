//go:build windows

package sysproxy

import (
	"context"
	"fmt"
	"strings"

	"connective/backend/internal/platform"
)

// Windows system proxy lives in HKCU (per-user, no elevation needed):
// HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings
//
//	ProxyEnable (DWORD), ProxyServer, ProxyOverride.
//
// reg.exe is used over any registry library to stay stdlib-only.
// Values are snapshotted before Apply so Restore returns exactly.
const (
	regKey      = `HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings`
	valEnable   = "ProxyEnable"
	valServer   = "ProxyServer"
	valOverride = "ProxyOverride"
)

// WindowsManager applies/restores the system proxy. Same interface as
// the desktop backends; used in proxy routing modes.
type WindowsManager struct {
	runner platform.Runner
	prev   map[string]string
	active bool
	// StatePath, when set, persists the pre-Apply snapshot so a
	// crashed/killed daemon's proxy can still be restored at boot.
	StatePath string
}

// NewWindowsManager returns a Manager.
func NewWindowsManager() *WindowsManager {
	return &WindowsManager{runner: platform.DefaultRunner, prev: map[string]string{}}
}

// NewManager returns the platform Manager.
func NewManager() Manager { return NewWindowsManager() }

// NewManagerAt returns the platform Manager persisting its snapshot
// at statePath (crash recovery).
func NewManagerAt(statePath string) Manager {
	m := NewWindowsManager()
	m.StatePath = statePath
	return m
}

func (m *WindowsManager) run(args ...string) (string, error) {
	return m.runner.Run(context.Background(), "reg", args...)
}

func (m *WindowsManager) query(name string) (string, bool) {
	out, err := m.run("query", regKey, "/v", name)
	if err != nil {
		return "", false
	}
	// "    ProxyEnable    REG_DWORD    0x1"
	for _, line := range strings.Split(out, "\n") {
		f := strings.Fields(line)
		if len(f) >= 3 && strings.EqualFold(f[0], name) {
			return strings.Join(f[2:], " "), true
		}
	}
	return "", false
}

// Apply implements Manager: snapshots current values, then enables the
// proxy to host:port with LAN/loopback bypass preserved.
func (m *WindowsManager) Apply(c Config) error {
	if !c.Enabled {
		return m.Restore()
	}
	if m.prev == nil {
		m.prev = map[string]string{}
	}
	for _, v := range []string{valEnable, valServer, valOverride} {
		if val, ok := m.query(v); ok {
			if _, seen := m.prev[v]; !seen {
				m.prev[v] = val
			}
		}
	}
	// Persist BEFORE touching the registry: a crash between the
	// first reg add and process exit must still be recoverable.
	// A previously persisted snapshot (crash recovery pending) is
	// kept as-is: Apply's unseen-only fill above already avoided
	// overwriting true originals with our own applied values, and
	// the file must keep representing those originals.
	if _, persisted := loadSnapshot(m.StatePath); !persisted {
		if err := saveSnapshot(m.StatePath, m.prev); err != nil {
			return fmt.Errorf("sysproxy: persist snapshot: %w", err)
		}
	} else if len(m.prev) == 0 {
		if vals, ok := loadSnapshot(m.StatePath); ok {
			m.prev = vals
		}
	}
	bypass := "<local>"
	if len(c.Bypass) > 0 {
		bypass = "<local>;" + strings.Join(c.Bypass, ";")
	}
	server := fmt.Sprintf("%s:%d", c.Host, c.Port)
	if _, err := m.run("add", regKey, "/v", valServer, "/t", "REG_SZ", "/d", server, "/f"); err != nil {
		return fmt.Errorf("sysproxy: set server: %w", err)
	}
	if _, err := m.run("add", regKey, "/v", valOverride, "/t", "REG_SZ", "/d", bypass, "/f"); err != nil {
		return fmt.Errorf("sysproxy: set bypass: %w", err)
	}
	if _, err := m.run("add", regKey, "/v", valEnable, "/t", "REG_DWORD", "/d", "1", "/f"); err != nil {
		return fmt.Errorf("sysproxy: enable: %w", err)
	}
	m.active = true
	return nil
}

// Restore implements Manager: writes back the snapshot (deleting keys
// we created when nothing was there before). A failed value restore
// RETAINS that key in the snapshot (memory + file) so a retry can
// finish it — the previous defer-clear discarded the snapshot on
// first error, making retry a silent no-op over a half-restored
// registry.
func (m *WindowsManager) Restore() error {
	// Crash recovery: adopt the persisted snapshot when this
	// process never applied (daemon restarted after a kill).
	if !m.active && len(m.prev) == 0 {
		if vals, ok := loadSnapshot(m.StatePath); ok {
			m.prev = vals
			m.active = true
		}
	}
	// Never-applied (or already restored): touching the registry
	// would DELETE the user's own proxy values (empty snapshot) or
	// resurrect a stale snapshot over changes made after our
	// restore. Both happened on disconnect-after-disconnect paths.
	if !m.active && len(m.prev) == 0 {
		return nil
	}
	var firstErr error
	for _, v := range []string{valEnable, valServer, valOverride} {
		prev, had := m.prev[v]
		typ := "REG_SZ"
		if v == valEnable {
			typ = "REG_DWORD"
		}
		if !had {
			_, _ = m.run("delete", regKey, "/v", v, "/f")
			continue
		}
		if _, err := m.run("add", regKey, "/v", v, "/t", typ, "/d", prev, "/f"); err != nil {
			if firstErr == nil {
				firstErr = fmt.Errorf("sysproxy: restore %s: %w", v, err)
			}
			continue // retain m.prev[v] for retry
		}
		delete(m.prev, v)
	}
	if firstErr != nil {
		// Still active-ish: remaining keys unrestored. Persist the
		// remainder (file still holds the full snapshot; rewrite
		// it trimmed) and report failure.
		m.active = len(m.prev) > 0
		_ = saveSnapshot(m.StatePath, m.prev)
		return firstErr
	}
	m.active = false
	m.prev = map[string]string{}
	clearSnapshot(m.StatePath)
	return nil
}

// Active implements Manager.
func (m *WindowsManager) Active() (bool, error) { return m.active, nil }
