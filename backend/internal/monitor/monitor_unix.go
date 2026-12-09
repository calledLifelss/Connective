//go:build !windows

package monitor

import (
	"os"
	"sort"
	"strings"
)

func defaultRoutes() (string, error) {
	raw, err := os.ReadFile("/proc/net/route")
	if err != nil {
		return "", err
	}
	var def []string
	for _, line := range strings.Split(string(raw), "\n")[1:] {
		f := strings.Fields(line)
		if len(f) >= 3 && f[1] == "00000000" {
			def = append(def, f[0]+"="+f[2])
		}
	}
	sort.Strings(def)
	return strings.Join(def, ","), nil
}
