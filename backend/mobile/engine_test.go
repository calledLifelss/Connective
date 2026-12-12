package mobile

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
)

type fakeController struct {
	mu        sync.Mutex
	starts    int
	stops     int
	lastCfg   string
	protects  int
	startErr  error
	statsJSON string
}

func (f *fakeController) StartCore(configJSON string) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.starts++
	f.lastCfg = configJSON
	return f.startErr
}

func (f *fakeController) StopCore() error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.stops++
	return nil
}

func (f *fakeController) ProtectFd(fd int32) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.protects++
	return nil
}

func (f *fakeController) FetchStats() (string, error) {
	if f.statsJSON != "" {
		return f.statsJSON, nil
	}
	return `{"up":0,"down":0,"upTotal":0,"downTotal":0}`, nil
}

func openTestEngine(t *testing.T, c *fakeController) *Engine {
	t.Helper()
	e, err := Open(t.TempDir(), c)
	if err != nil {
		t.Fatal(err)
	}
	return e
}

func pointProbeAt(t *testing.T, e *Engine, url string) {
	t.Helper()
	raw, err := e.Handle("settings.get", "")
	if err != nil {
		t.Fatal(err)
	}
	var st map[string]any
	if err := json.Unmarshal([]byte(raw), &st); err != nil {
		t.Fatal(err)
	}
	st["connectionTestUrl"] = url
	e.mu.Lock()
	e.probeOverride = []string{url}
	e.mu.Unlock()
	buf, _ := json.Marshal(st)
	if _, err := e.Handle("settings.update", string(buf)); err != nil {
		t.Fatal(err)
	}
}

func TestConnectDisconnectLifecycle(t *testing.T) {
	// Local 204 probe: deterministic traffic verification without internet.
	probe := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusNoContent)
	}))
	defer probe.Close()

	c := &fakeController{}
	e := openTestEngine(t, c)
	pointProbeAt(t, e, probe.URL)

	if got := e.State(); got != "disconnected" {
		t.Fatalf("fresh engine must be disconnected (no boot auto-connect), got %q", got)
	}

	// Closed-port endpoint: TCP test fails fast, but AUTO still attempts
	// the only candidate (documented Rank behavior).
	link := "vless://11111111-1111-4111-8111-111111111111@127.0.0.1:1?security=none#local"
	raw, err := e.Handle("servers.add", `{"link":`+quote(link)+`}`)
	if err != nil {
		t.Fatal(err)
	}
	var added map[string]any
	_ = json.Unmarshal([]byte(raw), &added)
	id, _ := added["id"].(string)
	if id == "" {
		t.Fatalf("server add returned no id: %s", raw)
	}

	stateRaw, err := e.Handle("connection.connect", `{"serverId":"auto"}`)
	if err != nil {
		t.Fatal(err)
	}
	var st map[string]any
	_ = json.Unmarshal([]byte(stateRaw), &st)
	if st["state"] != "connected" {
		t.Fatalf("want connected, got %v", st["state"])
	}
	if c.starts != 1 {
		t.Fatalf("want exactly one core start, got %d", c.starts)
	}
	// The config handed to libbox must be Android-shaped.
	for _, banned := range []string{"process_name", "connective0", "interface_name", "strict_route"} {
		if strings.Contains(c.lastCfg, banned) {
			t.Fatalf("android config must not contain %q", banned)
		}
	}
	if !strings.Contains(c.lastCfg, `"auto_route": true`) {
		t.Fatal("android config must set auto_route so libbox reports routes to openTun")
	}
	// Event stream must show the real lifecycle, ending connected.
	events := e.PollEvents()
	if !strings.Contains(events, `"to":"connected"`) {
		t.Fatalf("event stream missing connected edge: %s", events)
	}

	// Stats come from the controller (clash API), not thin air.
	statsRaw, err := e.Handle("stats.get", "")
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(statsRaw, "durationMs") {
		t.Fatalf("stats.get missing duration: %s", statsRaw)
	}

	if _, err := e.Handle("connection.disconnect", ""); err != nil {
		t.Fatal(err)
	}
	if got := e.State(); got != "disconnected" {
		t.Fatalf("want disconnected, got %q", got)
	}
	if c.stops < 1 {
		t.Fatal("disconnect must stop the core")
	}
}

// TestStatsGetConcurrentWithHealthTick exercises the two writers/readers
// of the session counters: the 1 Hz UI poll and the background health
// loop. Run with -race; totals must also never go negative when the
// previous session's clash counters are reset.
func TestStatsGetConcurrentWithHealthTick(t *testing.T) {
	probe := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusNoContent)
	}))
	defer probe.Close()

	c := &fakeController{statsJSON: `{"up":10,"down":20,"upTotal":100,"downTotal":200}`}
	e := openTestEngine(t, c)
	pointProbeAt(t, e, probe.URL)
	link := "vless://11111111-1111-4111-8111-111111111111@127.0.0.1:1?security=none#local"
	if _, err := e.Handle("servers.add", `{"link":`+quote(link)+`}`); err != nil {
		t.Fatal(err)
	}
	if _, err := e.Handle("connection.connect", `{"serverId":"auto"}`); err != nil {
		t.Fatal(err)
	}
	defer func() { _, _ = e.Disconnect() }()

	var wg sync.WaitGroup
	wg.Add(2)
	go func() {
		defer wg.Done()
		for i := 0; i < 25; i++ {
			_ = e.statsGet()
		}
	}()
	go func() {
		defer wg.Done()
		for i := 0; i < 25; i++ {
			_ = e.healthTick()
		}
	}()
	wg.Wait()

	var st struct {
		UpTotal   int64 `json:"upTotal"`
		DownTotal int64 `json:"downTotal"`
	}
	if err := json.Unmarshal([]byte(e.statsGet()), &st); err != nil {
		t.Fatal(err)
	}
	if st.UpTotal < 0 || st.DownTotal < 0 {
		t.Fatalf("session totals went negative: up=%d down=%d", st.UpTotal, st.DownTotal)
	}
}

