//go:build !windows

package monitor

import (
	"os"
	"sort"
	"strings"

	"connective/backend/internal/platform"
)

func defaultRoutes() (string, error) {
	raw, err := os.ReadFile("/proc/net/route")
	if err != nil {
		return "", err
	}
	var def []string
	for _, line := range strings.Split(string(raw), "\n")[1:] {
		f := strings.Fields(line)
		if len(f) >= 3 && f[1] == "00000000" && f[0] != platform.OwnTunName {
			def = append(def, f[0]+"="+f[2])
		}
	}
	// IPv6 defaults too: a v6-only default change (new ISP router,
	// RA change) altered no v4 row and no interface address here,
	// so the watcher missed it entirely (L5).
	if raw6, err6 := os.ReadFile("/proc/net/ipv6_route"); err6 == nil {
		for _, line := range strings.Split(string(raw6), "\n") {
			f := strings.Fields(line)
			// dest(32hex) plen src(32hex) srclen nexthop(32hex)
			// metric refcnt use flags iface
			if len(f) >= 10 &&
				f[0] == "00000000000000000000000000000000" && f[1] == "00" &&
				f[4] != "00000000000000000000000000000000" &&
				f[len(f)-1] != platform.OwnTunName {
				def = append(def, "v6:"+f[len(f)-1]+"="+f[4])
			}
		}
	}
	sort.Strings(def)
	return strings.Join(def, ","), nil
}
