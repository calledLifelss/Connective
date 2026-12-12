package update

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"sort"
	"strconv"
	"strings"
	"time"
)

// Release asset contract: the manifest (self-contained signature) plus
// an optional detached signature copy for external verifiers.
const (
	GitHubManifestAsset = "update-manifest.json"
	GitHubSigAsset      = "update-manifest.json.sig"
)

// DefaultAPIBase is the public GitHub API. Tests override it.
const DefaultAPIBase = "https://api.github.com"

// ErrNotConfigured is returned until repository identity is wired.
var ErrNotConfigured = fmt.Errorf("update: github provider not configured (no repository yet)")

// GitHubProvider serves releases from GitHub Releases. Reads are
// anonymous by default (public repository); Token is optional and comes
// only from the operator environment, never from the app or repo.
type GitHubProvider struct {
	Owner string
	Repo  string
	// APIBase overrides the API root (tests). Empty = DefaultAPIBase.
	APIBase string
	// Client performs HTTP (default: 30s timeout). Never logs Token.
	Client *http.Client
	// Token is an optional bearer token (empty = anonymous).
	Token string
}

// RateLimitError signals GitHub throttling; managers render it calmly
// and back off instead of alarming the user.
type RateLimitError struct {
	Reset time.Time
}

func (e *RateLimitError) Error() string {
	if e.Reset.IsZero() {
		return "update: github request limit reached, trying again later"
	}
	return fmt.Sprintf("update: github request limit reached, retry after %s",
		e.Reset.Format(time.RFC3339))
}

// IsRateLimit reports whether err is throttling (wrapped errors
// included — callers annotate with %w).
func IsRateLimit(err error) bool {
	var e *RateLimitError
	return errors.As(err, &e)
}

func (p GitHubProvider) apiBase() string {
	if p.APIBase != "" {
		return strings.TrimSuffix(p.APIBase, "/")
	}
	return DefaultAPIBase
}

func (p GitHubProvider) client() *http.Client {
	if p.Client != nil {
		return p.Client
	}
	return &http.Client{Timeout: 30 * time.Second}
}

// Name for logs (identity only, never credentials).
func (p GitHubProvider) Name() string {
	if p.Owner == "" || p.Repo == "" {
		return "github:(unconfigured)"
	}
	return "github:" + p.Owner + "/" + p.Repo
}

// ghRelease mirrors the subset of the GitHub release API we consume.
type ghRelease struct {
	TagName     string    `json:"tag_name"`
	Prerelease  bool      `json:"prerelease"`
	Draft       bool      `json:"draft"`
	PublishedAt time.Time `json:"published_at"`
	Body        string    `json:"body"`
	Assets      []ghAsset `json:"assets"`
}

type ghAsset struct {
	Name               string `json:"name"`
	BrowserDownloadURL string `json:"browser_download_url"`
	Size               int64  `json:"size"`
}

// Check discovers the newest applicable release: channel-appropriate,
// versioned, carrying a valid manifest matching platform/arch/minimum.
// Releases that cannot serve an update are skipped, newest first.
func (p GitHubProvider) Check(ctx context.Context, q Query) (*Release, error) {
	if p.Owner == "" || p.Repo == "" {
		return nil, ErrNotConfigured
	}
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	rels, err := p.listReleases(ctx)
	if err != nil {
		return nil, err
	}
	// Highest version first, not first-created: the API orders by
	// creation date, so a later-created backport (or an equal
	// desktop-only release) shadowed a genuinely newer version
	// further down the list and Check returned the first
	// applicable release instead of the newest.
	sort.SliceStable(rels, func(i, j int) bool {
		vi, ei := tagVersion(rels[i].TagName)
		vj, ej := tagVersion(rels[j].TagName)
		if ei != nil || ej != nil {
			return ei == nil && ej != nil // parseable versions first
		}
		pi, _ := ParseVersion(vi)
		pj, _ := ParseVersion(vj)
		return pi.Compare(pj) > 0
	})
	var skipped []string
	var hardErrs []error
	for _, r := range rels {
		if r.Draft {
			continue
		}
		if q.Channel == ChannelStable && r.Prerelease {
			continue // stable users never see prereleases
		}
		ver, err := tagVersion(r.TagName)
		if err != nil {
			skipped = append(skipped, r.TagName+" (untagged version)")
			continue
		}
		newer, err := IsNewerThan(q.CurrentVersion, ver)
		if err != nil || !newer {
			continue // older, same, or unparsable current
		}
		rel, rerr := p.releaseFrom(ctx, r, q)
		if rerr != nil {
			// One broken or unreachable release must not block every
			// check forever: skip it and keep looking (an older but
			// still applicable release beats a permanent StateFailed
			// for every user until the newest release is fixed).
			if IsNoUpdate(rerr) {
				skipped = append(skipped, r.TagName+" ("+rerr.Error()+")")
				continue
			}
			if IsRateLimit(rerr) || ctx.Err() != nil {
				return nil, rerr // throttling/cancel: no point scanning on
			}
			hardErrs = append(hardErrs, rerr)
			skipped = append(skipped, r.TagName+" ("+rerr.Error()+")")
			continue
		}
		return rel, nil
	}
	if len(rels) == 0 {
		return nil, ErrNoUpdate("no releases published")
	}
	// Everything that could have served this query failed outright:
	// surface the failure (it still backs off) instead of claiming the
	// user is up to date. Any benign skip means "no applicable release".
	if len(hardErrs) > 0 && len(hardErrs) == len(skipped) {
		return nil, hardErrs[0]
	}
	reason := "no applicable release"
	if len(skipped) > 0 {
		reason = "skipped: " + strings.Join(skipped, "; ")
	}
	return nil, ErrNoUpdate(reason)
}

