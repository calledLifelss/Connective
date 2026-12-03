import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../components/server_dialogs.dart';
import '../components/server_row.dart';
import '../components/subscription_card.dart';
import '../components/update_banner.dart';
import '../models/connection_state.dart';
import '../models/server.dart';
import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../utils/country.dart';
import '../widgets/common.dart';
import '../widgets/honey.dart';

/// Home: the everyday connection experience.
///
/// One vertical scroll: status hero (state → server → protection →
/// action → live stats) → VPN mode → server selection → servers.
/// A persistent compact connection bar fades in once the hero scrolls
/// away, so the Connect action is never lost. Pressing Connect uses
/// the manual selection (or AUTO) through the real backend, then
/// smoothly returns attention to the status hero.
class DashboardPage extends StatefulWidget {
  final AppStore store;

  const DashboardPage({super.key, required this.store});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final ScrollController _scroll = ScrollController();
  final List<double> _downHist = [];
  final List<double> _upHist = [];

  /// Sample times aligned with the rate histories: the graph's axis
  /// and hover readout label real moments, never a derived offset.
  final List<DateTime> _times = [];
  bool _showCompact = false;
  String _query = '';

  static const double _compactThreshold = 260;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    final show = _scroll.hasClients && _scroll.offset > _compactThreshold;
    if (show != _showCompact && mounted) {
      setState(() => _showCompact = show);
    }
  }

  /// Connect/disconnect through the real backend, then smoothly return
  /// attention to the status hero.
  Future<void> _connect() async {
    await widget.store.toggleConnection();
    if (!mounted || !_scroll.hasClients) return;
    await _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _backToTop() async {
    if (!mounted || !_scroll.hasClients) return;
    await _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  /// Content column: page padding only. The card stack stretches edge
  /// to edge so the dashboard fills the whole area right of the
  /// sidebar — same full-width scroll padding as the other pages.
  static const EdgeInsets _hPad =
      EdgeInsets.symmetric(horizontal: ConnectiveTheme.pad);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        const hPad = _hPad;
        _pushHistory(store);
        return Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              height: _showCompact ? 64 : 0,
              child: _showCompact
                  ? Padding(
                      padding: hPad.copyWith(top: 8, bottom: 2),
                      child: _CompactBar(
                        key: const Key('dash-compact-bar'),
                        store: store,
                        onConnect: _connect,
                        onTop: _backToTop,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            Expanded(
              child: CustomScrollView(
                key: const Key('dash-scroll'),
                controller: _scroll,
                // Generous cache so the toolbar controls stay mounted
                // alongside the hero on desktop viewports (avoids
                // lazy-build pop-in while scrolling; still lazy for
                // very long server lists).
                scrollCacheExtent: const ScrollCacheExtent.pixels(1000),
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: hPad.copyWith(top: 24),
                      child: PageHeader(
                        eyebrow: 'Connection',
                        title: 'Your private network',
                        subtitle:
                            'A single, quiet layer between you and the open internet.',
                        trailing: _DashboardActions(
                          store: store,
                          onQuery: (q) => setState(() => _query = q),
                        ),
                      ),
                    ),
                  ),
                  ..._banners(store, hPad),
                  // Update notice sits above the hero so a pending
                  // release is one of the first things the page says.
                  SliverToBoxAdapter(
                    child: UpdateBanner(store: store),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: hPad,
                      child: _ConnectionHero(
                          store: store,
                          onConnect: _connect,
                          downHist: _downHist,
                          upHist: _upHist,
                          times: _times),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: hPad.copyWith(top: 18),
                      child: _ServerToolbar(store: store),
                    ),
                  ),
                  ..._body(store, hPad),
                  const SliverToBoxAdapter(child: SizedBox(height: 24)),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  List<Widget> _banners(AppStore store, EdgeInsets hPad) {
    final out = <Widget>[];
    SliverToBoxAdapter wrap(Widget c) => SliverToBoxAdapter(
          child: Padding(
            padding: hPad.copyWith(bottom: 12),
            child: c,
          ),
        );
    // A foreign tunnel only conflicts with Connective's own TUN route
    // setup. In proxy-only mode (TUN disabled) there are no routes to
    // clash over, so don't scare the user with an irrelevant banner.
    if (store.settings.tunEnabled &&
        store.foreignTun.isNotEmpty &&
        !ConnectionStates.isConnected(store.connectionState)) {
      out.add(wrap(ToneBanner(
        icon: Icons.warning_amber_rounded,
        tone: ConnectiveTheme.warning,
        message:
            'Another VPN tunnel (${store.foreignTun.join(', ')}) is active. Connecting may conflict — the backend will fail safely rather than corrupt routes.',
      )));
    }
    if (!store.backendAlive) {
      out.add(wrap(ToneBanner(
        icon: Icons.cloud_off_outlined,
        tone: ConnectiveTheme.warning,
        message: 'Backend unavailable — showing last known state.',
        action: TextButton(
          onPressed: () => store.reconnect(),
          child: const Text('Retry'),
        ),
      )));
    }
    if (store.routingPendingReconnect) {
      out.add(wrap(ToneBanner(
        icon: Icons.settings_backup_restore,
        tone: ConnectiveTheme.info,
        message:
            'Routing changes are saved but not active yet — reconnect to apply them.',
        action: TextButton(
          key: const Key('routing-reconnect-button'),
          onPressed: store.reconnectToApply,
          child: const Text('Reconnect'),
        ),
      )));
    }
    if (store.lastError != null) {
      out.add(wrap(ErrorBanner(
        message: store.lastError!,
        onDismiss: store.dismissError,
      )));
    }
    return out;
  }

  /// Subscriptions + servers (or a flat filtered view), lazily built.
  List<Widget> _body(AppStore store, EdgeInsets hPad) {
    final pad = hPad;
    final q = _query.trim();
    final filtered = store.serverFilter != 'all' || q.isNotEmpty;
    if (filtered) {
      final results = store.applyServerView(store.servers, query: q);
      final filterLabel =
          store.serverFilter == 'all' ? '' : ' · ${store.serverFilter}';
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: pad.copyWith(top: 4),
            child: Text(
                '${results.length} result${results.length == 1 ? '' : 's'}${q.isNotEmpty ? ' for "$q"' : ''}$filterLabel',
                style: const TextStyle(
                    color: ConnectiveTheme.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w500)),
          ),
        ),
        if (results.isEmpty)
          SliverToBoxAdapter(
            child: EmptyState(
              icon: store.serverFilter == 'favorites'
                  ? Icons.star_border_rounded
                  : Icons.search_off_rounded,
              title: store.serverFilter == 'favorites'
                  ? 'No favorites yet. Star a server to pin it here.'
                  : 'No servers match.',
            ),
          )
        else
          SliverPadding(
            padding: pad.copyWith(top: 8),
            sliver: SliverList.builder(
              itemCount: results.length,
              addAutomaticKeepAlives: false,
              itemBuilder: (context, i) => StaggeredReveal(
                index: i,
                rise: 10,
                child: ServerRow(
                  key: ValueKey('dash-${results[i].id}'),
                  store: store,
                  server: results[i],
                  subscriptionName:
                      store.subscriptionName(results[i].subscriptionId),
                ),
              ),
            ),
          ),
      ];
    }

    final slivers = <Widget>[];
    for (var si = 0; si < store.subscriptions.length; si++) {
      final sub = store.subscriptions[si];
      final children = store.applyServerView(store.serversOf(sub.id));
      final expanded = store.isExpandedSub(sub.id);
      slivers.add(SliverToBoxAdapter(
        child: Padding(
          padding: pad.copyWith(top: 12),
          child: StaggeredReveal(
            index: si,
            child: _SubscriptionSection(store: store, subId: sub.id),
          ),
        ),
      ));
      slivers.add(SliverPadding(
        padding: pad,
        sliver: SliverList.builder(
          itemCount: expanded ? children.length : 0,
          addAutomaticKeepAlives: false,
          itemBuilder: (context, i) => StaggeredReveal(
            index: i,
            rise: 10,
            child: ServerRow(
              key: ValueKey('dash-${children[i].id}'),
              store: store,
              server: children[i],
            ),
          ),
        ),
      ));
    }
    final locals = store.applyServerView(store.localServers);
    if (locals.isNotEmpty) {
      slivers.add(SliverToBoxAdapter(
        child: Padding(
          padding: pad.copyWith(top: 12),
          child: const SectionHeader(title: 'Local servers'),
        ),
      ));
      slivers.add(SliverPadding(
        padding: pad,
        sliver: SliverList.builder(
          itemCount: locals.length,
          addAutomaticKeepAlives: false,
          itemBuilder: (context, i) => StaggeredReveal(
            index: i,
            rise: 10,
            child: ServerRow(
              key: ValueKey('dash-${locals[i].id}'),
              store: store,
              server: locals[i],
            ),
          ),
        ),
      ));
    }
    if (store.subscriptions.isEmpty && locals.isEmpty) {
      slivers.add(const SliverToBoxAdapter(
        child: EmptyState(
          icon: Icons.public_off_outlined,
          title: 'No servers yet. Add a subscription to load servers.',
          body: 'Subscriptions keep your server list fresh automatically.',
        ),
      ));
    }
    return slivers;
  }

  void _pushHistory(AppStore store) {
    _downHist.add(store.stats.downRate.toDouble());
    _upHist.add(store.stats.upRate.toDouble());
    _times.add(DateTime.now());
    // Keep a few minutes of samples for hover inspection; the graph
    // renders the last windowSec samples.
    if (_downHist.length > 300) {
      _downHist.removeRange(0, _downHist.length - 300);
      _upHist.removeRange(0, _upHist.length - 300);
      _times.removeRange(0, _times.length - 300);
    }
  }
}

