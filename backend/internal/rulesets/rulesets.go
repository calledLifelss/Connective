// Package rulesets owns the Iran rule-set data used by the
// "Iran Direct" routing mode (see docs/IRAN_DIRECT.md).
//
// Why .srs seeds on disk at all: a sing-box remote rule-set with no
// cache and no initial file is fatal at startup when the download
// fails ("initialize rule-set ... Get https://...: connection
// refused" — verified against sing-box 1.14.1). A connect must never
// brick because GitHub hiccuped at toggle time, so the daemon/mobile
// engine first seeds <dataDir>/rule-sets/*.srs over plain HTTPS
// (best-effort, direct). The generated core config then references
// the files as initial_path AND keeps the remote URL with a proxy
// http_client detour: with a seed present, update failures are
// non-fatal log errors and the seed carries the session; with no
// seed, the core's own via-proxy fetch is the fallback. The v2rayN
// guide this mode implements needed the same two files downloaded
// via the local proxy and copied into bin\srss by hand — here it is
// automatic.
package rulesets

import (
	"bytes"
	"compress/zlib"
	"context"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"
)

// Rule-set tags shared with configgen's route/DNS rules.
const (
	GeoIPIRTag   = "geoip-ir"
	GeoSiteIRTag = "geosite-ir"
)

// Source is one downloadable rule-set: sing-box tag, download URL and
// the on-disk seed filename under the rule-sets directory.
type Source struct {
	Tag  string
	URL  string
	File string
}

// IranSources are the upstream SagerNet binary rule-sets. Note the
// geosite file name upstream: sing-geosite ships the Iran category as
// geosite-category-ir.srs (there is no geosite-ir.srs there — it 404s);
// the local seed/base tag is geosite-ir.
var IranSources = []Source{
	{
		Tag:  GeoIPIRTag,
		URL:  "https://raw.githubusercontent.com/SagerNet/sing-geoip/rule-set/geoip-ir.srs",
		File: "geoip-ir.srs",
	},
	{
		Tag:  GeoSiteIRTag,
		URL:  "https://raw.githubusercontent.com/SagerNet/sing-geosite/rule-set/geosite-category-ir.srs",
		File: "geosite-ir.srs",
	},
}

// MinSeedBytes rejects obviously broken downloads (error pages, empty
// bodies) that would make sing-box fail decoding the seed. The real
// files today are ~13 KB (geoip-ir) and ~1.7 KB (geosite-ir); 512 B
// leaves generous headroom below both.
const MinSeedBytes = 512

// ValidateSeedBytes structurally validates one .srs seed: sing-box
// binary rule-set format is "SRS" magic + 0x01 version + a zlib
// stream (verified against the real upstream files). Size alone is
// NOT enough — an HTML error page or captive-portal body over 512 B
// used to be trusted as a seed forever, and sing-box then failed
// decoding it at startup, bricking every Iran-Direct connect until
// the file was deleted by hand. Truncated bodies fail the zlib
// completeness check; the decompressed cap bounds zip bombs.
func ValidateSeedBytes(body []byte) error {
	if len(body) < MinSeedBytes {
		return fmt.Errorf("rulesets: seed too small (%d bytes)", len(body))
	}
	if string(body[:3]) != "SRS" || body[3] != 0x01 {
		return fmt.Errorf("rulesets: seed missing SRS v1 magic")
	}
	zr, err := zlib.NewReader(bytes.NewReader(body[4:]))
	if err != nil {
		return fmt.Errorf("rulesets: seed zlib: %w", err)
	}
	defer zr.Close()
	n, err := io.Copy(io.Discard, io.LimitReader(zr, 64<<20))
	if err != nil {
		return fmt.Errorf("rulesets: seed zlib incomplete/corrupt: %w", err)
	}
	if n == 0 {
		return fmt.Errorf("rulesets: seed decompresses to nothing")
	}
	return nil
}

// ValidSeedFile reports whether path holds a structurally valid seed
// (configgen gates initial_path on this so a seed deleted/corrupted
// between Ensure and render can never brick the core).
func ValidSeedFile(path string) bool {
	body, err := os.ReadFile(path)
	if err != nil || len(body) > 32<<20 {
		return false
	}
	return ValidateSeedBytes(body) == nil
}

// Dir returns the rule-sets directory under a Connective data dir.
func Dir(dataDir string) string {
	return filepath.Join(dataDir, "rule-sets")
}

// Path returns the seed path for one source inside dir. The result is
// written into the sing-box config as initial_path, so it always uses
// forward slashes: on Windows filepath.Join would produce backslashes
// (and would mangle an Android "/data/..." dir in tests), while both
// sing-box and the Windows filesystem accept forward slashes.
func Path(dir string, s Source) string {
	return filepath.ToSlash(filepath.Join(dir, s.File))
}

// Ensure downloads any missing or INVALID seed files into dir.
// Existing structurally valid files are left untouched (the core
// refreshes them from the remote URL on every start); invalid ones
// are deleted and re-downloaded. A failed file does not stop the
// others; the returned error names every file that is still missing,
// so the caller can log it and proceed — the core's via-proxy fetch
// may still succeed.
func Ensure(ctx context.Context, dir string, sources []Source) error {
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return fmt.Errorf("rulesets: create dir: %w", err)
	}
	client := &http.Client{Timeout: 10 * time.Second}
	var missing []string
	for _, s := range sources {
		path := Path(dir, s)
		if ValidSeedFile(path) {
			continue
		}
		// Present-but-invalid (corrupt/truncated/HTML): remove it so
		// neither this run's config nor a later one can trip over it,
		// then fall through to a fresh download.
		_ = os.Remove(path)
		if err := download(ctx, client, s, path); err != nil {
			missing = append(missing, fmt.Sprintf("%s (%v)", s.File, err))
			// A stat-satisfying file was absent/unusable above, so
			// there is no stale seed to fall back on: also remove a
			// truncated leftover so a later run retries cleanly and
			// sing-box only WARNs about the missing initial file
			// instead of erroring on a corrupt one.
			_ = os.Remove(path)
		}
	}
	if len(missing) > 0 {
		return fmt.Errorf("rulesets: seed download failed for %s — the core will try downloading via the proxy instead", strings.Join(missing, "; "))
	}
	return nil
}

func download(ctx context.Context, client *http.Client, s Source, path string) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, s.URL, nil)
	if err != nil {
		return err
	}
	resp, err := client.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("GET %s: %s", s.URL, resp.Status)
	}
	body, err := io.ReadAll(io.LimitReader(resp.Body, 32<<20))
	if err != nil {
		return err
	}
	if err := ValidateSeedBytes(body); err != nil {
		return fmt.Errorf("GET %s: %w", s.URL, err)
	}
	tmp := path + ".tmp"
	if err := os.WriteFile(tmp, body, 0o644); err != nil {
		return err
	}
	if err := os.Rename(tmp, path); err != nil {
		_ = os.Remove(tmp)
		return err
	}
	return nil
}
