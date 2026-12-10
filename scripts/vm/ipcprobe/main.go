// ipcprobe: minimal Connective daemon IPC client for VM test
// harnesses (tests/windows-e2e.ps1). Stdlib only, Windows-targeted.
//
//	usage: ipcprobe <socket-path> <method> [params-json]
//
// Speaks the real wire format ({v:"1", id, type:<method>, payload}).
// Prints the daemon's response frame (payload unwrapped) to stdout.
// Exit codes: 0 = ok, 2 = daemon returned an error, 3 = transport
// or usage error. On Windows the socket is an AF_UNIX path in
// %LOCALAPPDATA%\Connective.
package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"net"
	"os"
	"time"
)

func main() {
	os.Exit(run(os.Args[1:]))
}

func run(args []string) int {
	if len(args) < 2 || len(args) > 3 {
		fmt.Fprintln(os.Stderr, "usage: ipcprobe <socket> <method> [params-json]")
		return 3
	}
	sock, method := args[0], args[1]
	req := map[string]any{"v": "1", "id": "1", "type": method}
	// Params JSON via argv[2], or via env IPCPROBE_PARAMS when argv[2]
	// is "@": PowerShell mangles embedded double quotes when passing
	// JSON as a native-command argument (observed on real Windows:
	// '{"tunEnabled":true}' arrived as {tunEnabled:true}), while env
	// vars pass through byte-exact.
	arg2 := ""
	if len(args) == 3 {
		arg2 = args[2]
	}
	if arg2 == "@" {
		arg2 = os.Getenv("IPCPROBE_PARAMS")
	}
	if arg2 != "" {
		var params any
		if err := json.Unmarshal([]byte(arg2), &params); err != nil {
			fmt.Fprintln(os.Stderr, "bad params json:", err)
			return 3
		}
		if m, ok := params.(map[string]any); ok && len(m) > 0 {
			req["payload"] = m
		}
	}
	conn, err := net.DialTimeout("unix", sock, 5*time.Second)
	if err != nil {
		fmt.Fprintln(os.Stderr, "dial:", err)
		return 3
	}
	defer conn.Close()
	// Connects go through UAC + core startup: allow minutes.
	deadline := 30 * time.Second
	if method == "connection.connect" || method == "connection.disconnect" {
		deadline = 180 * time.Second
	}
	_ = conn.SetDeadline(time.Now().Add(deadline))
	raw, _ := json.Marshal(req)
	if _, err := fmt.Fprintf(conn, "%s\n", raw); err != nil {
		fmt.Fprintln(os.Stderr, "write:", err)
		return 3
	}
	// Events interleave on this connection: read until OUR reply
	// (id echoes "1"); event frames carry no id.
	reader := bufio.NewReader(conn)
	var frame map[string]any
	for {
		line, err := reader.ReadBytes('\n')
		if err != nil && len(line) == 0 {
			fmt.Fprintln(os.Stderr, "read:", err)
			return 3
		}
		var f map[string]any
		if json.Unmarshal(line, &f) != nil {
			continue
		}
		if id, _ := f["id"].(string); id == "1" {
			frame = f
			break
		}
		if err != nil {
			fmt.Fprintln(os.Stderr, "read:", err)
			return 3
		}
	}
	if e, _ := frame["error"].(string); e != "" {
		fmt.Fprintln(os.Stderr, "daemon error:", e)
		return 2
	}
	if p, ok := frame["payload"]; ok && p != nil {
		out, _ := json.Marshal(p)
		fmt.Println(string(out))
	} else {
		fmt.Println("{}")
	}
	return 0
}