/// Compact persistent connection bar: pinned above the dashboard
/// scroll, visible once the status hero scrolls away. Same backend
/// action, same state — never a second competing control.
class _CompactBar extends StatelessWidget {
  final AppStore store;
  final Future<void> Function() onConnect;
  final Future<void> Function() onTop;

  const _CompactBar(
      {super.key,
      required this.store,
      required this.onConnect,
      required this.onTop});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final state = store.connectionState;
        final connected = ConnectionStates.isConnected(state);
        final busy = ConnectionStates.isBusy(state);
        final flagServer =
            connected ? store.activeServer : store.selectedServer;
        final flagCode = flagServer == null
            ? null
            : countryCodeOf(
                country: flagServer.country,
                displayName: flagServer.displayName);
        return SurfaceCard(
          radius: 14,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              _StateDot(state: state, size: 8),
              const SizedBox(width: 10),
              if (flagCode != null || flagServer != null)
                CountryFlag(code: flagCode, width: 20, height: 15),
              if (flagCode != null || flagServer != null)
                const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: [
                    Text(ConnectionStates.label(state),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            height: 1.15)),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text('· ${_targetLine(store)}',
                          maxLines: 1,
                          style: const TextStyle(
                              color: ConnectiveTheme.textSecondary,
                              fontSize: 12,
                              height: 1.15),
                          overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.arrow_upward, size: 16),
                tooltip: 'Back to status',
                onPressed: onTop,
              ),
              const SizedBox(width: 4),
              SizedBox(
                height: 34,
                child: connected
                    ? OutlinedButton(
                        key: const Key('dash-compact-connect'),
                        onPressed: busy ? null : onConnect,
                        child: const Text('Disconnect'),
                      )
                    : FilledButton(
                        key: const Key('dash-compact-connect'),
                        onPressed: busy ? null : onConnect,
                        child: busy
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Connect'),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Status hero: the single most prominent block on the page.
///
/// Hierarchy: state → server + latency → protection → action, with
/// technical details (protocol, selection mode) secondary. Live
/// traffic follows below a divider inside the same card so the page
/// stays flat instead of stacking nested panels.
class _ConnectionHero extends StatelessWidget {
  final AppStore store;
  final Future<void> Function() onConnect;
  final List<double> downHist;
  final List<double> upHist;
  final List<DateTime> times;

  const _ConnectionHero(
      {required this.store,
      required this.onConnect,
      required this.downHist,
      required this.upHist,
      required this.times});

  @override
  Widget build(BuildContext context) {
    final state = store.connectionState;
    final connected = ConnectionStates.isConnected(state);
    final secured = connected && state != ConnectionStates.degraded;
    final busy = ConnectionStates.isBusy(state);
    final selected = store.selectedServer;
    final shown = connected ? store.activeServer : store.connectTarget;
    final lat = shown != null && shown.latencyMs >= 0
        ? '  ·  ${shown.latencyLabel}'
        : '';
    final stamp = secured
        ? 'PROTECTED'
        : connected
            ? 'LIMITED'
            : 'NOT PROTECTED';
    final stampColor = secured
        ? ConnectiveTheme.success
        : connected
            ? ConnectiveTheme.warning
            : ConnectiveTheme.textMuted;

    return SurfaceCard(
      key: const Key('dash-connection-expanded'),
      padding: EdgeInsets.zero,
      glow: connected,
      rim: secured,
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF211B14), Color(0xFF15120E)],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -90,
            top: -110,
            width: 340,
            height: 340,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      (connected
                              ? ConnectiveTheme.accent
                              : ConnectiveTheme.info)
                          .withValues(alpha: connected ? 0.14 : 0.05),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(builder: (context, box) {
                  final stacked = box.maxWidth < 620;
                  final identity = Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _ConnectionOrb(
                        state: state,
                        busy: busy,
                        onTap: busy ? null : onConnect,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    ConnectionStates.label(state),
                                    style: const TextStyle(
                                      fontSize: 27,
                                      fontWeight: FontWeight.w700,
                                      height: 1.08,
                                      letterSpacing: -0.7,
                                      color: ConnectiveTheme.textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                StatusBadge(label: stamp, color: stampColor),
                              ],
                            ),
                            const SizedBox(height: 7),
                            if (shown != null)
                              _HeroServerLine(server: shown, latencySuffix: lat)
                            else if (store.autoMode)
                              const Row(
                                children: [
                                  Icon(Icons.autorenew,
                                      size: 14,
                                      color: ConnectiveTheme.textSecondary),
                                  SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                        'AUTO — best server is picked automatically',
                                        style: TextStyle(
                                            color:
                                                ConnectiveTheme.textSecondary,
                                            fontSize: 12.5)),
                                  ),
                                ],
                              )
                            else
                              const Text('Manual — selection unavailable',
                                  style: TextStyle(
                                      color: ConnectiveTheme.textSecondary,
                                      fontSize: 12.5)),
                            if (shown != null) ...[
                              const SizedBox(height: 3),
                              Text(
                                shown.compactInfo,
                                style: const TextStyle(
                                    fontSize: 11,
                                    letterSpacing: 0.3,
                                    color: ConnectiveTheme.textMuted),
                              ),
                            ],
                            const SizedBox(height: 9),
                            Row(
                              children: [
                                Icon(Icons.shield_outlined,
                                    size: 13,
                                    color: connected
                                        ? stampColor
                                        : ConnectiveTheme.textMuted),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    connected
                                        ? 'Traffic is protected through tunnel'
                                        : 'Traffic is not protected',
                                    style: TextStyle(
                                        fontSize: 11.5,
                                        color: connected
                                            ? stampColor
                                            : ConnectiveTheme.textSecondary),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(child: _ModeCaption(store: store)),
                                const SizedBox(width: 10),
                                _TunSection(store: store),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                  final action = _ConnectAction(
                    state: state,
                    connected: connected,
                    busy: busy,
                    onConnect: onConnect,
                  );
                  if (stacked) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        identity,
                        const SizedBox(height: 18),
                        action,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: identity),
                      const SizedBox(width: 22),
                      action,
                    ],
                  );
                }),
                if (connected &&
                    selected != null &&
                    selected.id != store.activeServerId) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Selected: ${selected.displayName} — press Connect to switch.',
                    style: const TextStyle(
                        color: ConnectiveTheme.accent, fontSize: 12),
                  ),
                ],
                if (!connected && busy) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Working — please wait…',
                    style: TextStyle(
                        color: ConnectiveTheme.textSecondary, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 18),
                Container(
                  height: 1,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      ConnectiveTheme.border.withValues(alpha: 0),
                      ConnectiveTheme.border,
                      ConnectiveTheme.border.withValues(alpha: 0),
                    ]),
                  ),
                ),
                const SizedBox(height: 14),
                _LiveStats(
                    store: store,
                    downHist: downHist,
                    upHist: upHist,
                    times: times),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConnectAction extends StatelessWidget {
  final String state;
  final bool connected;
  final bool busy;
  final Future<void> Function() onConnect;

  const _ConnectAction({
    required this.state,
    required this.connected,
    required this.busy,
    required this.onConnect,
  });

  @override
  Widget build(BuildContext context) {
    final button = SizedBox(
      width: 178,
      height: 44,
      child: connected
          ? OutlinedButton(
              key: const Key('connect-button'),
              onPressed: busy ? null : onConnect,
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.link_off, size: 15),
                    SizedBox(width: 7),
                    Text('Disconnect'),
                  ],
                ),
              ),
            )
          : FilledButton(
              key: const Key('connect-button'),
              onPressed: busy ? null : onConnect,
              child: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(
                            ConnectiveTheme.onAccent),
                      ),
                    )
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.bolt_rounded, size: 17),
                          const SizedBox(width: 6),
                          Text(state == ConnectionStates.error
                              ? 'Retry'
                              : 'Connect'),
                        ],
                      ),
                    ),
            ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        button,
        const SizedBox(height: 6),
        Text(
          connected ? 'Close the tunnel' : 'Open a secure tunnel',
          style:
              const TextStyle(fontSize: 10, color: ConnectiveTheme.textMuted),
        ),
      ],
    );
  }
}

