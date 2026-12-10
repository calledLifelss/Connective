//go:build !windows

package main

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"syscall"
	"time"

	"connective/backend/internal/update"
)

// smokeCheckDaemon is the production post-activation health check: it
// runs the NEW tree's connectived against a throwaway data dir and
// requires a real IPC ping answer before the update is reported as
// successful. A tree that installs cleanly but cannot start (missing
// shared lib, corrupt binary, bad delta overlay) therefore rolls back
// to the previous version instead of stranding the user on a broken
// `current` that never boots far enough to roll itself back.
//
// The GUI is never launched from this privileged process (no display
// assumptions, never run the desktop as root); the daemon is the
// meaningful signal — if it starts and answers ping, the tree's
// binaries and libraries load and the IPC surface works.
func smokeCheckDaemon(root, version string) error {
	in := &update.Installer{Root: root}
	dir, err := in.VersionDir(version)
	if err != nil {
		return err
	}
	bin := filepath.Join(dir, "connectived")
	if st, err := os.Stat(bin); err != nil || st.IsDir() {
		return fmt.Errorf("smoke: connectived missing in new tree: %v", err)
	}

	tmp, err := os.MkdirTemp("", "connective-smoke-*")
	if err != nil {
		return fmt.Errorf("smoke: %w", err)
	}
	defer os.RemoveAll(tmp)
	dataDir := filepath.Join(tmp, "data")
	if err := os.MkdirAll(dataDir, 0o700); err != nil {
		return fmt.Errorf("smoke: %w", err)
	}
	// Keep the smoke daemon inert: no subscription refresh, no update
	// check (it must never touch the network or the real data dir).
	settings := `{"updateOnStart":false,"updateAutoCheck":false}`
	if err := os.WriteFile(filepath.Join(dataDir, "settings.json"), []byte(settings), 0o600); err != nil {
		return fmt.Errorf("smoke: %w", err)
	}

	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, bin)
	env := []string{}
	for _, kv := range os.Environ() {
		if strings.HasPrefix(kv, "CONNECTIVE_DATA_DIR=") || strings.HasPrefix(kv, "CONNECTIVE_SOCK=") {
			continue
		}
		env = append(env, kv)
	}
	cmd.Env = append(env, "CONNECTIVE_DATA_DIR="+dataDir)
	var stderr bytes.Buffer
	cmd.Stderr = &stderr
	cmd.Stdout = &stderr
	if err := cmd.Start(); err != nil {
		return fmt.Errorf("smoke: start new connectived: %w", err)
	}
	done := make(chan error, 1)
	go func() { done <- cmd.Wait() }()
	// exited records that the poll loop already consumed done; stop
	// must then not wait on it again (that blocked forever on the
	// broken-tree path: Wait had returned, nobody would ever send).
	exited := false
	stop := func() {
		if exited {
			return
		}
		_ = cmd.Process.Signal(syscall.SIGTERM)
		select {
		case <-done:
		case <-time.After(3 * time.Second):
			_ = cmd.Process.Kill()
			select {
			case <-done:
			case <-time.After(3 * time.Second):
			}
		}
	}
	defer stop()

	sock := filepath.Join(dataDir, "connectived.sock")
	deadline := time.Now().Add(10 * time.Second)
	for {
		select {
		case err := <-done:
			exited = true
			return fmt.Errorf("smoke: new connectived exited early (%v): %s", err, tailLine(stderr.String()))
		default:
		}
		conn, err := net.DialTimeout("unix", sock, 300*time.Millisecond)
		if err == nil {
			pingErr := smokePing(conn)
			_ = conn.Close()
			if pingErr != nil {
				return pingErr
			}
			return nil
		}
		if time.Now().After(deadline) {
			return fmt.Errorf("smoke: new connectived never answered on %s: %s", sock, tailLine(stderr.String()))
		}
		time.Sleep(150 * time.Millisecond)
	}
}

// smokePing sends one IPC ping frame and requires the matching reply.
func smokePing(conn net.Conn) error {
	_ = conn.SetDeadline(time.Now().Add(5 * time.Second))
	if _, err := conn.Write([]byte("{\"v\":\"1\",\"id\":\"smoke\",\"type\":\"ping\"}\n")); err != nil {
		return fmt.Errorf("smoke: ping write: %w", err)
	}
	r := bufio.NewReader(conn)
	for {
		line, err := r.ReadString('\n')
		if err != nil {
			return fmt.Errorf("smoke: ping read: %w", err)
		}
		var frame struct {
			ID      string          `json:"id"`
			Type    string          `json:"type"`
			Payload json.RawMessage `json:"payload"`
			Error   string          `json:"error"`
		}
		if err := json.Unmarshal([]byte(line), &frame); err != nil {
			continue // tolerate any non-frame noise lines
		}
		if frame.ID != "smoke" && frame.Type != "ping" {
			continue // interleaved event frame; keep waiting for ours
		}
		if frame.Error != "" {
			return fmt.Errorf("smoke: ping error: %s", frame.Error)
		}
		return nil
	}
}

func tailLine(s string) string {
	s = strings.TrimSpace(s)
	if i := strings.LastIndex(s, "\n"); i >= 0 {
		s = s[i+1:]
	}
	if len(s) > 300 {
		s = s[len(s)-300:]
	}
	if s == "" {
		return "(no output)"
	}
	return s
}
