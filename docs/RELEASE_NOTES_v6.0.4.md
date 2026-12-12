# Connective v6.0.4 — Iran Direct, merged servers panel, hourly update sign

Seventh stable release of Connective, the Flutter + Go + sing-box
desktop VPN client for Linux (Fedora / KDE Plasma / Wayland), with a
Windows x64 sidecar.

## What's new

- Iran Direct routing mode: Iranian sites and IPs go direct on your own connection with Shecan DNS while everything else goes through the VPN, one tap in Routing on desktop and Android (see docs/IRAN_DIRECT.md).
- Servers and Subscriptions are merged on the dashboard: each subscription is a collapsible section you expand to see its servers, with Update, Test all and Delete buttons beside its name.
- Update checks now run automatically every hour (with the usual backoff when checks fail), and a small animated sign on every tab tells you when a new version is ready, with an Update button and a dismiss cross.
- The Logs scrollbar actually scrolls now: the log list, dashboard server list and routing app list share one controller between list and scrollbar instead of the thumb dragging the page.
- Windows tray: closing the window exits the app, minimize goes to the tray when that setting is on, and the tray right-click menu offers Open, Connect or Disconnect and Exit.

<!-- manifest-notes: the block above (single-line bullets, no
     semicolons) is what release.yml feeds to `update-tool manifest
     --notes` and therefore what the in-app update dialog shows. -->

## Installation

```bash
sudo rpm -Uvh connective-6.0.4-1.fc44.x86_64.rpm
```

Or update from inside the app once installed (Settings → UPDATES).
Windows: download `Connective-6.0.4-windows-x64-setup.exe` from the release.

## Verify

The in-app updater refuses anything that is not Ed25519-signed
(`update-manifest.json.sig`, key `connective-release-1`) and checks the
SHA-256 of every artifact before it installs. By hand:

```bash
sha256sum full-6.0.4.zip   # must equal artifacts[0].sha256 in update-manifest.json
```

## Known limitations

- Iran Direct conflicts with the kill switch (its direct traffic would be blocked by the firewall, so the two refuse to combine).
- Rule-set data for Iran Direct downloads on first use and refreshes daily, with the on-disk seed carrying the session if a refresh fails.
- Routing changes take effect on the next reconnect (the dashboard offers the button).
