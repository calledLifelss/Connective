package mobile

import (
	"net/netip"
	"strings"
	"testing"

	"connective/backend/internal/logging"
	"connective/backend/internal/servers"
)

// Bare hostnames must never reach route_exclude_address: sing-box
// decodes it as []netip.Prefix and rejects names at config load
// (2026-10-02 on-device CONNECT FAILED with www.gov.ua). Loopback
// endpoints must never reach it either: Android's VpnService.Builder
// throws IllegalArgumentException("Bad address") for loopback
// prefixes, surfacing as "configure tun interface: Bad address"
// (2026-12-09 on-device).
func TestTunExcludeAddrsShapes(t *testing.T) {
	log := logging.New(logging.DEBUG, 100)
	list := []*servers.Server{
		{Address: "203.0.113.7"},
		{Address: "2001:db8::1"},
		{Address: "127.0.0.1"},
		{Address: "127.5.0.9"},
		{Address: "::1"},
		{Address: "nonexistent-host.invalid"},
		{Address: ""},
		nil,
	}
	got := tunExcludeAddrs(list, log)
	joined := strings.Join(got, ",")
	if !strings.Contains(joined, "203.0.113.7/32") {
		t.Errorf("want v4 /32 exclusion, got %v", got)
	}
	if !strings.Contains(joined, "2001:db8::1/128") {
		t.Errorf("want v6 /128 exclusion, got %v", got)
	}
	for _, e := range got {
		if !strings.Contains(e, "/") {
			t.Errorf("bare non-prefix exclusion %q must never be emitted", e)
		}
		// Loopback endpoints must be dropped: Android's
		// VpnService.Builder rejects loopback routes with
		// IllegalArgumentException("Bad address"), aborting connect.
		if p, err := netip.ParsePrefix(e); err == nil && p.Addr().IsLoopback() {
			t.Errorf("loopback exclusion %q must never be emitted (Android Builder: Bad address)", e)
		}
		if strings.Contains(e, "nonexistent-host") {
			t.Errorf("unresolvable hostname must be skipped, got %v", got)
		}
	}
}
