package rulesets

import (
	"context"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func fakeSources(t *testing.T, body string, status int) ([]Source, *int) {
	t.Helper()
	var hits int
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		hits++
		w.WriteHeader(status)
		_, _ = w.Write([]byte(body))
	}))
	t.Cleanup(srv.Close)
	return []Source{{Tag: GeoIPIRTag, URL: srv.URL + "/geoip-ir.srs", File: "geoip-ir.srs"}}, &hits
}

func TestEnsureDownloadsMissingSeed(t *testing.T) {
	dir := t.TempDir()
	body := strings.Repeat("x", 2048)
	srcs, hits := fakeSources(t, body, http.StatusOK)
	if err := Ensure(context.Background(), dir, srcs); err != nil {
		t.Fatal(err)
	}
	if *hits != 1 {
		t.Fatalf("want 1 download, got %d", *hits)
	}
	got, err := os.ReadFile(Path(dir, srcs[0]))
	if err != nil || string(got) != body {
		t.Fatalf("seed mismatch: err=%v len=%d", err, len(got))
	}
	// Second run: plausible existing seed is not re-downloaded.
	if err := Ensure(context.Background(), dir, srcs); err != nil {
		t.Fatal(err)
	}
	if *hits != 1 {
		t.Fatalf("existing seed must be kept, hits=%d", *hits)
	}
}

func TestEnsureFailureIsReportedAndNoSeedLeft(t *testing.T) {
	dir := t.TempDir()
	srcs, _ := fakeSources(t, "not found", http.StatusNotFound)
	err := Ensure(context.Background(), dir, srcs)
	if err == nil || !strings.Contains(err.Error(), "geoip-ir.srs") {
		t.Fatalf("want named failure, got %v", err)
	}
	if _, statErr := os.Stat(filepath.Join(dir, "geoip-ir.srs")); !os.IsNotExist(statErr) {
		t.Fatalf("failed download must not leave a seed file, stat=%v", statErr)
	}
}

func TestEnsureRejectsTinyBody(t *testing.T) {
	dir := t.TempDir()
	srcs, _ := fakeSources(t, "tiny", http.StatusOK)
	if err := Ensure(context.Background(), dir, srcs); err == nil {
		t.Fatal("suspiciously small body must be rejected")
	}
}

func TestIranSourcesShape(t *testing.T) {
	if len(IranSources) != 2 {
		t.Fatalf("want 2 iran sources, got %d", len(IranSources))
	}
	for _, s := range IranSources {
		if !strings.HasPrefix(s.URL, "https://raw.githubusercontent.com/SagerNet/") ||
			!strings.HasSuffix(s.URL, ".srs") || !strings.HasSuffix(s.File, ".srs") {
			t.Fatalf("bad source: %+v", s)
		}
	}
	if Dir("/data") != filepath.Join("/data", "rule-sets") {
		t.Fatalf("bad dir: %s", Dir("/data"))
	}
}
