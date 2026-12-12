//go:build windows

package monitor

import (
	"context"
	"os/exec"
	"sort"
	"strings"
	"time"

	"connective/backend/internal/platform"
)

// defaultRoutes for Windows: parse `route print -4` structurally —
// default rows are the numeric 0.0.0.0/0.0.0.0 entries (destination,
// netmask, gateway, interface-IP, metric), so header localization
// cannot break it. Output format is change-detection-only.
func defaultRoutes() (string, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, "route", "print", "-4")
	platform.ApplyHideWindow(cmd)
	out, err := cmd.Output()
	if err != nil {
		return "", err
	}
	return parseWindowsDefaultRoutes(string(out)), nil
}

func parseWindowsDefaultRoutes(out string) string {
	var def []string
	for _, line := range strings.Split(out, "\n") {
		f := strings.Fields(line)
		if len(f) >= 5 && f[0] == "0.0.0.0" && f[1] == "0.0.0.0" {
			def = append(def, f[3]+"="+f[2])
		}
	}
	sort.Strings(def)
	return strings.Join(def, ",")
}
