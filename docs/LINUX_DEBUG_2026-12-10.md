# Linux debug report — 2026-12-10

Scope: the Linux desktop build (Fedora 44 / KDE Plasma / Wayland host,
installed `/opt/connective` v6.0) — backend, frontend lifecycle,
packaging/updater, plus the two user-reported symptoms:

1. **Logs section only ever shows “connectived listening …”**
2. **“Backend unavailable” after long runtimes** (with Retry, and
   “Lost connection to the backend. Restart the app.”)

All fixes below are in the working tree. **The installed `/opt`
v6.0 binaries are still the old build** — nothing here is live until
the app is rebuilt/reinstalled (or shipped via the updater, whose
health-check hole is fixed below). Testing was done against freshly
built binaries in isolated data dirs and network namespaces; the live
tunnel was never intentionally disconnected — see the disclosure in
§2.3.

---

## 1. Logs section frozen on the startup line — fixed

Three independent breaks, each sufficient on its own:

| # | Root cause | Evidence |
|---|---|---|
| L1 | The daemon **never wired its logger to the IPC `event.log` broadcast** (`Logger.SetSink` had zero callers in the daemon). The frontend's live `event.log` handler was dead code. | grep: `SetSink`/`EventLog` only defined, never called |
| L2 | The UI fetched logs **once at boot** (`refreshLogs()` in `boot()`); nothing re-fetched when opening the Logs page, and the fetch used the backend default `n=200`. A boot snapshot taken before any connect contains essentially the listening line — forever. | `refreshLogs` callers: boot paths only |
| L3 | The 2000-entry ring was **flood-evicted by sing-box DEBUG output** (~28 lines/s of per-connection INFO on a busy TUN): live ring held 1996/2000 `core:` DEBUG lines spanning ~70 s; real daemon entries survived ~1 minute. | live `logs.get` dump |

Fixes:

