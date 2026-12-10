//go:build !windows

package main

import (
	"os"
	"os/exec"
	"strconv"
	"strings"
	"syscall"
	"testing"
	"time"
)

// TestMain doubles as the fixture process: a copy of this test binary
// with CONNECTIVE_FAKE_CORE=1 blocks forever instead of running tests,
// giving full control over argv0/args (system tools like sleep/yes
// parse and reject the very arguments under test).
func TestMain(m *testing.M) {
	if os.Getenv("CONNECTIVE_FAKE_CORE") == "1" {
		for {
			time.Sleep(time.Hour)
		}
	}
	os.Exit(m.Run())
}

// The PID-reuse guard must accept a real sing-box-shaped argv and
// refuse lookalikes (an editor with core.json in its arguments).
func TestLooksLikeCoreArgv(t *testing.T) {
	exe, err := os.Executable()
	if err != nil {
		t.Skip(err)
	}
	self, err := os.ReadFile(exe)
	if err != nil {
		t.Skip(err)
	}
	dir := t.TempDir()
	copyNamed := func(name string, args ...string) *exec.Cmd {
		t.Helper()
		dst := dir + "/" + name
		if err := os.WriteFile(dst, self, 0o755); err != nil {
			t.Fatal(err)
		}
		cmd := exec.Command(dst, args...)
		cmd.Env = append(os.Environ(), "CONNECTIVE_FAKE_CORE=1")
		if err := cmd.Start(); err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { _ = cmd.Process.Kill(); _ = cmd.Wait() })
		return cmd
	}
	// Real core shape: sing-box run -c <config>
	core := copyNamed("sing-box-a", "run", "-c", "/x/core.json")
	// /proc cmdline is empty until execve completes: poll until the
	// kernel populates argv (asserting instantly races process start).
	waitCmdline(t, core.Process.Pid)
	if !looksLikeCore(core.Process.Pid) {
		t.Fatal("sing-box run -c process must look like a core")
	}
	// Editor shape: argv0 is not sing-box even with core.json present.
	editor := copyNamed("vim", "/x/core.json")
	waitCmdline(t, editor.Process.Pid)
	if looksLikeCore(editor.Process.Pid) {
		t.Fatal("non-sing-box argv0 must not look like a core")
	}
	// sing-box name without -c is not a launched core either.
	bare := copyNamed("sing-box-b", "run")
	waitCmdline(t, bare.Process.Pid)
	if looksLikeCore(bare.Process.Pid) {
		t.Fatal("sing-box without -c must not look like a core")
	}
}

func waitCmdline(t *testing.T, pid int) {
	t.Helper()
	deadline := time.Now().Add(3 * time.Second)
	for time.Now().Before(deadline) {
		raw, err := os.ReadFile("/proc/" + strconv.Itoa(pid) + "/cmdline")
		if err == nil && len(raw) > 0 {
			return
		}
		time.Sleep(10 * time.Millisecond)
	}
	t.Fatalf("cmdline of pid %d never populated", pid)
}

func TestStopCoreGonePidSucceeds(t *testing.T) {
	// A reaped short-lived child is guaranteed ESRCH (no reuse that fast).
	cmd := exec.Command("true")
	if err := cmd.Start(); err != nil {
		t.Skip("no true binary")
	}
	pid := cmd.Process.Pid
	_ = cmd.Wait()
	if err := stopCore([]string{"--pid", strconv.Itoa(pid)}); err != nil {
		t.Fatalf("gone pid must succeed, got %v", err)
	}
}

func TestStopCoreRefusesLiveForeignProcess(t *testing.T) {
	// PID-reuse guard: a live, signalable, non-core process ("sleep")
	// must be refused AND left alive.
	cmd := exec.Command("sleep", "30")
	if err := cmd.Start(); err != nil {
		t.Skip("no sleep binary")
	}
	defer func() {
		_ = cmd.Process.Kill()
		_ = cmd.Wait()
	}()
	pid := cmd.Process.Pid
	err := stopCore([]string{"--pid", strconv.Itoa(pid)})
	if err == nil {
		t.Fatalf("stop-core must refuse a live non-core pid")
	}
	if !strings.Contains(err.Error(), "does not look like") {
		t.Fatalf("refusal must name the guard, got %q", err)
	}
	if e := syscall.Kill(pid, 0); e != nil {
		t.Fatalf("foreign process must be left alive, kill-0: %v", e)
	}
}
