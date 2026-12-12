Name:           connective
Version:        6.0.4
Release:        1%{?dist}
Summary:        Modern desktop VPN client (Flutter + Go + sing-box)
License:        Apache-2.0 AND GPL-3.0-only
URL:            https://github.com/calledLifelss/Connective
Source0:        %{name}-%{version}.tar.gz

BuildArch:      x86_64
# No BuildRequires: patchelf is used opportunistically below (|| :)
# but declared deps break rpmbuild on Ubuntu CI runners, whose rpm
# DB cannot see dpkg-installed packages (observed live: release job
# failed "patchelf is needed" despite apt installing it).
# Prebuilt binaries (flutter AOT, Go, upstream sing-box): no debuginfo.
%global debug_package %{nil}
Requires:       gtk3
# Runtime tools the privileged helper and updater shell out to; the
# RPM must not install "successfully" on a system where connect then
# fails for lack of nft/ip/sudo/pkexec.
Requires:       sudo
Requires:       polkit
Requires:       iproute
Requires:       nftables

%description
Connective is a production-grade desktop VPN/proxy client: a Flutter UI
driving a Go backend over local IPC, supervising sing-box for proxying,
TUN, routing and DNS. Linux-first (Fedora/KDE/Wayland); the UI never
runs as root — privileged TUN/firewall operations go through a small
helper elevated with the user's own sudo password (asked once per
session in the app), and in-app updates elevate via polkit (pkexec).

Connective's own code is original. The bundled sing-box binary is
GPLv3 (Sagernet) with an additional naming condition; see
/usr/share/licenses/connective/ for notices and source pointers.

%prep
%autosetup -n %{name}-%{version}

%build
# Binaries arrive prebuilt (flutter build linux --release; go build).
# Nothing to compile here; layout is assembled in %%install.

%install
rm -rf %{buildroot}
# Versioned layout for the in-app updater: immutable per-version trees
# under versions/<ver>, `current` flipped atomically on update. The
# top-level names stay as symlinks so /usr/bin/connective and existing
# launchers keep working across updates.
install -d %{buildroot}/opt/connective/versions/%{version}
cp -a bundle/* %{buildroot}/opt/connective/versions/%{version}/
# Strip build-tree RPATHs baked into plugin .so files (flutter build
# artifact); the bundle resolves libs via $ORIGIN-relative layout.
for so in %{buildroot}/opt/connective/versions/%{version}/lib/*.so; do
  patchelf --remove-rpath "$so" 2>/dev/null || :
done
chmod 755 %{buildroot}/opt/connective/versions/%{version}/connective
chmod 755 %{buildroot}/opt/connective/versions/%{version}/connectived
chmod 755 %{buildroot}/opt/connective/versions/%{version}/connective-helper
chmod 755 %{buildroot}/opt/connective/versions/%{version}/connective-updater
chmod 755 %{buildroot}/opt/connective/versions/%{version}/sing-box
ln -s versions/%{version} %{buildroot}/opt/connective/current
for b in connective connectived connective-helper connective-updater sing-box; do
  ln -s current/$b %{buildroot}/opt/connective/$b
done

install -d %{buildroot}%{_bindir}
ln -s /opt/connective/connective %{buildroot}%{_bindir}/connective

# The desktop file basename must match the runner's GApplication ID
# (dev.connective.connective) or Wayland app_id matching fails and the
# shell shows a generic icon / broken window grouping.
install -D -m 644 packaging/dev.connective.connective.desktop \
  %{buildroot}%{_datadir}/applications/dev.connective.connective.desktop
for s in 16 32 48 64 128 256; do
  install -D -m 644 packaging/icons/connective-$s.png \
    %{buildroot}%{_datadir}/icons/hicolor/${s}x${s}/apps/connective.png
done
# (connective.svg is placeholder artwork — deliberately not installed;
# it would shadow the approved PNG set in icon lookups.)

install -d %{buildroot}%{_licensedir}/%{name}
install -m 644 LICENSE \
  %{buildroot}%{_licensedir}/%{name}/
install -m 644 packaging/THIRD_PARTY_NOTICES.md \
  %{buildroot}%{_licensedir}/%{name}/
install -m 644 packaging/LICENSE.sing-box \
  %{buildroot}%{_licensedir}/%{name}/
install -m 644 packaging/LICENSE.GPLv3 \
  %{buildroot}%{_licensedir}/%{name}/

%files
/opt/connective/
/usr/bin/connective
%{_datadir}/applications/dev.connective.connective.desktop
%{_datadir}/icons/hicolor/*/apps/connective.*
%license %{_licensedir}/%{name}/LICENSE
%license %{_licensedir}/%{name}/THIRD_PARTY_NOTICES.md
%license %{_licensedir}/%{name}/LICENSE.sing-box
%license %{_licensedir}/%{name}/LICENSE.GPLv3

# Stash the pre-transaction `current` target: the package ships
# current -> versions/%{version}, and replacing it during an RPM
# upgrade must not silently downgrade an install the in-app
# updater already advanced to a NEWER tree.
%pretrans
if [ -L /opt/connective/current ]; then
  readlink /opt/connective/current > /opt/connective/.prev-current 2>/dev/null || :
fi