func TestTrafficVerificationFailureIsNotConnected(t *testing.T) {
	// Probe endpoint that refuses connections: connect must fail loudly
	// instead of showing fake "Connected".
	c := &fakeController{}
	e := openTestEngine(t, c)
	pointProbeAt(t, e, "http://127.0.0.1:1/nope")

	link := "vless://11111111-1111-4111-8111-111111111111@127.0.0.1:1?security=none#local"
	if _, err := e.Handle("servers.add", `{"link":`+quote(link)+`}`); err != nil {
		t.Fatal(err)
	}
	if _, err := e.Handle("connection.connect", `{"serverId":"auto"}`); err == nil {
		t.Fatal("connect with black-holed probe must fail")
	}
	if got := e.State(); got == "connected" {
		t.Fatal("must never report connected when no traffic flowed")
	}
}

func TestSettingsGuardrails(t *testing.T) {
	c := &fakeController{}
	e := openTestEngine(t, c)
	raw, err := e.Handle("settings.get", "")
	if err != nil {
		t.Fatal(err)
	}
	var st map[string]any
	_ = json.Unmarshal([]byte(raw), &st)
	st["autoConnect"] = true
	st["corePath"] = "/usr/bin/sing-box"
	st["helperPath"] = "/usr/bin/helper"
	st["splitMode"] = "bypass"
	st["splitApps"] = []string{"org.mozilla.firefox", "firefox"}
	buf, _ := json.Marshal(st)
	out, err := e.Handle("settings.update", string(buf))
	if err != nil {
		t.Fatal(err)
	}
	var back map[string]any
	_ = json.Unmarshal([]byte(out), &back)
	if back["autoConnect"] != false {
		t.Fatal("Android must force autoConnect off (no boot auto-connect)")
	}
	if back["corePath"] != "" || back["helperPath"] != "" {
		t.Fatal("Android must strip desktop core/helper paths")
	}
	gotApps, _ := back["splitApps"].([]any)
	if len(gotApps) != 1 || gotApps[0] != "org.mozilla.firefox" {
		t.Fatalf("desktop exe basenames must be dropped from split apps, got %v", gotApps)
	}
}

func TestRevokeAndLockdownHonesty(t *testing.T) {
	probe := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusNoContent)
	}))
	defer probe.Close()
	c := &fakeController{}
	e := openTestEngine(t, c)
	pointProbeAt(t, e, probe.URL)
	link := "vless://11111111-1111-4111-8111-111111111111@127.0.0.1:1?security=none#local"
	if _, err := e.Handle("servers.add", `{"link":`+quote(link)+`}`); err != nil {
		t.Fatal(err)
	}
	if _, err := e.Handle("connection.connect", `{"serverId":"auto"}`); err != nil {
		t.Fatal(err)
	}
	e.OnVpnRevoked()
	if got := e.State(); got != "connected" && got != "disconnected" {
		t.Fatalf("unexpected post-revoke state %q", got)
	}
	if got := e.State(); got != "disconnected" {
		t.Fatalf("revoke must leave disconnected, got %q", got)
	}
	raw, err := e.Handle("android.lockdown", "")
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(raw, "os-controlled") {
		t.Fatalf("lockdown must be honest about OS control: %s", raw)
	}
	if strings.Contains(raw, `"bypassAllowed":true`) {
		t.Fatalf("bypass must never be allowed: %s", raw)
	}
}

// Iran Direct mode round-trips through settings.update on Android
// and conflicts with the kill switch by name (shared settings rules).
func TestEngineIranDirectSettings(t *testing.T) {
	e := openTestEngine(t, &fakeController{})
	raw, err := e.Handle("settings.get", "")
	if err != nil {
		t.Fatal(err)
	}
	var st map[string]any
	if err := json.Unmarshal([]byte(raw), &st); err != nil {
		t.Fatal(err)
	}
	st["routingMode"] = "iran-direct"
	buf, _ := json.Marshal(st)
	out, err := e.Handle("settings.update", string(buf))
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(out, `"routingMode":"iran-direct"`) {
		t.Fatalf("iran-direct must persist on Android: %s", out)
	}
	if err := json.Unmarshal([]byte(out), &st); err != nil {
		t.Fatal(err)
	}
	st["killSwitch"] = true
	buf, _ = json.Marshal(st)
	if _, err := e.Handle("settings.update", string(buf)); err == nil ||
		!strings.Contains(err.Error(), "Iran Direct") {
		t.Fatalf("killswitch + iran-direct must be rejected by name, got %v", err)
	}
}

func TestUnknownMethodIsError(t *testing.T) {
	e := openTestEngine(t, &fakeController{})
	if _, err := e.Handle("update.check", ""); err == nil {
		t.Fatal("desktop updater methods must not exist on Android")
	}
	if _, err := e.Handle("nope.nope", ""); err == nil {
		t.Fatal("unknown methods must error")
	}
}

func quote(s string) string {
	buf, _ := json.Marshal(s)
	return string(buf)
}
