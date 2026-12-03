package apps

import "testing"

func TestNormalizePackageName(t *testing.T) {
	good := map[string]string{
		"org.mozilla.firefox": "org.mozilla.firefox",
		"  Com.Example.App  ": "com.example.app",
		"com.example.app_x9":  "com.example.app_x9",
		"a.b":                 "a.b",
		"_priv.foo.Bar":       "_priv.foo.bar",
	}
	for in, want := range good {
		if got := NormalizePackageName(in); got != want {
			t.Errorf("NormalizePackageName(%q) = %q, want %q", in, got, want)
		}
	}
	bad := []string{
		"", "   ", "firefox", // desktop exe basenames are NOT packages
		".leading.dot", "trailing.dot.", "double..dot",
		"9lives.app",         // segment starts with digit
		"com.example.9lives", // segment starts with digit
		"com.example.app!",   // bad charset
		"com/example/app",    // path separators
		"com.example." + string(make([]byte, 250)),
	}
	for _, in := range bad {
		if got := NormalizePackageName(in); got != "" {
			t.Errorf("NormalizePackageName(%q) = %q, want empty", in, got)
		}
	}
}

func TestNormalizePackageList(t *testing.T) {
	out := NormalizePackageList([]string{
		"org.mozilla.firefox", "firefox", " org.mozilla.firefox ", "com.example.a",
	}, 200)
	if len(out) != 2 || out[0] != "org.mozilla.firefox" || out[1] != "com.example.a" {
		t.Fatalf("unexpected normalized list: %v", out)
	}
	if got := NormalizePackageList(nil, 0); len(got) != 0 {
		t.Fatalf("nil must stay empty, got %v", got)
	}
}
