//go:build windows

package tun

import (
	"errors"
	"testing"

	"connective/backend/internal/platform"
)

func TestWindowsExistsParsing(t *testing.T) {
	mgr := NewWindowsManager("connective0")
	fake := &platform.FakeRunner{}
	mgr.runner = fake

	// Exists reads the full interface table and requires the row to
	// be admin-Enabled: a present-but-Disabled leftover must not
	// verify as a working tunnel.
	const table = "Admin State  State          Type             Interface Name\n" +
		"Enabled        Connected      Dedicated        Ethernet\n"
	fake.On("netsh interface show interface",
		table+"Enabled        Connected      Dedicated        connective0\n", nil)
	present, err := mgr.Exists()
	if err != nil || !present {
		t.Fatalf("enabled row must report present: %v %v", present, err)
	}

	fake.On("netsh interface show interface",
		table+"Disabled       Disconnected   Dedicated        connective0\n", nil)
	present, err = mgr.Exists()
	if err != nil || present {
		t.Fatalf("disabled row must not verify: %v %v", present, err)
	}

	fake.On("netsh interface show interface", table, nil)
	present, err = mgr.Exists()
	if err != nil || present {
		t.Fatalf("absent row must report cleanly: %v %v", present, err)
	}

	fake.On("netsh interface show interface", "", errors.New("exit status 1"))
	present, err = mgr.Exists()
	if err != nil || present {
		t.Fatalf("netsh error must report absent cleanly: %v %v", present, err)
	}

	if mgr.Name() != "connective0" {
		t.Fatalf("name %q", mgr.Name())
	}
	if NewManager("connective0") == nil {
		t.Fatal("NewManager must return the platform manager")
	}
}
