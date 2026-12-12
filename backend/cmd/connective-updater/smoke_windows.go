//go:build windows

package main

import (
	"bytes"
	"context"
	"fmt"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"

	"connective/backend/internal/update"
)

// smokeCheckDaemon is the Windows post-activation health check,
// mirroring smoke_unix.go: run the NEW tree's connectived.exe against
// a throwaway data dir and require a real IPC ping before reporting
// success (a tree that cannot start rolls back instead of stranding
// the user on a broken `current`).
//
// The one Windows wrinkle is the ~108-byte AF_UNIX sockaddr limit:
// the install root under Program Files can exceed it, so the smoke
// daemon gets CONNECTIVE_SOCK pointing at a short socket path under
// %TEMP% (data dir itself may be long — only the socket is capped).
// Previously this was a no-op returning success, which is how a
// broken tree got announced as a working update.
func smokeCheckDaemon(root, version string) error {
	in := &update.Installer{Root: root}
	dir, err := in.VersionDir(version)
	if err != nil {
		return err
	}
	bin := filepath.Join(dir, "connectived.exe")
	if st, err := os.Stat(bin); err != nil || st.IsDir() {
		return fmt.Errorf("smoke: connectived.exe missing in new tree: %v", err)
	}

	tmp, err := os.MkdirTemp("", "csmoke-*")
	if err != nil {
		return fmt.Errorf("smoke: %w", err)
	}
	defer os.RemoveAll(tmp)
	dataDir := filepath.Join(tmp, "data")
	if err := os.MkdirAll(dataDir, 0o700); err != nil {
		return fmt.Errorf("smoke: %w", err)
	}
	settings := `{"updateOnStart":false,"updateAutoCheck":false}`
	if err := os.WriteFile(filepath.Join(dataDir, "settings.json"), []byte(settings), 0o600); err != nil {
		return fmt.Errorf("smoke: %w", err)
	}
	// Short socket path near the %TEMP% root (see doc comment).
	sock := filepath.Join(os.TempDir(), fmt.Sprintf("csmoke-%d.sock", os.Getpid()))
	_ = os.Remove(sock)
	defer os.Remove(sock)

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
	cmd.Env = append(env,
		"CONNECTIVE_DATA_DIR="+dataDir,
		"CONNECTIVE_SOCK="+sock,
	)
	var stderr bytes.Buffer
	cmd.Stderr = &stderr
	cmd.Stdout = &stderr
	if err := cmd.Start(); err != nil {
		return fmt.Errorf("smoke: start new connectived: %w", err)
	}
	done := make(chan error, 1)
	go func() { done <- cmd.Wait() }()
	exited := false
	stop := func() {
		// No SIGTERM equivalent via os.Process on Windows: Kill.
		// (Context expiry also kills via CommandContext.)
		if exited {
			return
		}
		_ = cmd.Process.Kill()
		select {
		case <-done:
		case <-time.After(3 * time.Second):
		}
	}
	defer stop()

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
