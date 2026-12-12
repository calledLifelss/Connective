//go:build !windows

package main

import (
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"testing"
	"time"

	"connective/backend/internal/platform"
)

func TestAcquireInstanceLockExcludesSecondHolder(t *testing.T) {
	p := filepath.Join(t.TempDir(), "connectived.sock.pid")
	first, err := platform.AcquireInstanceLock(p)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := platform.AcquireInstanceLock(p); !errors.Is(err, platform.ErrInstanceRunning) {
		t.Fatalf("second acquire: err=%v, want ErrInstanceRunning", err)
	}
	if err := first.Close(); err != nil {
		t.Fatal(err)
	}
	second, err := platform.AcquireInstanceLock(p)
	if err != nil {
		t.Fatalf("acquire after release: %v", err)
	}
	second.Close()
}

// liveDaemonPid must recognise a live connectived from its pidfile
// (so a duplicate daemon refuses WITHOUT dialing the socket — a dial
// supersedes the real UI client and arms last-client self-shutdown),
// and must ignore stale/garbage pidfiles and reused PIDs.
func TestLiveDaemonPid(t *testing.T) {
	sleep, err := exec.LookPath("sleep")
	if err != nil {
		t.Skip("no sleep binary")
	}
	dir := t.TempDir()
	sock := filepath.Join(dir, "connectived.sock")
	pidfile := sock + ".pid"

	writePid := func(pid int) {
		if err := os.WriteFile(pidfile, []byte(strconv.Itoa(pid)), 0o600); err != nil {
			t.Fatal(err)
		}
	}

	// Missing pidfile.
	if got := liveDaemonPid(sock); got != 0 {
		t.Fatalf("no pidfile: got %d, want 0", got)
	}
	// Garbage pidfile.
	if err := os.WriteFile(pidfile, []byte("not-a-pid"), 0o600); err != nil {
		t.Fatal(err)
	}
	if got := liveDaemonPid(sock); got != 0 {
		t.Fatalf("garbage pidfile: got %d, want 0", got)
	}

	spawnNamed := func(name string) *exec.Cmd {
		dst := filepath.Join(dir, name)
		raw, err := os.ReadFile(sleep)
		if err != nil {
			t.Skip(err)
		}
		if err := os.WriteFile(dst, raw, 0o755); err != nil {
			t.Fatal(err)
		}
		cmd := exec.Command(dst, "30")
		if err := cmd.Start(); err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { _ = cmd.Process.Kill(); _ = cmd.Wait() })
		return cmd
	}

	// Live process under a foreign name (PID-reuse shape): ignored.
	foreign := spawnNamed("some-editor")
	writePid(foreign.Process.Pid)
	if got := liveDaemonPid(sock); got != 0 {
		t.Fatalf("foreign argv0: got %d, want 0", got)
	}

	// Lookalike names containing "connectived" must NOT qualify
	// (the old substring match accepted them after PID reuse).
	lookalike := spawnNamed("malware-connectived")
	writePid(lookalike.Process.Pid)
	if got := liveDaemonPid(sock); got != 0 {
		t.Fatalf("lookalike argv0: got %d, want 0", got)
	}

	// Live connectived-shaped process: recognised. (/proc cmdline is
	// empty until execve completes — poll instead of racing; CI
	// runners under parallel load can take seconds to schedule the
	// child through execve, so budget generously and report the raw
	// cmdline on failure instead of a bare mismatch.)
	daemon := spawnNamed("connectived")
	writePid(daemon.Process.Pid)
	got := 0
	deadline := time.Now().Add(15 * time.Second)
	for time.Now().Before(deadline) {
		if got = liveDaemonPid(sock); got == daemon.Process.Pid {
			break
		}
		time.Sleep(10 * time.Millisecond)
	}
	if got != daemon.Process.Pid {
		raw, _ := os.ReadFile(fmt.Sprintf("/proc/%d/cmdline", daemon.Process.Pid))
		t.Fatalf("live connectived: got %d, want %d, cmdline=%q", got, daemon.Process.Pid, raw)
	}

	// Dead daemon PID (stale pidfile): ignored.
	_ = daemon.Process.Kill()
	_ = daemon.Wait()
	if got := liveDaemonPid(sock); got != 0 {
		t.Fatalf("dead pid: got %d, want 0", got)
	}
}

func TestWriteSecretFileEnforces600(t *testing.T) {
	p := filepath.Join(t.TempDir(), "core.json")
	if err := os.WriteFile(p, []byte("old"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := writeSecretFile(p, []byte("secret")); err != nil {
		t.Fatal(err)
	}
	fi, err := os.Stat(p)
	if err != nil {
		t.Fatal(err)
	}
	if fi.Mode().Perm() != 0o600 {
		t.Fatalf("pre-existing loose file must be tightened to 0600, got %o", fi.Mode().Perm())
	}
	raw, _ := os.ReadFile(p)
	if string(raw) != "secret" {
		t.Fatalf("content = %q", string(raw))
	}
}