// manifestCandidates prefers a platform-specific manifest
// (update-manifest-windows.json) and falls back to the shared
// update-manifest.json. Linux behavior is unchanged: it keeps reading
// the shared file (also published as update-manifest-linux.json by
// tooling that wants symmetry, which the lookup tolerates).
func manifestCandidates(platform string) []string {
	names := []string{"update-manifest-" + platform + ".json", GitHubManifestAsset}
	if platform == PlatformLinux {
		names = append(names, "update-manifest-linux.json")
	}
	seen := map[string]bool{}
	var out []string
	for _, n := range names {
		if !seen[n] {
			seen[n] = true
			out = append(out, n)
		}
	}
	return out
}

// releaseFrom validates one release's manifest and resolves artifacts.
func (p GitHubProvider) releaseFrom(ctx context.Context, r ghRelease, q Query) (*Release, error) {
	manURL := ""
	var sigURL string
	byName := map[string]ghAsset{}
	for _, a := range r.Assets {
		byName[a.Name] = a
	}
	for _, want := range manifestCandidates(q.Platform) {
		if a, ok := byName[want]; ok && a.BrowserDownloadURL != "" {
			manURL = a.BrowserDownloadURL
			if s, ok := byName[want+".sig"]; ok {
				sigURL = s.BrowserDownloadURL
			} else if s, ok := byName[GitHubSigAsset]; ok {
				sigURL = s.BrowserDownloadURL
			}
			break
		}
	}
	if manURL == "" {
		return nil, ErrNoUpdate("missing " + GitHubManifestAsset)
	}
	raw, err := p.getBytes(ctx, manURL, 1<<20)
	if err != nil {
		return nil, err
	}
	sm, err := ParseSignedManifest(raw)
	if err != nil {
		return nil, fmt.Errorf("update: release %s: %w", r.TagName, err)
	}
	if err := MatchQuery(sm.Manifest, q); err != nil {
		return nil, err
	}
	// Detached signature, when published, must agree with the embedded
	// one; a stale/foreign .sig fails closed.
	if sigURL != "" {
		sigRaw, err := p.getBytes(ctx, sigURL, 64*1024)
		if err != nil {
			return nil, fmt.Errorf("update: release %s sig: %w", r.TagName, err)
		}
		if strings.TrimSpace(string(sigRaw)) != strings.TrimSpace(sm.Signature) {
			return nil, fmt.Errorf("update: release %s: detached signature mismatch", r.TagName)
		}
	}
	// Resolve relative artifact references against release assets.
	fixed := sm.Manifest
	for i, a := range fixed.Artifacts {
		if strings.Contains(a.URL, "://") {
			continue
		}
		name := a.URL
		if name == "" {
			name = a.Filename
		}
		asset, ok := byName[name]
		if !ok || asset.BrowserDownloadURL == "" {
			return nil, fmt.Errorf("update: release %s: asset %q missing", r.TagName, name)
		}
		fixed.Artifacts[i].URL = asset.BrowserDownloadURL
	}
	sm.Manifest = fixed
	return &Release{Manifest: *sm, Source: p.Name() + "@" + r.TagName}, nil
}

// OpenArtifact streams a manifest artifact by filename (release asset)
// or absolute URL.
func (p GitHubProvider) OpenArtifact(ctx context.Context, a Artifact) (io.ReadCloser, error) {
	if p.Owner == "" || p.Repo == "" {
		return nil, ErrNotConfigured
	}
	if !strings.Contains(a.URL, "://") {
		return nil, fmt.Errorf("update: github provider needs resolved URLs (run Check first)")
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, a.URL, nil)
	if err != nil {
		return nil, err
	}
	p.auth(req)
	resp, err := p.client().Do(req)
	if err != nil {
		return nil, fmt.Errorf("update: asset fetch: %w", err)
	}
	if resp.StatusCode != http.StatusOK {
		resp.Body.Close()
		if rl := rateLimit(resp); rl != nil {
			return nil, rl
		}
		return nil, fmt.Errorf("update: asset server returned %s", resp.Status)
	}
	return resp.Body, nil
}