- Daemon: `wireLogSink()` broadcasts INFO+ entries as `event.log`
  (DEBUG stays pull-only so core noise can't flood socket/UI), and
  the same sink persists INFO+ entries to
  `<dataDir>/daemon.log.jsonl` (0600, capped rotation), seeded back
  into the ring at boot — history now survives daemon restarts and
  `logs.clear` truncates the file so cleared history can't resurrect.
- Core output is severity-classified (`logCoreLine`: sing-box
  ERROR/FATAL→ERROR, WARN→WARN, else DEBUG) and the generated desktop
  config now sets sing-box log level `warn`, so routine per-connection
  lines are never emitted into the ring at all.
- Frontend: `refreshLogs()` pulls the full ring (`n=2000`), the Logs
  page refreshes on open and on every sidebar revisit; live
  `event.log` appends cover the rest. (A manual refresh button was
  tried and removed the same day: it pixel-differed the design
  goldens, and open/revisit refresh covers the need.)
- Bonus: the Logs page no longer rebuilds on unrelated store events
  (stats ticks), and the app shell no longer rebuilds the whole tree
  per store notification (see §3, F2).

Verified: Go unit tests (sink broadcast INFO-only, persistence
round-trip/corrupt-tail/clear/perms, core-line classification, logger
seeding), new Dart tests (live append, full-ring pull, refresh-on-open,
no rebuild on unrelated changes by construction), and end-to-end in
the quit-verification lab (daemon.log.jsonl written by the real bundle
daemon).

## 2. “Backend unavailable” after long runtimes — mechanism proven, fixed

### 2.1 The chain (all links verified in code; links 1–3 reproduced)

1. **IPC supersede:** accepting a new client closed the existing one
   (`ipc.Server.serveConn`). Any short-lived client — the launcher's
   `socketAlive` probes, a scripted `e2e_ipc.py` call, a duplicate
   daemon's probe dial — **kicked the real UI off the socket**.
2. **Last-client grace suicide:** when that transient client
   disconnected, client count hit 0 with `hadClient=true`, so 3 s
   later the daemon shut itself (and the tunnel) down. A duplicate
   daemon launch was a perfect trigger: its probe dial superseded the
   UI, refused to start, and the live daemon then exited seconds
   later.
3. **No respawn path:** the UI's `reconnect()` only re-dialed the
   cached socket; the launcher `ensure()` (the only spawn path) ran
   at boot only. Dead daemon ⇒ Retry spins forever ⇒ the only fix was
   restarting the app — exactly what the error told the user.
4. **Death was also invisible while idle:** no `onDone`/`onError`
   handling, so a dead daemon left a frozen “connected” UI until the
   next user-triggered call failed.

### 2.2 Fixes

- IPC: multiple clients may attach concurrently (no supersede);
  stale registrations still self-clear via writer failure/Broadcast
  drop. Regression test: second client does not kick the first.
- Single-instance: duplicate check now reads the pidfile first
  (verified pid + `/proc` argv0 identity) and only falls back to a
  dial probe — a duplicate launch no longer touches the live socket.
  Verified live: duplicate refuses instantly (`already running
  (pid N)`), holder/UI client unaffected, daemon stays up.
- UI death visibility: transport drop surfaces via the events stream
  error → store marks backend dead immediately (no frozen state).
- **Self-heal:** on death the store auto-retries `reconnect()` with
  backoff (1s/2s/4s/8s/15s), and reconnect now respawns the daemon
  through `BackendLauncher.ensure()` when it's actually gone — the
  Retry button and the background loop share this path. Suppressed
  only during intentional quit. Covered by widget tests with a
  scripted dying/respawning daemon (incl. the quit-suppression case).
- Error copy updated: “…Restart the app” → “…Retrying automatically…”.

### 2.3 Disclosure about this investigation

The same supersede+grace mechanism (link 1–2) was triggered
repeatedly *by this debugging session's own read-only IPC probes*
(`state.get`/`logs.get` via `tests/e2e-lab/e2e_ipc.py`) against the
old installed daemon: its PID changed several times during the
session while the app kept running, and right now the app is up
**without a daemon** (no socket) because a probe disconnect armed
the 3 s grace after the last relaunch. On the installed 6.0 build,
Retry cannot respawn it — **one app restart restores service today**;
after installing this tree's build, the backend self-heals and
probes can no longer kick the UI. No further live-socket probes were
made after this was understood.

The exact trigger of the user's original long-runtime incidents
cannot be recovered — the old daemon kept logs only in memory, which
is itself fixed by §1 (persistent `daemon.log.jsonl`). Any short-lived
IPC client, a duplicate launch, or a transient socket error followed
by a user action could produce the observed banners through the chain
above; all are now closed.

## 3. Other findings fixed (broad sweep)

### Backend / men-with-sudo (privileged path)

| Sev | Finding | Fix |
|---|---|---|
| High | Cached sudo password as deputy: any socket client could set `corePath`/`helperPath` and get its binary sudo-run | Changing core/helper paths via `settings.update` now **clears the cached session password** (forces fresh user unlock); `TrustedBinary` hardened (resolved path, root-or-euid ownership, no group/world-write on file or parent, temp-dir check on resolved path); `singBoxPath`/`helperPath` snapshot settings under lock and the elevated core launch uses the already-trusted path instead of re-resolving unlocked |
| High | Boot stale-state reconciliation could never succeed on desktop Linux (runs before any password exists → infinite retry loop; a crashed kill-switch stayed enforced invisibly) | Retry reconciliation automatically after successful `auth.set` |
| High-Med | Kill switch `ct state established,related accept` let **pre-existing direct flows leak** for the whole session; delete+recreate apply had a fail-open window; `--tun` interpolated unvalidated into a root nft script | Established-accept scoped to VPN server endpoints (all states, ip:port only); atomic single-transaction re-apply (`flush`+rules in one `nft -f`); tun-name validation; LAN/link-local/CGNAT/multicast + DHCPv6 allows. Verified in a network namespace: create, flush-reapply, injection refusal, off |
| Med-High | Partial `bringUp` failures (TUN/routing/kill-switch verify) stranded applied kill-switch/TUN state on reconnect/failover paths | Every `bringUp` failure path now runs `cleanupApplied()` |
| Med-High | Network-change recovery could **resurrect a tunnel after explicit disconnect** (state checked before a ~55 s probe, never re-checked under `connMu`) | Re-check `Connected()` under `connMu` before reconnecting |
| Med | Disconnect reported success while the elevated core might still be alive | Disconnect verifies the last core PID is really gone (`processGone` + helper `stop-core`); a survivor returns an error instead of claiming “disconnected” |
| Med | Helper identity checks weak: substring cmdline PID-kill guard (an editor with `core.json` in argv qualified for root SIGKILL), `run-core` PATH-resolved any binary | `looksLikeCore` requires sing-box argv0 + `-c`; `run-core` requires an absolute sing-box path |
| Med | `core.json` (all credentials) created 0600 but a pre-existing looser file stayed loose; persisted forever; clash secret fell back to a constant on RNG failure | `writeSecretFile` enforces 0600 on every write; config deleted on disconnect/shutdown; RNG failure now fails the connect |
| Med-Low | Double PAM authentication per helper call (validate `-k` + real `-k`), `sudo` resolved via PATH (password-capture plant) | Real calls drop `-k` (validate immediately before authenticates; stdin password remains as fallback); sudo resolved to `/usr/bin/sudo` when present |
| Low-Med | `core.Manager` generation race on Stop→Start reuse (unlocked `m.done` reads, send-time channel evaluation); `hListServers`/`hListSubscriptions` marshaled live pointers after unlock (race) | Captured per-generation done channel under lock; list handlers return deep copies |
| Low | `CONNECTIVE_SOCK` honored by the UI but ignored by the daemon (misleading “not found” boots) | Daemon `SocketPath()` honors it (parent dir created) |
| Low | Data dir existing with loose perms was never tightened | `DataDir()` enforces 0700 on POSIX |

### Frontend lifecycle

| Sev | Finding | Fix |
|---|---|---|
| High | Whole-tree rebuild storm (live UI seen at ~38% CPU): entire `MaterialApp` wrapped in one store `ListenableBuilder`; all visited pages kept mounted and rebuilt per stats tick; traffic history mutated **during build** on every notification | Shell rebuilds only on navigation/theme/closing (theme via listener); sidebar subscribes itself; history sampling moved to a store listener keyed on stats-object identity; Logs page rebuilds only when log data changes |
| Med-High | Daemon death invisible while idle; Retry could never respawn (§2) | Death events mark dead instantly; auto-retry + launcher respawn (§2.2) |
| Med-High | Auth success retried `toggleConnection()` unconditionally — a server switch while connected became a disconnect; a second elevation demand during the open dialog was silently dropped (stranded, no prompt, no error) | Pending-retry now records the exact operation (connect/switch/reconnect); dialog re-checks `authRequired` after close and re-prompts |
| Med | `stopOwned()` SIGKILL escalation was dead code on Linux (`exitCode` throws for detached children — swallowed — so a SIGTERM-ignoring owned daemon survived quits) | PID polling with identity re-verification before SIGKILL (zombie-aware) |
| Med | Stale-endpoint cleanup SIGTERMed then instantly unlinked files and spawned a replacement (live endpoint unlink / duplicate daemon race) | Cleanup now waits (SIGTERM→SIGKILL escalation, identity-checked) before unlinking |
| Med | Linux pid identity was a whole-cmdline substring match (stale-pid reuse could SIGTERM/SIGKILL an unrelated process, e.g. an editor) | `/proc/<pid>/exe` (fallback argv0) must BE connectived |
| Med-Low | IPC framing decoded UTF-8 per chunk (`allowMalformed`): split multi-byte characters (Persian/emoji names, log lines) mojibaked permanently; unbounded buffer; double-connect leaked sockets; no connect timeout | Incremental `utf8.decoder` transform, buffer cap, previous socket retired on reconnect, 10 s connect timeout |
| Med-Low | No `/opt/connective` backend fallback; first-existing file won without exec checks | Install-root candidates added; POSIX exec-bit required |
| Low | Auth dialog: password field suggested/autocorrected, controller not cleared on success | `enableSuggestions/autocorrect: false`, cleared on success |

### Packaging / updater / CI

| Sev | Finding | Fix |
|---|---|---|
| High | Production update **health-check could never fail**: `--launch` was never passed, `result.json{ok:true}` was written before any check, and the only predicate (`Current()==version`) was tautological — a tree that activates but can't start strands the user with rollback unreachable | Real production smoke check: the updater runs the new tree's `connectived` against a throwaway data dir and requires an IPC ping answer **before** reporting success; failure rolls back and reports failure. Unix scope (Windows documented no-op). Also `checkTree` now requires helper+updater binaries |
| High (latent) | RPM `Version:` hardcoded 6.0; release guard never checked the spec — next non-6.0 tag would fail deep in rpmbuild | Release guard now fails by name on spec-version mismatch; payload smoke (`rpm -qlp`) asserts daemon + desktop entry |
| Med | `previous` rollback anchor became the target itself on same-version reinstall (rollback a no-op reporting success); fresh RPM installs have no anchor at all | Same-version activation keeps the existing anchor; `Rollback()` refuses anchor==current instead of fake-succeeding |
| Med | Spec described a polkit helper (actually: in-app sudo password for the helper, pkexec only for the updater) and declared neither `sudo`/`polkit`/`ip`/`nft` nor dropped two dead deps | Description corrected; `Requires: sudo polkit iproute nftables` added; dead `libayatana-appindicator-gtk3`/`systemd-libs` Requires removed; `BuildRequires: patchelf` (was silently optional) |
| Med | `StartupWMClass=connective` matched neither the desktop basename nor the runner's GApplication ID `dev.connective.connective` (Wayland app_id mismatch → generic icon/grouping) | Desktop file renamed `dev.connective.connective.desktop`, WMClass aligned (spec install/%files updated; `desktop-file-validate` clean except a Categories hint) |
| Med-Low | Root-written `result.json` could stay unreadable forever (chown failure swallowed; boot consumed only readable results) — one is sitting unreadable in the live data dir right now | `adoptOwner` falls back to 0644 (file carries no secrets); `reconcileBoot` unlinks an unreadable/corrupt result instead of leaking it across boots |
| Low-Med | Old version trees never pruned (~100+ MB per update forever) | Activation prunes final-release-shaped trees strictly older than the rollback anchor (current/anchor/prereleases/manual backups preserved) |
| Low | CI: no Linux runner compile check until release tags; sing-box downloads without `curl -f`; tray dev package installed for a tray that doesn't exist | `flutter build linux --debug` added to CI; `curl -sfL`; dead dev dep removed |
| — | Icons: PNG sizes verified correct; the 1254px JPEG installed into a PNG icon dir was dead weight; `connective.svg` is placeholder art | JPEG-master install removed; SVG deliberately not installed (would shadow the approved PNGs) |

## 4. Scenario matrix (what was actually run)

| Scenario | Result |
|---|---|
| `go vet` + full backend suite, `-race -count=1` (26 pkgs) | ✅ all pass (incl. new tests: log sink/persistence/seeding, core-line classify, multi-client IPC, pidfile single-instance, secret-file perms, updater smoke healthy/broken/rollback, same-version anchor/prune, helper argv guard). Two real bugs were caught by these tests mid-development (smoke-test channel deadlock in *test harness code path* — fixed; `[]byte` payload unmarshal in smoke ping — fixed) |
| Helper kill-switch in an isolated netns: create → flush-reapply atomicity → tun-injection refusal → off → rule listing | ✅ |
| `flutter analyze` | ✅ clean |
| Flutter targeted suites (log stream, backend launcher, recovery, auth, app, store lab) | ✅ pass (connect tests skip on this host by design: live `connective0` pollutes proxy-only routing verification) |
| Full `flutter test` | 85 pass / 4 skip / 15 golden failures — **golden failures are host font-rasterization differences** (untouched dialogs fail identically; 96 failure artifacts inspected). Not recaptured: repo history shows local recaptures from a different lab state poison CI. The Logs goldens additionally need recapture *in the CI/lab environment* for the new refresh button |
| `tests/e2e-30s.sh` (loopback-adapted copy in a netns: local probe/HTTP servers on a TEST-NET lo alias, holder IPC client, `--noproxy ''`) | ✅ PASS (connect → verified traffic → stats → disconnect → no leaked core). Adaptations were needed because the sandbox sets `no_proxy=127.0.0.1`, a 127.x probe target matches sing-box's direct rule, and sleeps exceed the daemon's 3 s last-client grace |
| `tests/e2e-failover-90s.sh` (same adaptations) | ✅ PASS (degraded → switched server → verified traffic). The stock script's poll loop breaks on the first `connected` poll, which can predate the first health tick — worth fixing upstream in the script itself |
| `scripts/verify_quit.sh --no-build` (netns + private D-Bus session; the live app otherwise owns the single-instance bus) | 4/5 PASS (disconnected+SIGTERM, connected+SIGTERM, connecting+SIGKILL, disconnected+SIGKILL). Scenario 5 (kill-switch quit) **substantively passed** — daemon+core exited and applied state cleaned — but its fake-helper assertion can't pass under `unshare -r` (uid-0 mapping makes the daemon take the elevated-direct path and use the real helper in-namespace; `helper.log` stays empty). Harness caveat, not a product failure |
| Duplicate daemon / probe / `CONNECTIVE_SOCK` (fresh binary, isolated dirs) | ✅ duplicate refuses by pidfile instantly; probe doesn't kick holder client; daemon survives probes while UI attached, exits by grace only after last client truly leaves; custom socket path honored |
| Logs end-to-end | ✅ live `event.log` broadcast (INFO only), boot seeding from `daemon.log.jsonl`, clear truncates, UI refresh-on-open — unit + lab + manual bundle runs |
| RPM build smoke (stub bundle in /tmp) | ✅ payload correct incl. renamed desktop entry; new Requires present; no unpackaged-files errors |
| Live install | ⚠️ still v6.0 pre-fix binaries; app currently running **without a daemon** (see §2.3) — one app restart restores service on the old build |

## 5. Not fixed / residual risks (deliberately left, with reasons)

- **Shutdown can hang on in-flight handlers** (`ipc.Close` waits for a
  `subscriptions.update` under a 5-minute budget; a second SIGTERM is
  swallowed by the single-read signal channel). Real but bounded by
  SIGKILL; needs a careful shutdown-semantics change.
- **sudo timestamp ticket isn't invalidated** on `auth.Clear()`/exit
  (no `sudo -k` on clear) — “dies with the daemon” is memory-only.
- **Updater staging trust window:** the daemon-staged tree sits
  user-writable while the elevated updater waits for app exit, then
  the smoke check executes the promoted `connectived` as root. Same-uid
  tampering in that window is the residual; needs a re-hash
  verification against the signed manifest before promotion.
- **TUN verification** accepts any pre-existing `connective0` device
  (stale/foreign owner false-positive) and routing verification is
  IPv4-only (IPv6 egress leak undetected; IPv6-only hosts can fail).
- **Linux sysproxy/firewall packages are stubs** — proxy-only mode
  silently does nothing for apps that don't read the mixed-port proxy
  explicitly (documented behavior, but worth a UI hint).
- **Frontend:** startup still blocks the first frame on backend I/O;
  `socketAlive` probes are still real client connects (now harmless
  with multi-client IPC); autostart via `launch_at_startup` ignores
  `XDG_CONFIG_HOME`/`Hidden=` and writes unquoted paths; no tray /
  minimize-to-tray (product decision — closing quits, by design);
  notifications are click-inert and icon-less on Linux; routing
  split-app picker probes only on first mount; dashboard still rebuilds
  per stats tick (needed for live rates) and the server list is still
  eagerly built (virtualizing it changes goldens — do it with a
  deliberate recapture in the lab environment).
- **Windows updater parity:** the daemon smoke check is Unix-only;
  Windows keeps the explicit `--launch` path (socket-path length makes
  a naive smoke false-fail valid trees).
- **Golden recapture** must be done in the CI/lab font environment,
  not on this host (the refresh-button change was reverted instead;
  see §1).

## 6. Bottom line

Both user-visible symptoms trace to the same architectural fault
lines — a logger that was never connected to its viewer, and a
daemon/UI lifecycle where any transient client could kill the daemon
and the UI could neither notice promptly nor restart it. All links
are fixed in-tree and covered by tests above. Install a build from
this tree (or ship it via updater/CI) to make it live; until then the
installed 6.0 remains vulnerable to §2, and after any daemon death it
needs one app restart (Retry only re-dials).