class _ConnectionOrb extends StatefulWidget {
  final String state;
  final bool busy;
  final Future<void> Function()? onTap;

  const _ConnectionOrb({required this.state, required this.busy, this.onTap});

  @override
  State<_ConnectionOrb> createState() => _ConnectionOrbState();
}

class _ConnectionOrbState extends State<_ConnectionOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  bool _hover = false;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 7),
    )..repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final connected = ConnectionStates.isConnected(state);
    final degraded = state == ConnectionStates.degraded;
    final error = state == ConnectionStates.error;
    final ring = connected
        ? (degraded ? ConnectiveTheme.warning : ConnectiveTheme.success)
        : error
            ? ConnectiveTheme.danger
            : widget.busy
                ? ConnectiveTheme.accent
                : ConnectiveTheme.border;
    return Semantics(
      button: true,
      label: connected ? 'Disconnect' : 'Connect',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap == null ? null : () => widget.onTap!(),
          child: AnimatedScale(
            scale: _hover ? 1.035 : 1,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: SizedBox(
              width: 94,
              height: 94,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedBuilder(
                    animation: _c,
                    builder: (context, _) => CustomPaint(
                      size: const Size.square(94),
                      painter: OrbitPainter(
                        angle: _c.value * 6.28318,
                        color: (connected || widget.busy)
                            ? ring
                            : ring.withValues(alpha: 0.35),
                        stroke: connected || widget.busy ? 1.5 : 1,
                      ),
                    ),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 420),
                    curve: Curves.easeOutCubic,
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          (connected ? ConnectiveTheme.accent : ring)
                              .withValues(alpha: connected ? 0.20 : 0.06),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 380),
                    curve: Curves.easeOutCubic,
                    width: 66,
                    height: 66,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: connected
                            ? [
                                ConnectiveTheme.accent.withValues(alpha: 0.34),
                                ConnectiveTheme.surfaceHigh,
                              ]
                            : [
                                ConnectiveTheme.surfaceHigh,
                                ConnectiveTheme.surface,
                              ],
                      ),
                      border: Border.all(
                        color: ring.withValues(alpha: 0.75),
                        width: 1.4,
                      ),
                      boxShadow: [
                        if (connected)
                          BoxShadow(
                            color:
                                ConnectiveTheme.accent.withValues(alpha: 0.20),
                            blurRadius: 26,
                            spreadRadius: 1,
                          ),
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.38),
                          blurRadius: 16,
                          offset: const Offset(0, 7),
                        ),
                      ],
                    ),
                    child: Center(
                      child: widget.busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                    ConnectiveTheme.accent),
                              ),
                            )
                          : Icon(
                              Icons.power_settings_new_rounded,
                              size: 27,
                              color: connected
                                  ? ConnectiveTheme.accent
                                  : ConnectiveTheme.textSecondary,
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroServerLine extends StatelessWidget {
  final Server server;
  final String latencySuffix;

  const _HeroServerLine({required this.server, required this.latencySuffix});

  @override
  Widget build(BuildContext context) {
    final code =
        countryCodeOf(country: server.country, displayName: server.displayName);
    return Row(
      children: [
        CountryFlag(code: code, width: 24, height: 17),
        const SizedBox(width: 8),
        Expanded(
          child: RichText(
            overflow: TextOverflow.ellipsis,
            text: TextSpan(
              style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: ConnectiveTheme.textPrimary),
              children: [
                TextSpan(text: server.displayName),
                TextSpan(
                  text: latencySuffix,
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: ConnectiveTheme.textSecondary,
                      fontFeatures: [FontFeature.tabularFigures()]),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Quiet selection caption: never restates the server facts, only the
/// mode. Keeps the legacy "SELECTED" / "Use Auto" / "AUTO" strings
/// the tests and users rely on.
class _ModeCaption extends StatelessWidget {
  final AppStore store;
  const _ModeCaption({required this.store});

  @override
  Widget build(BuildContext context) {
    if (store.autoMode) {
      return const Row(
        children: [
          Icon(Icons.autorenew, size: 13, color: ConnectiveTheme.textMuted),
          SizedBox(width: 6),
          Expanded(
            child: Text('via AUTO selection',
                style:
                    TextStyle(color: ConnectiveTheme.textMuted, fontSize: 12)),
          ),
        ],
      );
    }
    return const Row(
      children: [
        SizedBox(
          width: 6,
          height: 6,
          child: DecoratedBox(
            decoration: BoxDecoration(
                color: ConnectiveTheme.success, shape: BoxShape.circle),
          ),
        ),
        SizedBox(width: 6),
        Text('SELECTED',
            style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
                color: ConnectiveTheme.success)),
        SizedBox(width: 6),
        Expanded(
          child: Text('Manual selection',
              style: TextStyle(color: ConnectiveTheme.textMuted, fontSize: 12),
              overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }
}

/// Live traffic: four quiet metric tiles and a breathing graph.
class _LiveStats extends StatelessWidget {
  final AppStore store;
  final List<double> downHist;
  final List<double> upHist;
  final List<DateTime> times;

  const _LiveStats(
      {required this.store,
      required this.downHist,
      required this.upHist,
      required this.times});

  @override
  Widget build(BuildContext context) {
    final s = store.stats;
    final session = ConnectiveTheme.total(s.downTotal + s.upTotal);
    final tiles = <Widget>[
      _StatTile(
        label: 'Down',
        icon: Icons.arrow_downward_rounded,
        value: ConnectiveTheme.rate(s.downRate),
        tone: ConnectiveTheme.accent,
        semantic: 'download rate',
      ),
      _StatTile(
        label: 'Up',
        icon: Icons.arrow_upward_rounded,
        value: ConnectiveTheme.rate(s.upRate),
        tone: ConnectiveTheme.info,
        semantic: 'upload rate',
      ),
      _StatTile(
        label: 'Session',
        icon: Icons.storage_outlined,
        value: session,
        tone: ConnectiveTheme.success,
        semantic: 'session total',
      ),
      _StatTile(
        label: 'Time',
        icon: Icons.schedule_rounded,
        value: ConnectiveTheme.duration(s.durationMs),
        tone: ConnectiveTheme.warning,
        semantic: 'connection duration',
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.show_chart_rounded,
                size: 13, color: ConnectiveTheme.accent),
            const SizedBox(width: 6),
            const Text('LIVE TRAFFIC',
                style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.35,
                    color: ConnectiveTheme.textSecondary)),
            const SizedBox(width: 12),
            Container(
              height: 1,
              width: 22,
              color: ConnectiveTheme.border,
            ),
            const Spacer(),
            const _LiveDot(),
          ],
        ),
        const SizedBox(height: 11),
        LayoutBuilder(builder: (context, box) {
          if (box.maxWidth < 480) {
            final w = (box.maxWidth - 8) / 2;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tile in tiles) SizedBox(width: w, child: tile),
              ],
            );
          }
          return Row(
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: tiles[i]),
              ],
            ],
          );
        }),
        const SizedBox(height: 14),
        TrafficGraph(
          down: downHist,
          up: upHist,
          times: times,
          downLabel: ConnectiveTheme.rate(s.downRate),
          upLabel: ConnectiveTheme.rate(s.upRate),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final String value;
  final Color tone;
  final String semantic;

  const _StatTile({
    required this.label,
    required this.icon,
    required this.value,
    required this.tone,
    required this.semantic,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label $semantic',
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
        decoration: BoxDecoration(
          color: ConnectiveTheme.background.withValues(alpha: 0.30),
          borderRadius: BorderRadius.circular(11),
          border:
              Border.all(color: ConnectiveTheme.border.withValues(alpha: 0.65)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: tone.withValues(alpha: 0.09),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(icon, size: 11, color: tone),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label.toUpperCase(),
                    style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: ConnectiveTheme.textMuted),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.15),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: Text(
                value,
                key: ValueKey(value),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                    fontFeatures: [FontFeature.tabularFigures()],
                    color: ConnectiveTheme.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveDot extends StatefulWidget {
  const _LiveDot();
  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1600))
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(begin: 1.0, end: 0.35).animate(_c),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                  color: ConnectiveTheme.success, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          const Text('LIVE',
              style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                  color: ConnectiveTheme.success)),
        ],
      ),
    );
  }
}

/// VPN mode as a compact, animated inline control beside the
/// connection mode caption. The full explanation lives in the
/// tooltip so the hero stays focused on status and action.
class _TunSection extends StatelessWidget {
  final AppStore store;

  const _TunSection({required this.store});

  @override
  Widget build(BuildContext context) {
    final tun = store.settings.tunEnabled;
    return Tooltip(
      message:
          'TUN mode captures all device traffic into the VPN tunnel (full-tunnel). When off, only proxied app traffic uses the VPN. Applies on the next connect.',
      preferBelow: false,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.fromLTRB(10, 3, 3, 3),
        decoration: BoxDecoration(
          color: tun
              ? ConnectiveTheme.success.withValues(alpha: 0.10)
              : ConnectiveTheme.surfaceElevated.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
              color: tun
                  ? ConnectiveTheme.success.withValues(alpha: 0.34)
                  : ConnectiveTheme.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              tun ? Icons.shield_rounded : Icons.swap_horiz_rounded,
              size: 13,
              color: tun ? ConnectiveTheme.success : ConnectiveTheme.textMuted,
            ),
            const SizedBox(width: 5),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Text(
                tun ? 'TUN' : 'PROXY',
                key: ValueKey(tun),
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                  color:
                      tun ? ConnectiveTheme.success : ConnectiveTheme.textMuted,
                ),
              ),
            ),
            const SizedBox(width: 2),
            SizedBox(
              height: 28,
              child: Transform.scale(
                scale: 0.74,
                child: Switch(
                  key: const Key('dash-tun-toggle'),
                  value: tun,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: (v) => store
                      .updateSettings(store.settings.copyWith(tunEnabled: v)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Server management toolbar: selection mode, section label +
/// Update all, compact search, filter chips + sort, and the entry
/// points (subscription / manual server / share-link import).
/// Page-level command cluster: search plus the four management
/// actions that used to live below the hero. Keeping them in the
/// header means they stay reachable in short windows and give the
/// page a clear, premium action area.
class _DashboardActions extends StatelessWidget {
  final AppStore store;
  final ValueChanged<String> onQuery;

  const _DashboardActions({required this.store, required this.onQuery});

  @override
  Widget build(BuildContext context) {
    final updating = store.updatingSubs.values.any((v) => v);
    final baseStyle = IconButton.styleFrom(
      minimumSize: const Size(40, 40),
      backgroundColor: ConnectiveTheme.surfaceHigh.withValues(alpha: 0.75),
      foregroundColor: ConnectiveTheme.textSecondary,
      side: BorderSide(color: ConnectiveTheme.border.withValues(alpha: 0.85)),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ConnectiveTheme.radiusSmall)),
    );
    Widget action({
      required Key key,
      required String tooltip,
      required IconData icon,
      required VoidCallback? onPressed,
      bool primary = false,
    }) {
      return Tooltip(
        message: tooltip,
        child: IconButton(
          key: key,
          tooltip: tooltip,
          onPressed: onPressed,
          style: primary
              ? IconButton.styleFrom(
                  minimumSize: const Size(40, 40),
                  backgroundColor: ConnectiveTheme.accent,
                  foregroundColor: ConnectiveTheme.onAccent,
                  shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(ConnectiveTheme.radiusSmall)),
                )
              : baseStyle,
          icon: Icon(icon, size: 19),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 218,
          height: 40,
          child: SearchBar(
            key: const Key('dash-search'),
            hintText: 'Search servers…',
            leading: const Icon(Icons.search_rounded, size: 18),
            onChanged: onQuery,
            padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 12)),
            elevation: const WidgetStatePropertyAll(0),
          ),
        ),
        action(
          key: const Key('dash-add-subscription'),
          tooltip: 'Add subscription',
          icon: Icons.add_rounded,
          primary: true,
          onPressed: () => showSubscriptionDialog(context, store, null),
        ),
        action(
          key: const Key('dash-add-server'),
          tooltip: 'Add server',
          icon: Icons.dns_outlined,
          onPressed: () => showServerEditor(context, store, null),
        ),
        action(
          key: const Key('dash-import-server'),
          tooltip: 'Import from link',
          icon: Icons.link_rounded,
          onPressed: () => showImportDialog(context, store),
        ),
        action(
          key: const Key('dash-update-all'),
          tooltip: 'Update all subscriptions',
          icon: updating ? Icons.sync_rounded : Icons.sync_rounded,
          onPressed: store.subscriptions.isEmpty || updating
              ? null
              : () => store.updateSubscriptions(),
        ),
      ],
    );
  }
}

class _ServerToolbar extends StatelessWidget {
  final AppStore store;

  const _ServerToolbar({required this.store});

  static const _filters = [
    ('all', 'All'),
    ('healthy', 'Healthy'),
    ('favorites', 'Favorites'),
    ('fastest', 'Fastest'),
    ('recent', 'Recently used'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Servers',
          count: '${store.servers.length} total',
        ),
        SurfaceCard(
          padding: const EdgeInsets.all(12),
          child: LayoutBuilder(builder: (context, constraints) {
            final sort = _SortMenu(store: store);
            final filters = Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (value, label) in _filters)
                  _FilterChip(
                    label: label,
                    selected: store.serverFilter == value,
                    onTap: () => store.setServerFilter(value),
                  ),
              ],
            );
            if (constraints.maxWidth < 520) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  filters,
                  const SizedBox(height: 10),
                  Align(alignment: Alignment.centerRight, child: sort),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: filters),
                const SizedBox(width: 8),
                sort,
              ],
            );
          }),
        ),
        const SizedBox(height: 12),
        const SectionHeader(title: 'Server selection'),
        Tooltip(
          message: 'Choose how Connective picks a server',
          child: HoneySegment<bool>(
            items: const [
              HoneySegmentItem(false, 'Manual', Icons.touch_app_outlined),
              HoneySegmentItem(true, 'Auto', Icons.autorenew_rounded),
            ],
            selected: store.autoMode,
            onChanged: (auto) {
              if (auto) {
                store.selectServer('auto');
              } else {
                final s = store.selectedServer ?? store.activeServer;
                if (s != null) store.selectServer(s.id);
              }
            },
          ),
        ),
        const SizedBox(height: 7),
        if (store.autoMode)
          const Text(
            'AUTO — Connective will choose an appropriate server.',
            style:
                TextStyle(fontSize: 11.5, color: ConnectiveTheme.textSecondary),
          )
        else
          Row(
            children: [
              Expanded(
                child: Text(
                  store.selectedServer != null
                      ? 'Manual — ${store.selectedServer!.displayName} will be used.'
                      : 'Manual — select a server below.',
                  style: const TextStyle(
                      fontSize: 11.5, color: ConnectiveTheme.textSecondary),
                ),
              ),
              TextButton(
                onPressed: () => store.selectServer('auto'),
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Use Auto'),
              ),
            ],
          ),
      ],
    );
  }
}

