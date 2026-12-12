//go:build windows

package monitor

import (
	"strings"
	"testing"
)

func TestParseWindowsDefaultRoutes(t *testing.T) {
	out := `
IPv4 Route Table
===========================================================================
Active Routes:
Network Destination        Netmask          Gateway       Interface  Metric
          0.0.0.0          0.0.0.0      192.168.1.1     10.0.0.5     25
        127.0.0.0        255.0.0.0        On-link        127.0.0.1    331
          0.0.0.0          0.0.0.0      192.168.1.254    10.0.0.9     35
===========================================================================
`
	got := strings.Join(parseWindowsDefaultRoutes(out), ",")
	want := "10.0.0.5=192.168.1.1,10.0.0.9=192.168.1.254"
	if got != want {
		t.Fatalf("got %q want %q", got, want)
	}
	if got := parseWindowsDefaultRoutes("no routes here"); len(got) != 0 {
		t.Fatalf("empty table must yield nothing, got %q", got)
	}
	// IPv6 default row (::/0) is a change-detection entry too.
	out6 := `
IPv6 Route Table
===========================================================================
Active Routes:
 If Metric Network Destination    Gateway
  12    281 ::/0                     fe80::1
   1    331 ::1/128                  On-link
===========================================================================
`
	got6 := parseWindowsDefaultRoutes(out6)
	if len(got6) != 1 || !strings.HasPrefix(got6[0], "v6:") {
		t.Fatalf("v6 default not detected: %v", got6)
	}
}
