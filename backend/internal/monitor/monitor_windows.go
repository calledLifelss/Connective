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

// defaultRoutes for Windows: parse `route print -4` and `-6`
// structurally — default rows are the numeric 0.0.0.0/0.0.0.0 (v4)
// and ::/0 entries (v6), so header localization cannot break it.
// IPv6 included: a v6-only default change altered no v4 row (L5).
// Output format is change-detection-only.
func defaultRoutes() (string, error) {
	var def []string
	for _, fam := range []string{"-4", "-6"} {
		ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		cmd := exec.CommandContext(ctx, "route", "print", fam)
		platform.ApplyHideWindow(cmd)
		out, err := cmd.Output()
		cancel()
		if err != nil {
			if fam == "-4" {
				return "", err
			}
			continue // v6 unavailable: v4 snapshot still usable
		}
		def = append(def, parseWindowsDefaultRoutes(string(out))...)
	}
	sort.Strings(def)
	return strings.Join(def, ","), nil
}

func parseWindowsDefaultRoutes(out string) []string {
	var def []string
	for _, line := range strings.Split(out, "\n") {
		f := strings.Fields(line)
		if len(f) < 4 {
			continue
		}
		if f[0] == "0.0.0.0" && f[1] == "0.0.0.0" {
			def = append(def, f[3]+"="+f[2]) // v4 default
		} else if len(f) >= 4 && f[2] == "::/0" {
			def = append(def, "v6:"+f[0]+"="+f[3]) // v6 default: If Metric ::/0 Gateway
		}
	}
	return def
}
