package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"net"
	"strings"
	"time"
)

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
