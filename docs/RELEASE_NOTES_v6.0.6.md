# Connective v6.0.6 — hardening pass

Hardening release of Connective, the Flutter + Go + sing-box
desktop VPN client for Linux (Fedora / KDE Plasma / Wayland), with a
Windows x64 sidecar and an Android prototype. No new features: this
pass fixes correctness, safety and reliability issues found by a
full audit of the TUN path, DNS/config generation, daemon, updater,
IPC, CI/release pipelines and UI state handling.

## What's fixed

- TUN and core startup: Android refuses to establish a TUN without DNS or an underlying network and throws when protect() fails, desktop connect has an overall budget and disconnect cancels an in-flight connect, and the Linux helper tracks the real core PID so stop never leaves a root core orphaned on the TUN.
- Kill switch is armed before the core starts on desktop and mobile, Windows killswitch rules allow the TUN's own addresses, and an Android lockdown status never claims protection it does not have.
- DNS and config generation: evaluate and respond rules are corroborated so a single bad answer cannot flip routing, unreachable servers no longer break whole auto groups, and unsupported crypto or flow values are rejected by name at save time.
- Auto mode and health: candidates are tried in order until one really connects, failover re-tests before switching, UDP-only protocols report inconclusive instead of unhealthy, and stale test results can no longer overwrite fresher ones.
- Settings conflicts are enforced honestly everywhere: split tunneling needs TUN mode, split only and Iran Direct refuse to combine, and the kill switch and split tunneling refuse to combine in both directions.
- System proxy mode now actually applies and restores the OS proxy setting, including after a crash.
- Daemon and IPC: handler panics are recovered, a second daemon cannot start over a live session, only same-user processes may speak IPC on Linux, and the sudo ticket is invalidated when the session credential is cleared.
- Updater: the staged tree is re-verified before promotion, Windows rollback anchors before the version flip, and a cancelled download stays cancelled. The Windows installer is x64-only and cleans up its autostart entry on uninstall.
- Release pipelines: one pinned versions file for every workflow, timeouts and concurrency guards everywhere, draft-first publishing with a completeness gate, and tool downloads verified by hash.
- Android and UI honesty: notifications request permission and surface failures, errors show on every tab, stale errors clear on success, success labels no longer claim work that only started, and MTU defaults to 1500.
- Security: log redaction matches on both platforms, subscription fetches are HTTPS-only with loopback exempt, cleartext traffic is off, release builds refuse debug signing, and IPC peer credentials are checked.

<!-- manifest-notes: the block above (single-line bullets, no
     semicolons) is what release.yml feeds to `update-tool manifest
     --notes` and therefore what the in-app update dialog shows. -->

## Installation

```bash
sudo rpm -Uvh connective-6.0.6-*.fc44.x86_64.rpm
```

Or update from inside the app once installed (Settings → UPDATES).
Windows: download `Connective-6.0.6-windows-x64-setup.exe` from the release.

## Verify

The in-app updater refuses anything that is not Ed25519-signed
(`update-manifest.json.sig`, key `connective-release-1`) and checks the
SHA-256 of every artifact before it installs. By hand:

```bash
sha256sum full-6.0.6.zip   # must equal artifacts[0].sha256 in update-manifest.json
```

## Known limitations

- Android remains a prototype: shell side-load builds only, no signed release APK is published with releases (see docs/ANDROID_PROTOTYPE.md).
- Localization infrastructure and core strings (en/fa) are in place, but most screens still carry hardcoded English strings.
- Routing changes take effect on the next reconnect (the dashboard offers the button).
