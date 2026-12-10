//go:build !windows

package main

import (
	"bufio"
	"fmt"
	"net"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// The smoke check spawns <tree>/connectived; in tests that path is a
// copy of this test binary, which (via TestMain) impersonates a daemon
// when CONNECTIVE_SMOKE_FAKE_DAEMON=1: serve the unix socket ping.
func TestMain(m *testing.M) {
	if os.Getenv("CONNECTIVE_SMOKE_FAKE_DAEMON") == "1" {
		fakeDaemon()
		os.Exit(0)
	}
	os.Exit(m.Run())
}

func fakeDaemon() {
	logf := func(format string, a ...any) {
		if p := os.Getenv("CONNECTIVE_SMOKE_FAKE_LOG"); p != "" {
			fh, err := os.OpenFile(p, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o644)
			if err == nil {
				fmt.Fprintf(fh, format+"\n", a...)
				_ = fh.Close()
			}
		}
	}
	logf("fake start data_dir=%q fake=%q", os.Getenv("CONNECTIVE_DATA_DIR"), os.Getenv("CONNECTIVE_SMOKE_FAKE_DAEMON"))
	sock := filepath.Join(os.Getenv("CONNECTIVE_DATA_DIR"), "connectived.sock")
	_ = os.Remove(sock)
	l, err := net.Listen("unix", sock)
	if err != nil {
		logf("fake listen err %v", err)
		os.Exit(2)
	}
	logf("fake listening %s", sock)
	for {
		c, err := l.Accept()
		if err != nil {
			logf("fake accept err %v", err)
			return
		}
		go func(c net.Conn) {
			defer c.Close()
			r := bufio.NewReader(c)
			for {
				line, err := r.ReadString('\n')
				logf("fake read %q err=%v", line, err)
				if err != nil {
					return
				}
				id := "1"
				if strings.Contains(line, `"id":"smoke"`) {
					id = "smoke"
				}
				_, werr := c.Write([]byte(`{"v":"1","id":"` + id + `","type":"ping","payload":{"version":"1"}}` + "\n"))
				logf("fake wrote id=%s err=%v", id, werr)
			}
		}(c)
	}
}

func smokeTree(t *testing.T, connectived []byte) string {
	t.Helper()
	root := t.TempDir()
	dir := filepath.Join(root, "versions", "9.9.9")
	if err := os.MkdirAll(dir, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "connectived"), connectived, 0o755); err != nil {
		t.Fatal(err)
	}
	return root
}

// A tree whose connectived actually starts and answers ping passes.
func TestSmokeCheckDaemonHealthyTree(t *testing.T) {
	t.Setenv("CONNECTIVE_SMOKE_FAKE_DAEMON", "1")
	exe, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	bin, err := os.ReadFile(exe)
	if err != nil {
		t.Fatal(err)
	}
	root := smokeTree(t, bin)
	logPath := filepath.Join(t.TempDir(), "fake.log")
	t.Setenv("CONNECTIVE_SMOKE_FAKE_LOG", logPath)
	if err := smokeCheckDaemon(root, "9.9.9"); err != nil {
		raw, _ := os.ReadFile(logPath)
		t.Fatalf("healthy tree smoke failed: %v\nfake log:\n%s", err, string(raw))
	}
}

// A tree whose daemon dies immediately must fail with its stderr tail.
func TestSmokeCheckDaemonBrokenTree(t *testing.T) {
	root := smokeTree(t, []byte("#!/bin/sh\necho boom-start-failure >&2\nexit 3\n"))
	err := smokeCheckDaemon(root, "9.9.9")
	if err == nil {
		t.Fatal("broken tree smoke must fail")
	}
	if !strings.Contains(err.Error(), "boom-start-failure") {
		t.Fatalf("error should carry daemon stderr, got: %v", err)
	}
}
