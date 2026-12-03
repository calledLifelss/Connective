package mobile

import (
	"strings"
	"testing"

	"connective/backend/internal/logging"
)

// Privacy contract: debug output must never carry secrets.
func TestRedactConfigJSON(t *testing.T) {
	raw := []byte(`{
		"outbounds": [
			{"type":"vless","tag":"proxy","server":"example.com","server_port":443,
			 "uuid":"11111111-2222-3333-4444-555555555555",
			 "tls":{"server_name":"example.com","reality":{"public_key":"PUB","short_id":"SID"}}},
			{"type":"shadowsocks","password":"hunter2","method":"aes-256-gcm"}
		],
		"experimental":{"clash_api":{"external_controller":"127.0.0.1:16756","secret":"s3cr3t"}}
	}`)
	out := RedactConfigJSON(raw)
	for _, secret := range []string{"11111111-2222-3333-4444-555555555555", "hunter2", "s3cr3t"} {
		if strings.Contains(out, secret) {
			t.Fatalf("redacted config leaks secret %q", secret)
		}
	}
	for _, want := range []string{"REDACTED", "example.com", "vless", "shadowsocks", "aes-256-gcm", "PUB"} {
		if !strings.Contains(out, want) {
			t.Fatalf("redacted config missing %q:\n%s", want, out)
		}
	}
	if got := RedactConfigJSON([]byte("{oops")); !strings.HasPrefix(got, "<unparsable") {
		t.Fatalf("bad JSON must not echo bytes, got %q", got)
	}
}

func TestRedactURL(t *testing.T) {
	cases := map[string]string{
		"https://user:p%40ss@example.com:8443/sub?token=abc#frag": "https://example.com:8443/...",
		"https://example.com/sub":                                 "https://example.com/...",
		"not a url":                                               "<unparseable-url>",
		"vless://uuid@host:443?x=1#n":                             "vless://host:443/...",
		"//host/path":                                             "<url-without-scheme>",
	}
	for in, want := range cases {
		if got := RedactURL(in); got != want {
			t.Errorf("RedactURL(%q) = %q, want %q", in, got, want)
		}
	}
}

func TestDrainLogs(t *testing.T) {
	e := openTestEngine(t, &fakeController{})
	e.log.Info("hello %s", "world")
	got := e.DrainLogs()
	if !strings.Contains(got, "hello world") || !strings.Contains(got, `"comp":"Go"`) {
		t.Fatalf("drain missing entry: %s", got)
	}
	if again := e.DrainLogs(); again != "[]" && !strings.Contains(again, "[]") {
		// Drain must be consumptive; accept "[]" or "null"-free empty array.
		if strings.Contains(again, "hello world") {
			t.Fatalf("drain repeated entries: %s", again)
		}
	}
	// Redaction applies through the logger path too.
	e.log.Info("leak uuid=%s", "deadbeef-dead-beef-dead-beefdeadbeef")
	if d := e.DrainLogs(); strings.Contains(d, "deadbeef") {
		t.Fatalf("drain leaked secret: %s", d)
	}
}

func TestDebugInfoShape(t *testing.T) {
	e := openTestEngine(t, &fakeController{})
	info := e.DebugInfo()
	for _, want := range []string{"appVersion", "flavor", "gitCommit", "goVersion", "singBox", "minSdk"} {
		if !strings.Contains(info, want) {
			t.Fatalf("debug info missing %q: %s", want, info)
		}
	}
	_ = logging.DEBUG
}
