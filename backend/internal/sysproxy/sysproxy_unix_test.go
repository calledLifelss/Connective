//go:build !windows

package sysproxy

import (
	"errors"
	"path/filepath"
	"strings"
	"testing"

	"connective/backend/internal/platform"
)

func TestGSettingsApplyRestore(t *testing.T) {
	fake := &platform.FakeRunner{}
	// Snapshot reads: previous manual proxy on http only.
	fake.On("gsettings get org.gnome.system.proxy mode", "'manual'\n", nil)
	fake.On("gsettings get org.gnome.system.proxy.http host", "'oldhost'\n", nil)
	fake.On("gsettings get org.gnome.system.proxy.http port", "8080\n", nil)
	fake.On("gsettings get org.gnome.system.proxy.https host", "''\n", nil)
	fake.On("gsettings get org.gnome.system.proxy.https port", "0\n", nil)
	fake.On("gsettings get org.gnome.system.proxy.socks host", "''\n", nil)
	fake.On("gsettings get org.gnome.system.proxy.socks port", "0\n", nil)
	for _, c := range []string{
		"gsettings set org.gnome.system.proxy mode 'manual'",
		"gsettings set org.gnome.system.proxy.http host '127.0.0.1'",
		"gsettings set org.gnome.system.proxy.http port 10808",
		"gsettings set org.gnome.system.proxy.https host '127.0.0.1'",
		"gsettings set org.gnome.system.proxy.https port 10808",
		"gsettings set org.gnome.system.proxy.socks host '127.0.0.1'",
		"gsettings set org.gnome.system.proxy.socks port 10808",
		// Restore writes the snapshot values back verbatim.
		"gsettings set org.gnome.system.proxy mode 'manual'",
		"gsettings set org.gnome.system.proxy.http host 'oldhost'",
		"gsettings set org.gnome.system.proxy.http port 8080",
		"gsettings set org.gnome.system.proxy.https host ''",
		"gsettings set org.gnome.system.proxy.https port 0",
		"gsettings set org.gnome.system.proxy.socks host ''",
		"gsettings set org.gnome.system.proxy.socks port 0",
	} {
		fake.On(c, "", nil)
	}

	state := filepath.Join(t.TempDir(), "sysproxy-state.json")
	mgr := &GSettingsManager{runner: fake, StatePath: state}
	if err := mgr.Apply(Config{Enabled: true, Host: "127.0.0.1", Port: 10808}); err != nil {
		t.Fatalf("apply: %v", err)
	}
	if ok, _ := mgr.Active(); !ok {
		t.Fatal("must report active after apply")
	}
	if _, ok := loadSnapshot(state); !ok {
		t.Fatal("snapshot must be persisted for crash recovery")
	}
	// Simulate a daemon crash: a fresh manager adopts the file.
	mgr2 := &GSettingsManager{runner: fake, StatePath: state}
	if err := mgr2.Restore(); err != nil {
		t.Fatalf("crash-recovery restore: %v", err)
	}
	if _, ok := loadSnapshot(state); ok {
		t.Fatal("snapshot file must be cleared after successful restore")
	}
	// Second restore is a no-op (no snapshot anywhere).
	calls := len(fake.Calls)
	if err := mgr2.Restore(); err != nil {
		t.Fatalf("second restore: %v", err)
	}
	if len(fake.Calls) != calls {
		t.Fatalf("second restore must not run gsettings: %v", fake.Calls[calls:])
	}
}

func TestGSettingsRestoreRetainsFailedKeys(t *testing.T) {
	fake := &platform.FakeRunner{}
	mgr := &GSettingsManager{runner: fake, prev: map[string]string{
		gsID(gsKeys[0]): "'manual'",
	}}
	// mode restore fails; every other key falls back to defaults.
	fake.On("gsettings set org.gnome.system.proxy mode 'manual'", "", errors.New("exit status 1"))
	for _, k := range gsKeys[1:] {
		fake.On("gsettings set "+k.schema+" "+k.key+" "+k.def, "", nil)
	}
	err := mgr.Restore()
	if err == nil {
		t.Fatal("failed restore must return error")
	}
	if _, retained := mgr.prev[gsID(gsKeys[0])]; !retained {
		t.Fatal("failed key must be retained for retry")
	}
	if !strings.Contains(err.Error(), "gsettings set") {
		t.Fatalf("error should name the failing op: %v", err)
	}
}