class _FilterChip extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip(
      {required this.label, required this.selected, required this.onTap});

  @override
  State<_FilterChip> createState() => _FilterChipState();
}

class _FilterChipState extends State<_FilterChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              gradient: selected
                  ? LinearGradient(colors: [
                      ConnectiveTheme.accent.withValues(alpha: 0.18),
                      ConnectiveTheme.accent.withValues(alpha: 0.06),
                    ])
                  : null,
              color: selected
                  ? null
                  : _hover
                      ? ConnectiveTheme.surfaceHigh
                      : ConnectiveTheme.surfaceElevated,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                  color: selected
                      ? ConnectiveTheme.accent.withValues(alpha: 0.42)
                      : _hover
                          ? ConnectiveTheme.border
                          : ConnectiveTheme.borderSubtle),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected) ...[
                  Container(
                    width: 4,
                    height: 4,
                    decoration: const BoxDecoration(
                        color: ConnectiveTheme.accent, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 5),
                ],
                Text(
                  widget.label,
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected
                          ? ConnectiveTheme.accent
                          : ConnectiveTheme.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SortMenu extends StatelessWidget {
  final AppStore store;
  const _SortMenu({required this.store});

  @override
  Widget build(BuildContext context) {
    final current = switch (store.serverSort) {
      'name' => 'Name',
      'load' => 'Load',
      _ => 'Latency',
    };
    return PopupMenuButton<String>(
      key: const Key('dash-sort'),
      tooltip: 'Sort servers',
      onSelected: (v) => store.setServerSort(v),
      itemBuilder: (context) => const [
        PopupMenuItem(value: 'latency', child: Text('Latency')),
        PopupMenuItem(value: 'name', child: Text('Name')),
        PopupMenuItem(value: 'load', child: Text('Load / status')),
      ],
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: ConnectiveTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: ConnectiveTheme.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Sort',
                style:
                    TextStyle(fontSize: 11, color: ConnectiveTheme.textMuted)),
            const SizedBox(width: 6),
            Text(current,
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: ConnectiveTheme.textPrimary)),
            const SizedBox(width: 4),
            const Icon(Icons.unfold_more_rounded,
                size: 14, color: ConnectiveTheme.textMuted),
          ],
        ),
      ),
    );
  }
}

