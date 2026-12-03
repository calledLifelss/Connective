package mobile

import (
	"strings"
	"testing"

	"connective/backend/internal/logging"
	"connective/backend/internal/servers"
)

// Bare hostnames must never reach route_exclude_address: sing-box
// decodes it as []netip.Prefix and rejects names at config load
// (2026-10-02 on-device CONNECT FAILED with www.gov.ua).
func TestTunExcludeAddrsShapes(t *testing.T) {
	log := logging.New(logging.DEBUG, 100)
	list := []*servers.Server{
		{Address: "203.0.113.7"},
		{Address: "2001:db8::1"},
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
		if strings.Contains(e, "nonexistent-host") {
			t.Errorf("unresolvable hostname must be skipped, got %v", got)
		}
	}
}