// listReleases fetches the release index (newest first from the API),
// following GitHub pagination (Link rel="next") up to a bounded number
// of pages so repos with >100 releases still resolve older updates.
func (p GitHubProvider) listReleases(ctx context.Context) ([]ghRelease, error) {
	u := fmt.Sprintf("%s/repos/%s/%s/releases?per_page=100", p.apiBase(), p.Owner, p.Repo)
	var all []ghRelease
	for page := 0; page < 5; page++ {
		if err := ctx.Err(); err != nil {
			return nil, err
		}
		pageRels, next, err := p.fetchReleasePage(ctx, u)
		if err != nil {
			return nil, err
		}
		all = append(all, pageRels...)
		if next == "" {
			return all, nil
		}
		u = next
	}
	return all, nil
}

// fetchReleasePage fetches one release index page, returning the parsed
// releases plus the Link rel="next" URL ("" when last).
func (p GitHubProvider) fetchReleasePage(ctx context.Context, u string) ([]ghRelease, string, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, u, nil)
	if err != nil {
		return nil, "", err
	}
	req.Header.Set("Accept", "application/vnd.github+json")
	p.auth(req)
	resp, err := p.client().Do(req)
	if err != nil {
		return nil, "", fmt.Errorf("update: releases fetch: %w", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		if rl := rateLimit(resp); rl != nil {
			return nil, "", rl
		}
		if resp.StatusCode == http.StatusNotFound {
			return nil, "", fmt.Errorf("update: repository %s/%s not found", p.Owner, p.Repo)
		}
		return nil, "", fmt.Errorf("update: releases API returned %s", resp.Status)
	}
	limited, err := io.ReadAll(io.LimitReader(resp.Body, 4<<20))
	if err != nil {
		return nil, "", err
	}
	var rels []ghRelease
	if err := json.Unmarshal(limited, &rels); err != nil {
		return nil, "", fmt.Errorf("update: bad releases response: %w", err)
	}
	return rels, parseNextLink(resp.Header.Get("Link")), nil
}

// parseNextLink extracts the URL with rel="next" from a GitHub Link
// header ("" when absent). Malformed segments are ignored.
func parseNextLink(header string) string {
	for _, seg := range strings.Split(header, ",") {
		parts := strings.Split(seg, ";")
		if len(parts) < 2 {
			continue
		}
		urlPart := strings.TrimSpace(parts[0])
		if !strings.HasPrefix(urlPart, "<") || !strings.HasSuffix(urlPart, ">") {
			continue
		}
		isNext := false
		for _, param := range parts[1:] {
			if strings.TrimSpace(param) == `rel="next"` {
				isNext = true
				break
			}
		}
		if isNext {
			return strings.TrimSuffix(strings.TrimPrefix(urlPart, "<"), ">")
		}
	}
	return ""
}

// getBytes fetches a small document with a size cap.
func (p GitHubProvider) getBytes(ctx context.Context, url string, max int64) ([]byte, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return nil, err
	}
	p.auth(req)
	resp, err := p.client().Do(req)
	if err != nil {
		return nil, fmt.Errorf("update: fetch: %w", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		if rl := rateLimit(resp); rl != nil {
			return nil, rl
		}
		return nil, fmt.Errorf("update: server returned %s", resp.Status)
	}
	raw, err := io.ReadAll(io.LimitReader(resp.Body, max+1))
	if err != nil {
		return nil, err
	}
	if int64(len(raw)) > max {
		return nil, fmt.Errorf("update: document exceeds %d bytes", max)
	}
	return raw, nil
}

func (p GitHubProvider) auth(req *http.Request) {
	if p.Token != "" {
		req.Header.Set("Authorization", "Bearer "+p.Token)
	}
}

// rateLimit maps throttling responses to a typed error the manager
// renders calmly. 429 is always throttling; 403 needs corroboration
// (zero quota or an explicit Retry-After, covering secondary limits).
func rateLimit(resp *http.Response) error {
	if resp.StatusCode != http.StatusForbidden && resp.StatusCode != 429 {
		return nil
	}
	if resp.StatusCode == http.StatusTooManyRequests {
		// 429: throttled regardless of quota headers.
	} else if resp.Header.Get("X-RateLimit-Remaining") == "0" {
		// Primary limit exhausted.
	} else if resp.Header.Get("Retry-After") != "" {
		// Secondary limit with backoff hint.
	} else {
		return nil
	}
	var reset time.Time
	if n, err := strconv.ParseInt(resp.Header.Get("X-RateLimit-Reset"), 10, 64); err == nil && n > 0 {
		reset = time.Unix(n, 0)
	} else if s, err := strconv.ParseInt(strings.TrimSpace(resp.Header.Get("Retry-After")), 10, 64); err == nil && s > 0 {
		reset = time.Now().Add(time.Duration(s) * time.Second)
	}
	return &RateLimitError{Reset: reset}
}

// tagVersion strips a leading v ("v0.2.1" → 0.2.1).
func tagVersion(tag string) (string, error) {
	t := strings.TrimSpace(tag)
	t = strings.TrimPrefix(t, "v")
	t = strings.TrimPrefix(t, "V")
	if _, err := ParseVersion(t); err != nil {
		return "", err
	}
	return t, nil
}
