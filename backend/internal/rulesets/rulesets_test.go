package rulesets

import (
	"bytes"
	"compress/zlib"
	"context"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// validSRSBody builds a structurally valid .srs seed (SRS magic +
// version + zlib of incompressible-ish payload > MinSeedBytes).
func validSRSBody(t *testing.T) []byte {
	t.Helper()
	payload := make([]byte, 8192)
	x := uint32(0x12345678)
	for i := range payload {
		x ^= x << 13
		x ^= x >> 17
		x ^= x << 5
		payload[i] = byte(x)
	}
	var buf bytes.Buffer
	buf.WriteString("SRS\x01")
	zw := zlib.NewWriter(&buf)
	if _, err := zw.Write(payload); err != nil {
		t.Fatal(err)
	}
	if err := zw.Close(); err != nil {
		t.Fatal(err)
	}
	return buf.Bytes()
}

func fakeSources(t *testing.T, body string, status int) ([]Source, *int) {
	t.Helper()
	var hits int
	served := []byte(body)
	// Bodies at/over the size floor are served as valid SRS seeds;
	// tiny bodies pass through raw (the tiny-body rejection test).
	if len(body) >= MinSeedBytes {
		served = validSRSBody(t)
	}
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		hits++
		w.WriteHeader(status)
		_, _ = w.Write(served)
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
	if err != nil || ValidateSeedBytes(got) != nil {
		t.Fatalf("seed must be a valid SRS: err=%v len=%d verr=%v", err, len(got), ValidateSeedBytes(got))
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

// A corrupt-but-large existing seed (HTML error page over the size
// floor) must be replaced by a fresh valid download, not trusted.
func TestEnsureReplacesCorruptSeed(t *testing.T) {
	dir := t.TempDir()
	srcs, hits := fakeSources(t, strings.Repeat("x", 2048), http.StatusOK)
	bad := Path(dir, srcs[0])
	if err := os.WriteFile(bad, []byte(strings.Repeat("<html>error</html>", 200)), 0o644); err != nil {
		t.Fatal(err)
	}
	if ValidSeedFile(bad) {
		t.Fatal("HTML body must not validate as a seed")
	}
	if err := Ensure(context.Background(), dir, srcs); err != nil {
		t.Fatal(err)
	}
	if *hits != 1 {
		t.Fatalf("corrupt seed must trigger re-download, hits=%d", *hits)
	}
	if !ValidSeedFile(bad) {
		t.Fatal("re-downloaded seed must validate")
	}
}

func TestValidateSeedBytesTruncated(t *testing.T) {
	good := validSRSBody(t)
	if err := ValidateSeedBytes(good); err != nil {
		t.Fatalf("valid seed rejected: %v", err)
	}
	if err := ValidateSeedBytes(good[:len(good)/2]); err == nil {
		t.Fatal("truncated seed must be rejected")
	}
	if err := ValidateSeedBytes(good[:100]); err == nil {
		t.Fatal("undersized seed must be rejected")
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