/// Subscription grouping header: account-style summary (name,
/// server count, usage, expiry, quota bar) with refresh + manage.
/// Tapping the name row collapses the server list underneath.
class _SubscriptionSection extends StatelessWidget {
  final AppStore store;
  final String subId;

  const _SubscriptionSection({required this.store, required this.subId});

  @override
  Widget build(BuildContext context) {
    final sub = store.subscriptions.firstWhere((s) => s.id == subId);
    return SubscriptionHeader(store: store, sub: sub);
  }
}

String _targetLine(AppStore store) {
  final connected = ConnectionStates.isConnected(store.connectionState);
  if (connected) {
    final a = store.activeServer;
    if (a == null) return 'Connected';
    final lat = a.latencyMs >= 0 ? ' · ${a.latencyLabel}' : '';
    return '${a.displayName}$lat';
  }
  if (!store.autoMode) {
    final s = store.selectedServer;
    if (s != null) return 'Selected: ${s.displayName}';
    return 'Manual';
  }
  return 'Auto';
}

class _StateDot extends StatelessWidget {
  final String state;
  final double size;

  const _StateDot({required this.state, required this.size});

  @override
  Widget build(BuildContext context) {
    final Color c;
    if (ConnectionStates.isConnected(state)) {
      c = state == ConnectionStates.degraded
          ? ConnectiveTheme.warning
          : ConnectiveTheme.success;
    } else if (ConnectionStates.isBusy(state)) {
      c = ConnectiveTheme.info;
    } else if (state == ConnectionStates.error) {
      c = ConnectiveTheme.danger;
    } else {
      c = ConnectiveTheme.textMuted;
    }
    return Semantics(
      label: 'State: ${ConnectionStates.label(state)}',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: c,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(color: c.withValues(alpha: 0.35), blurRadius: 6),
          ],
        ),
      ),
    );
  }
}
