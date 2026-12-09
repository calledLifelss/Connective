//go:build windows

package monitor

import "testing"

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
	got := parseWindowsDefaultRoutes(out)
	want := "10.0.0.5=192.168.1.1,10.0.0.9=192.168.1.254"
	if got != want {
		t.Fatalf("got %q want %q", got, want)
	}
	if got := parseWindowsDefaultRoutes("no routes here"); got != "" {
		t.Fatalf("empty table must yield empty string, got %q", got)
	}
}