%post
# Restore an updater-advanced newer tree the package install just
# shadowed (only when it is genuinely newer than the packaged
# version and its tree still exists).
if [ -f /opt/connective/.prev-current ]; then
  prev=$(cat /opt/connective/.prev-current 2>/dev/null)
  rm -f /opt/connective/.prev-current
  case "$prev" in
    versions/*)
      prevver=${prev#versions/}
      newest=$(printf '%s\n%s\n' "%{version}" "$prevver" | sort -V | tail -1)
      if [ "$newest" = "$prevver" ] && [ "$prevver" != "%{version}" ] && [ -d "/opt/connective/$prev" ]; then
        ln -sfn "$prev" /opt/connective/current
      fi
      ;;
  esac
fi
update-desktop-database %{_datadir}/applications >/dev/null 2>&1 || :
touch --no-create %{_datadir}/icons/hicolor >/dev/null 2>&1 || :
gtk-update-icon-cache -q %{_datadir}/icons/hicolor 2>/dev/null || :

%postun
update-desktop-database %{_datadir}/applications >/dev/null 2>&1 || :
touch --no-create %{_datadir}/icons/hicolor >/dev/null 2>&1 || :
gtk-update-icon-cache -q %{_datadir}/icons/hicolor 2>/dev/null || :
# Final erase only ($1 = 0): remove updater-added trees/pointers
# that are not owned by any package and would otherwise orphan
# under /opt/connective forever. User data lives outside
# /opt/connective and is untouched. Upgrades ($1 > 0) skip this.
if [ "$1" = "0" ]; then
  rm -rf /opt/connective/versions /opt/connective/staging \
         /opt/connective/current /opt/connective/previous \
         /opt/connective/connective /opt/connective/connectived \
         /opt/connective/connective-helper /opt/connective/connective-updater \
         /opt/connective/sing-box /opt/connective/.prev-current \
         /opt/connective/current.txt /opt/connective/previous.txt
  rmdir /opt/connective 2>/dev/null || :
fi

%changelog
* Sat Sep 26 2026 Connective Team - 6.0-1
- Dashboard rebuilt: content spans the full window width (the centered
  760px column is gone), status hero (state, protection, active
  server, connect), real traffic graph with wall-clock axis + hover
  readout + 5-minute history, filter chips/sort/favorites, explicit
  Auto-vs-manual selection, per-row Connect/Switch/Reconnect.
- Routing: edits surface a reconnect prompt instead of quietly taking
  effect only on next connect; kill-switch vs split-tunnel conflicts
  are refused; split lists capped at 200 with inline errors; DNS mode
  reaches the generated config; Global mode carries LAN traffic;
  applied TUN/kill-switch state persisted and reconciled at boot.
- Windows updater: arguments pre-quoted (installs under "Program
  Files" no longer fail silently), updater child watched so a declined
  UAC prompt reports a failure instead of hanging on "restarting",
  root-written result.json chowned to the data-dir owner.
- Update flow: cancel aborts staging, manual checks no longer hold the
  manager lock, whole-body download timeout removed, delta prunes
  files deleted upstream and refuses a wrong-version base, one broken
  GitHub release is skipped instead of failing every check, failure
  backoff clamped, release CI deltas against the exact Linux asset.
- Fixes: graph hover marker off by the 52px axis gutter, invented
  timestamps on the traffic axis, update "Try again" never resuming
  the download, routing banner cleared by a health flap, filter-specific
  ordering, sidebar initState call, Windows CI version guard that
  could never fail.
* Thu Sep 24 2026 Connective Team - 0.5.1-1
- Updater repair: pkexec spawn kept the updater binary (was asking
  pkexec to run "apply"), daemon-staged trees are promoted into the
  install root before activation, top-folder zips with dir entries
  strip correctly, Cancel works from restarting. 0.4.0 installs must
  take this RPM manually once; in-app updates work going forward.
- Windows CI fix: /proc-based app-inventory tests are Linux-gated so
  the Windows job (and its setup.exe upload) runs green again.
* Thu Sep 24 2026 Connective Team - 0.5.0-1
- Per-app split tunneling: bypass listed apps (direct) or VPN-only
  listed apps, running-apps-first picker (Routing page), process_name
  rules in the generated sing-box config, new apps.list IPC.
- Updater hardening: extraction size/file caps, boot-result validation,
  helper-runner guard, GitHub pagination + secondary rate limits.
* Thu Sep 24 2026 Connective Team - 0.4.0-1
- Consolidated UI: Servers and Subscriptions tabs folded into the
  dashboard (TUN switch, Update all, Add server, Import), restrained
  charcoal + green visual language, single server summary.
* Tue Sep 22 2026 Connective Team - 0.3.1-1
- Updater that finishes: daemon hands activation to a detached
  connective-updater (pkexec/UAC), app restarts into the new build,
  result announced at next boot. RPM adopts the versioned
  /opt/connective layout (versions/<ver> + current symlink).
* Tue Sep 22 2026 Connective Team - 0.3.0-1
- Stable 0.3.0: circular power connect button with orbit rings,
  traffic quota bar, concurrent IPC (no false backend-death on
  connect), per-call IPC timeouts, backend socket-path overrides.
* Mon Sep 22 2026 Connective Team - 0.3.0-0.beta.1
- Windows x64 prerelease train: Windows target, installer, updater.
* Mon Sep 21 2026 Connective Team - 0.2.1-0.test.1
- Updater test train: live GitHub provider, embedded release trust.
* Mon Sep 21 2026 Connective Team - 0.2.0-2
- Dashboard home redesign: connect + subscriptions + servers on one page,
  sticky connection bar, server selection, bundled country flags.
  Backend: state.get gains additive selectedServer field.
* Sun Sep 20 2026 Connective Team - 0.2.0-1
- Phase 4 desktop release: native build, IPC backend, sing-box 1.14.1.
