//go:build !windows

package routing

import "testing"

func TestDefaultRouteLive(t *testing.T) {
	iface, gw, err := DefaultRoute()
	if err != nil {
		t.Skipf("no default route here: %v", err)
	}
	if iface == "" || gw == "" {
		t.Fatalf("empty route: %q %q", iface, gw)
	}
	t.Logf("default via %s dev %s", gw, iface)
}

// Multi-homed: two defaults, the SECOND row has the lower metric
// and must win (the old first-row logic picked the backup link).
func TestParseDefaultRouteLowestMetric(t *testing.T) {
	raw := "Iface\tDestination\tGateway\tFlags\tRefCnt\tUse\tMetric\tMask\tMTU\tWindow\tIRTT\n" +
		"ethbackup\t00000000\t0101A8C0\t0003\t0\t0\t5000\t00000000\t0\t0\t0\n" +
		"ethmain\t00000000\tFE01A8C0\t0003\t0\t0\t100\t00000000\t0\t0\t0\n" +
		"ethmain\t0001A8C0\t00000000\t0001\t0\t0\t100\t00FFFFFF\t0\t0\t0\n"
	iface, gw, err := parseDefaultRoute(raw)
	if err != nil {
		t.Fatal(err)
	}
	// FE01A8C0 little-endian decodes to 192.168.1.254.
	if iface != "ethmain" || gw != "192.168.1.254" {
		t.Fatalf("got %q via %q, want ethmain via 192.168.1.254", iface, gw)
	}
}

func TestHexIP(t *testing.T) {
	// 192.168.1.1 little-endian hex as stored in /proc/net/route.
	if got := hexIP("0101A8C0"); got != "192.168.1.1" {
		t.Fatalf("got %q", got)
	}
	if got := hexIP("bogus"); got != "bogus" {
		t.Fatalf("bad input should pass through, got %q", got)
	}
}

func TestVerifyTUNDefaultLive(t *testing.T) {
	// Live probe only: never changes routes, only reads `ip route get`.
	// When the VPN is up, egress is legitimately via connective0, so
	// both branches below would invert. Skip instead of failing — the
	// test assumes a disconnected host.
	if iface, err := EgressIface("8.8.8.8"); err == nil && iface == "connective0" {
		t.Skipf("vpn active (egress via connective0); live expectations assume disconnected")
	} else if err != nil {
		t.Skipf("no egress probe here: %v", err)
	}
	// Proxy-mode expectation: egress must NOT be the TUN device.
	if err := VerifyTUNDefault("connective0", false); err != nil {
		t.Fatalf("proxy-mode check: %v", err)
	}
	// TUN expectation fails honestly while disconnected.
	if err := VerifyTUNDefault("connective0", true); err == nil {
		t.Fatalf("expected failure while disconnected")
	}
}

// ipBinary must not depend on PATH containing /usr/sbin (desktop
// shells and test runners often lack it; observed live: every lab
// connect failed "ip: executable file not found" in container CI).
func TestIPBinaryFallbackWithoutPATH(t *testing.T) {
	t.Setenv("PATH", t.TempDir())
	p, err := ipBinary()
	if err != nil {
		// Host truly has no iproute2 anywhere standard: the error is
		// the correct outcome, just keep it informative.
		if p != "" {
			t.Fatalf("ipBinary returned %q with err %v", p, err)
		}
		return
	}
	if p == "" || p[0] != '/' {
		t.Fatalf("ipBinary = %q, want absolute path", p)
	}
	if iface, err := EgressIface("127.0.0.1"); err != nil || iface != "lo" {
		t.Fatalf("EgressIface without PATH = %q, %v; want lo", iface, err)
	}
}

func TestEgressIface(t *testing.T) {
	iface, err := EgressIface("127.0.0.1")
	if err != nil {
		t.Fatal(err)
	}
	if iface != "lo" {
		t.Fatalf("loopback should egress via lo, got %q", iface)
	}
	iface, err = EgressIface("8.8.8.8")
	if err != nil || iface == "" {
		t.Fatalf("public egress undetermined: %q %v", iface, err)
	}
	t.Logf("public egress via %s", iface)
}
