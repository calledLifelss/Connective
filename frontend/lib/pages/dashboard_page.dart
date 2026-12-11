import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../components/server_dialogs.dart';
import '../components/server_row.dart';
import '../components/subscription_card.dart';
import '../components/update_banner.dart';
import '../models/connection_state.dart';
import '../models/server.dart';
import '../models/stats.dart';
import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../utils/country.dart';
import '../widgets/common.dart';

/// Home: the everyday connection experience.
///
/// One vertical scroll: status card (state → server → protection →
/// action → live traffic → chart), then the servers section
/// (management, selection mode, subscriptions and local servers).
/// A compact connection bar is pinned above the scroll once the
/// connection card scrolls away, so the Connect action is never lost.
class DashboardPage extends StatefulWidget {
  final AppStore store;

  const DashboardPage({super.key, required this.store});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final ScrollController _scroll = ScrollController();
  final TextEditingController _search = TextEditingController();
  final List<double> _downHist = [];
  final List<double> _upHist = [];

  /// Sample times aligned with the rate histories: the graph's axis
  /// and hover readout label real moments, never a derived offset.
  final List<DateTime> _times = [];
  bool _showCompact = false;
  String _query = '';

  static const double _compactThreshold = 260;

  /// Last stats object sampled into the graph history. Sampling is
  /// driven by a store listener on stats-object identity — previously
  /// _pushHistory ran inside build, so EVERY store notification (log
  /// line, server health, …) appended a bogus graph sample and mutated
  /// state mid-build.
  TrafficStats? _lastSampledStats;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    widget.store.addListener(_sampleFromStore);
    _sampleFromStore(); // seed the first point, as the first build did
  }

  void _sampleFromStore() {
    final stats = widget.store.stats;
    if (identical(stats, _lastSampledStats)) return;
    _lastSampledStats = stats;
    _pushHistory(widget.store);
  }

  @override
  void dispose() {
    widget.store.removeListener(_sampleFromStore);
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onScroll() {
    final show = _scroll.hasClients && _scroll.offset > _compactThreshold;
    if (show != _showCompact && mounted) {
      setState(() => _showCompact = show);
    }
  }

  /// Connect/disconnect through the real backend, then smoothly return
  /// attention to the connection card.
  Future<void> _connect() async {
    await widget.store.toggleConnection();
    if (!mounted || !_scroll.hasClients) return;
    _scroll.jumpTo(0);
  }

  void _backToTop() {
    if (!mounted || !_scroll.hasClients) return;
    _scroll.jumpTo(0);
  }

  /// One full-width section inside the shared page scaffold; only the
  /// vertical gap varies (24 between groups, 12/8 for follow-ups).
  /// Horizontal framing (24px padding, 840 column) lives in
  /// [CPageScaffold] and must not be repeated here.
  SliverToBoxAdapter _section(Widget child, {double top = 24}) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: EdgeInsets.only(top: top),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final conflict = store.settings.tunEnabled &&
            store.foreignTun.isNotEmpty &&
            !ConnectionStates.isConnected(store.connectionState);
        return CPageScaffold(
          title: 'Connection',
          child: Column(
            children: [
              // Fades/slides once when the scroll threshold is crossed; it is
              // never driven by the live scroll offset. The Align collapse
              // keeps the bar out of the layout while it is hidden.
              AnimatedSize(
                duration:
                    ConnectiveMotion.dur(context, ConnectiveMotion.stickyBar),
                curve: ConnectiveMotion.standard,
                alignment: Alignment.topCenter,
                clipBehavior: Clip.hardEdge,
                child: ClipRect(
                  child: Align(
                    alignment: Alignment.topCenter,
                    heightFactor: _showCompact ? 1 : 0,
                    child: AnimatedOpacity(
                      opacity: _showCompact ? 1 : 0,
                      duration: ConnectiveMotion.dur(
                          context, ConnectiveMotion.stickyBar),
                      curve: ConnectiveMotion.standard,
                      child: _CompactBar(
                        key: const Key('dash-compact-bar'),
                        store: store,
                        onConnect: _connect,
                        onTop: _backToTop,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: CustomScrollView(
                  key: const Key('dash-scroll'),
                  controller: _scroll,
                  // Generous cache so toolbar controls stay mounted
                  // alongside the connection card on desktop viewports
                  // (avoids lazy-build pop-in while scrolling; still lazy
                  // for very long server lists).
                  scrollCacheExtent: const ScrollCacheExtent.pixels(1000),
                  slivers: [
                    ..._notices(store, conflict: conflict),
                    if (store.updateAvailable)
                      _section(UpdateBanner(store: store),
                          top: ConnectiveTheme.s12),
                    _section(
                      _ConnectionCard(
                        key: const Key('dash-connection-expanded'),
                        store: store,
                        onConnect: _connect,
                        downHist: _downHist,
                        upHist: _upHist,
                        times: _times,
                      ),
                      top: conflict ? 16 : 24,
                    ),
                    _section(
                      _ServersToolbar(
                        store: store,
                        controller: _search,
                        onQuery: (q) => setState(() => _query = q),
                      ),
                      top: ConnectiveTheme.s24,
                    ),
                    ..._body(store),
                    const SliverToBoxAdapter(
                        child: SizedBox(height: ConnectiveTheme.s24)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _notices(AppStore store, {required bool conflict}) {
    final out = <Widget>[];
    if (conflict) {
      out.add(_section(
        CExpandIn(
          child: _Notice(
            icon: Icons.warning_amber_rounded,
            tone: _NoticeTone.warning,
            message:
                'Another VPN tunnel (${store.foreignTun.join(', ')}) is active. Connecting may conflict — the backend will fail safely rather than corrupt routes.',
          ),
        ),
      ));
    }
    if (!store.backendAlive) {
      out.add(_section(
        _Notice(
          icon: Icons.cloud_off_outlined,
          tone: _NoticeTone.warning,
          message: 'Backend unavailable — showing last known state.',
          action: CButton(
            label: 'Retry',
            variant: CButtonVariant.secondary,
            onPressed: store.reconnect,
          ),
        ),
        top: ConnectiveTheme.s12,
      ));
    }
    if (store.routingPendingReconnect) {
      out.add(_section(
        _Notice(
          icon: Icons.settings_backup_restore,
          tone: _NoticeTone.info,
          message:
              'Routing changes are saved but not active yet — reconnect to apply them.',
          action: CButton(
            key: const Key('routing-reconnect-button'),
            label: 'Reconnect',
            variant: CButtonVariant.text,
            onPressed: store.reconnectToApply,
          ),
        ),
        top: ConnectiveTheme.s12,
      ));
    }
    if (store.lastError != null) {
      out.add(_section(
        _Notice(
          icon: Icons.error_outline_rounded,
          tone: _NoticeTone.danger,
          message: store.lastError!,
          action: CIconButton(
            icon: Icons.close,
            tooltip: 'Dismiss',
            onPressed: store.dismissError,
          ),
        ),
        top: ConnectiveTheme.s12,
      ));
    }
    return out;
  }

  /// Subscriptions + servers (or a flat filtered view).
  List<Widget> _body(AppStore store) {
    final t = ConnectiveTheme.of(context);
    final q = _query.trim();
    final filtered = store.serverFilter != 'all' || q.isNotEmpty;
    if (filtered) {
      final results = store.applyServerView(store.servers, query: q);
      final filterLabel =
          store.serverFilter == 'all' ? '' : ' · ${store.serverFilter}';
      return [
        _section(
          Text(
            '${results.length} result${results.length == 1 ? '' : 's'}${q.isNotEmpty ? ' for "$q"' : ''}$filterLabel',
            style: t.caption.copyWith(color: t.textTertiary),
          ),
          top: ConnectiveTheme.s12,
        ),
        if (results.isEmpty)
          _section(
            CGroup(children: [
              _DashboardEmpty(
                title: q.isNotEmpty
                    ? 'No results for "$q"'
                    : 'No servers match your filters',
              ),
            ]),
            top: ConnectiveTheme.s12,
          )
        else
          _section(
            // The whole list cross-fades when the filter/query changes;
            // live server updates keep the same key and never replay it.
            AnimatedSwitcher(
              duration:
                  ConnectiveMotion.dur(context, ConnectiveMotion.filterSwitch),
              switchInCurve: ConnectiveMotion.standard,
              switchOutCurve: ConnectiveMotion.standard,
              child: KeyedSubtree(
                key: ValueKey('filter-${store.serverFilter}|$_query'),
                child: CGroup(children: [
                  for (final server in results)
                    ServerRow(
                      key: ValueKey('dash-${server.id}'),
                      store: store,
                      server: server,
                      subscriptionName:
                          store.subscriptionName(server.subscriptionId),
                    ),
                ]),
              ),
            ),
            top: ConnectiveTheme.s8,
          ),
      ];
    }

    final locals = store.applyServerView(store.localServers);
    return [
      _section(
        _ServerSelectionCard(store: store),
        top: ConnectiveTheme.s24,
      ),
      if (store.subscriptions.isNotEmpty)
        _section(
          _SubscriptionGroups(store: store),
          top: ConnectiveTheme.s24,
        ),
      if (locals.isNotEmpty)
        _section(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionLabel('Local servers'),
              const SizedBox(height: ConnectiveTheme.s8),
              CGroup(children: [
                for (final server in locals)
                  ServerRow(
                    key: ValueKey('dash-${server.id}'),
                    store: store,
                    server: server,
                  ),
              ]),
            ],
          ),
          top: ConnectiveTheme.s24,
        ),
      if (store.servers.isEmpty && locals.isEmpty)
        _section(
          CGroup(children: [
            _DashboardEmpty(
              // A fresh install (nothing configured) still shows the same
              // empty label as a configured list that came back empty; the
              // add action below is what distinguishes them.
              title: 'No servers',
              action: store.subscriptions.isEmpty
                  ? CButton(
                      // The trailing ellipsis opens a dialog; it also keeps the
                      // dashboard label distinct from the modal's title.
                      label: 'Add subscription…',
                      variant: CButtonVariant.text,
                      onPressed: () =>
                          showSubscriptionDialog(context, store, null),
                    )
                  : null,
            ),
          ]),
          top: ConnectiveTheme.s24,
        ),
    ];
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
/// scroll, visible once the connection card scrolls away. Same backend
/// action, same state — never a second competing control.
class _CompactBar extends StatelessWidget {
  final AppStore store;
  final Future<void> Function() onConnect;
  final VoidCallback onTop;

  const _CompactBar(
      {super.key,
      required this.store,
      required this.onConnect,
      required this.onTop});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final state = store.connectionState;
        final connected = ConnectionStates.isConnected(state);
        final busy = ConnectionStates.isBusy(state);
        final shownServer =
            connected ? store.activeServer : store.selectedServer;
        return Container(
          constraints:
              const BoxConstraints(minHeight: ConnectiveTheme.minTouchTarget),
          decoration: BoxDecoration(
            color: t.surface,
            border: Border(bottom: BorderSide(color: t.border)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: ConnectiveTheme.s4),
            child: Row(
              children: [
                _StateDot(state: state, size: ConnectiveTheme.s8),
                const SizedBox(width: ConnectiveTheme.s8),
                CStatusSwap(
                  child: Text(
                    ConnectionStates.label(state),
                    key: ValueKey('compact-${ConnectionStates.label(state)}'),
                    maxLines: 1,
                    style: t.body.copyWith(
                      fontSize: ConnectiveTheme.fs13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (connected && shownServer != null) ...[
                  const SizedBox(width: ConnectiveTheme.s8),
                  Expanded(
                    child: Row(
                      children: [
                        CountryFlag(
                          code: countryCodeOf(
                            country: shownServer.country,
                            displayName: shownServer.rawName,
                          ),
                        ),
                        const SizedBox(width: ConnectiveTheme.s4),
                        Flexible(
                          child: ServerNameText(
                            stripLeadingFlag(shownServer.rawName),
                            style: t.body.copyWith(color: t.textSecondary),
                          ),
                        ),
                        if (shownServer.latencyMs >= 0) ...[
                          const SizedBox(width: ConnectiveTheme.s4),
                          Flexible(
                            child: Text(
                              '· ${shownServer.latencyLabel}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.body.copyWith(
                                color: t.textSecondary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ] else
                  const Spacer(),
                CIconButton(
                  ghost: true,
                  icon: Icons.arrow_upward_rounded,
                  tooltip: 'Back to status',
                  onPressed: onTop,
                ),
                const SizedBox(width: ConnectiveTheme.s8),
                connected
                    ? CButton(
                        key: const Key('dash-compact-connect'),
                        label: 'Disconnect',
                        icon: Icons.link_off,
                        onPressed: busy ? null : onConnect,
                      )
                    : CButton(
                        key: const Key('dash-compact-connect'),
                        label: 'Connect',
                        icon: Icons.bolt_rounded,
                        variant: CButtonVariant.primary,
                        loading: busy,
                        onPressed: busy ? null : onConnect,
                      ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The single connection card: status, live traffic and the graph,
/// separated by the group's 1px dividers. No nested boxes.
class _ConnectionCard extends StatelessWidget {
  final AppStore store;
  final Future<void> Function() onConnect;
  final List<double> downHist;
  final List<double> upHist;
  final List<DateTime> times;

  const _ConnectionCard(
      {super.key,
      required this.store,
      required this.onConnect,
      required this.downHist,
      required this.upHist,
      required this.times});

  @override
  Widget build(BuildContext context) {
    return CGroup(children: [
      _StatusSection(store: store, onConnect: onConnect),
      _LiveTrafficSection(store: store),
      TrafficGraph(
        down: downHist,
        up: upHist,
        times: times,
        downLabel: ConnectiveTheme.rate(store.stats.downRate),
        upLabel: ConnectiveTheme.rate(store.stats.upRate),
      ),
    ]);
  }
}

class _StatusSection extends StatelessWidget {
  final AppStore store;
  final Future<void> Function() onConnect;

  const _StatusSection({required this.store, required this.onConnect});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final state = store.connectionState;
    final connected = ConnectionStates.isConnected(state);
    final busy = ConnectionStates.isBusy(state);
    final failed = state == ConnectionStates.error;
    final daemonDown = !store.backendAlive;
    final shown = connected ? store.activeServer : store.connectTarget;
    final lat = shown != null && shown.latencyMs >= 0 ? shown.latencyLabel : '';

    final statusTitle = daemonDown
        ? 'Daemon not running'
        : failed
            ? 'Connection failed'
            : ConnectionStates.label(state);

    // Stitch cockpit layout: status row on top, then the orb action
    // beside the server identity (flag + headline name, latency
    // pill, protocol, hint). The orb IS the connect button.
    final hint = daemonDown
        ? 'Backend unavailable'
        : busy
            ? 'Working — please wait…'
            : connected
                ? 'Connected — click to disconnect'
                : 'Click to connect';

    return Padding(
      padding: const EdgeInsets.all(ConnectiveTheme.s16),
      child: LayoutBuilder(builder: (context, box) {
        final orbSize = box.maxWidth < 540 ? 88.0 : 112.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: ConnectiveTheme.s4),
                  child: _StateDot(state: state, size: ConnectiveTheme.s10),
                ),
                const SizedBox(width: ConnectiveTheme.s12),
                Expanded(
                  child: CStatusSwap(
                    child: Text(
                      statusTitle,
                      key: ValueKey('status-$statusTitle'),
                      style: t.statusTitle,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: ConnectiveTheme.s16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _OrbButton(
                  state: state,
                  connected: connected,
                  busy: busy,
                  enabled: !daemonDown,
                  onConnect: onConnect,
                  size: orbSize,
                ),
                const SizedBox(width: ConnectiveTheme.s20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: shown != null
                                ? _HeroServerLine(server: shown)
                                : Text(
                                    store.autoMode
                                        ? 'No server available'
                                        : 'No server selected',
                                    style: t.caption
                                        .copyWith(color: t.textSecondary),
                                  ),
                          ),
                          if (lat.isNotEmpty) ...[
                            const SizedBox(width: ConnectiveTheme.s8),
                            _LatencyPill(label: lat, connected: connected),
                          ],
                        ],
                      ),
                      if (shown != null) ...[
                        const SizedBox(height: ConnectiveTheme.s4),
                        Text(
                          shown.compactInfo,
                          style:
                              t.monoCaption.copyWith(color: t.textSecondary),
                        ),
                      ],
                      const SizedBox(height: ConnectiveTheme.s4),
                      Text(
                        hint,
                        style: t.caption.copyWith(color: t.textTertiary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: ConnectiveTheme.s12),
            _TunSection(store: store),
          ],
        );
      }),
    );
  }
}

/// Circular connect orb (Stitch cockpit): the one-tap connect/
/// disconnect action. Keeps the `connect-button` key tests drive.
class _OrbButton extends StatelessWidget {
  final String state;
  final bool connected;
  final bool busy;
  final bool enabled;
  final Future<void> Function() onConnect;
  final double size;

  const _OrbButton({
    required this.state,
    required this.connected,
    required this.busy,
    required this.enabled,
    required this.onConnect,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final ring =
        connected ? t.success : busy ? t.accent : t.border;
    return Semantics(
      button: true,
      label: connected ? 'Disconnect' : 'Connect',
      child: InkWell(
        key: const Key('connect-button'),
        onTap: (enabled && !busy) ? onConnect : null,
        customBorder: const CircleBorder(),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: t.surfaceHover,
            border: Border.all(color: ring, width: 2),
            boxShadow: connected
                ? [
                    BoxShadow(
                      color: t.success.withValues(alpha: 0.35),
                      blurRadius: 28,
                      spreadRadius: 2,
                    ),
                  ]
                : null,
          ),
          child: busy
              ? const Padding(
                  padding: EdgeInsets.all(28),
                  child: CircularProgressIndicator(strokeWidth: 3),
                )
              : Icon(
                  Icons.power_settings_new,
                  size: size * 0.42,
                  color: connected
                      ? t.success
                      : enabled
                          ? t.textSecondary
                          : t.textTertiary,
                ),
        ),
      ),
    );
  }
}

/// Latency pill (Stitch hero): status dot + tabular mono latency.
class _LatencyPill extends StatelessWidget {
  final String label;
  final bool connected;

  const _LatencyPill({required this.label, required this.connected});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: ConnectiveTheme.s12,
        vertical: ConnectiveTheme.s4,
      ),
      decoration: BoxDecoration(
        color: t.surfaceHover,
        borderRadius: BorderRadius.circular(ConnectiveTheme.rSm),
        border: Border.all(color: t.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: connected ? t.success : t.textTertiary,
            ),
          ),
          const SizedBox(width: ConnectiveTheme.s6),
          Text(
            label,
            style: t.monoCaption.copyWith(
              color: connected ? t.success : t.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroServerLine extends StatelessWidget {
  final Server server;

  const _HeroServerLine({required this.server});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    // Bundled flag asset + stored name with its leading flag emoji
    // swapped for the asset (same treatment as server rows; other
    // markers like ⭐/♾️ stay verbatim). OS flag emoji is unreliable
    // on Windows (regional indicators often drop), hence the asset.
    // Headline style per the Stitch hero (Space Grotesk 20px).
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        CountryFlag(
          code: countryCodeOf(
            country: server.country,
            displayName: server.rawName,
          ),
          width: 26,
          height: 19,
        ),
        const SizedBox(width: ConnectiveTheme.s8),
        Expanded(
          child: ServerNameText(
            stripLeadingFlag(server.rawName),
            style: t.pageTitle,
          ),
        ),
      ],
    );
  }
}

/// Live traffic: a section label, a live indicator and four stat cells
/// divided by vertical hairlines.
class _LiveTrafficSection extends StatelessWidget {
  final AppStore store;

  const _LiveTrafficSection({required this.store});

  static const double _iconSize = 14;

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final s = store.stats;
    final connected = ConnectionStates.isConnected(store.connectionState);
    final cells = <Widget>[
      _TrafficCell(
        label: 'Downlink',
        icon: Icons.arrow_downward_rounded,
        // Tinted with the chart's down-line colour (no legend needed).
        iconColor: t.chartDown,
        value: connected ? ConnectiveTheme.rate(s.downRate) : '—',
        semantic: 'download rate',
      ),
      _TrafficCell(
        label: 'Uplink',
        icon: Icons.arrow_upward_rounded,
        iconColor: t.chartUp,
        value: connected ? ConnectiveTheme.rate(s.upRate) : '—',
        semantic: 'upload rate',
      ),
      _TrafficCell(
        label: 'Session',
        icon: Icons.list_alt_rounded,
        value: ConnectiveTheme.total(s.downTotal + s.upTotal),
        semantic: 'session total',
      ),
      _TrafficCell(
        label: 'Uptime',
        icon: Icons.schedule_rounded,
        value: ConnectiveTheme.duration(s.durationMs),
        semantic: 'connection duration',
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            ConnectiveTheme.s16,
            ConnectiveTheme.s16,
            ConnectiveTheme.s16,
            0,
          ),
          child: Row(
            children: [
              Text(
                'Live traffic',
                style: t.sectionLabel,
              ),
              const Spacer(),
              if (connected) const _LiveDot(),
            ],
          ),
        ),
        const SizedBox(height: ConnectiveTheme.s4),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < cells.length; i++) ...[
                if (i > 0)
                  Container(
                      width: ConnectiveTheme.borderWidth, color: t.divider),
                Expanded(child: cells[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _TrafficCell extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color? iconColor;
  final String value;
  final String semantic;

  const _TrafficCell({
    required this.label,
    required this.icon,
    this.iconColor,
    required this.value,
    required this.semantic,
  });

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final style = t.statValue.copyWith(
      color: value == '—' ? t.textTertiary : t.textPrimary,
    );
    return Semantics(
      label: '$label $semantic',
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: ConnectiveTheme.s16,
          vertical: ConnectiveTheme.s12,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(icon,
                    size: _LiveTrafficSection._iconSize,
                    color: iconColor ?? t.textTertiary),
                const SizedBox(width: ConnectiveTheme.s6),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.caption.copyWith(color: t.textSecondary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: ConnectiveTheme.s4),
            // Plain text: stats are never count-animated.
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ],
        ),
      ),
    );
  }
}

/// Static “Live” indicator for the dashboard traffic card. §9.3 forbids
/// pulsing on cards; only the Logs panel's live dot pulses.
class _LiveDot extends StatelessWidget {
  const _LiveDot();

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CStatusDot(color: t.success, size: ConnectiveTheme.dotSize),
        const SizedBox(width: ConnectiveTheme.s6),
        Text(
          'Live',
          style: t.caption.copyWith(
            fontWeight: FontWeight.w500,
            color: t.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// Compact TUN control: a 28px flat pill with a shield, label and the
/// shared switch. The switch drives the real backend setting.
class _TunSection extends StatelessWidget {
  final AppStore store;

  const _TunSection({required this.store});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final tun = store.settings.tunEnabled;
    return Tooltip(
      message:
          'TUN mode captures all device traffic into the VPN tunnel (full-tunnel). When off, only proxied app traffic uses the VPN. Applies on the next connect.',
      preferBelow: false,
      child: Container(
        height: ConnectiveTheme.s28,
        padding: const EdgeInsets.only(
            left: ConnectiveTheme.s12, right: ConnectiveTheme.s2),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(ConnectiveTheme.rPill),
          border: Border.all(color: t.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.shield_outlined,
              size: ConnectiveTheme.fs13,
              color: tun ? t.success : t.textTertiary,
            ),
            const SizedBox(width: ConnectiveTheme.s6),
            Text(
              'TUN',
              style: t.chipText.copyWith(
                fontSize: ConnectiveTheme.fs11_5,
                fontWeight: FontWeight.w600,
                color: t.textSecondary,
              ),
            ),
            const SizedBox(width: ConnectiveTheme.s4),
            CSwitch(
              key: const Key('dash-tun-toggle'),
              value: tun,
              onChanged: (v) =>
                  store.updateSettings(store.settings.copyWith(tunEnabled: v)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Server management header: label + count, search, add/import/refresh,
/// then filters and sort.
class _ServersToolbar extends StatelessWidget {
  final AppStore store;
  final TextEditingController controller;
  final ValueChanged<String> onQuery;

  const _ServersToolbar({
    required this.store,
    required this.controller,
    required this.onQuery,
  });

  static const _filters = [
    ('all', 'All'),
    ('healthy', 'Healthy'),
    ('favorites', 'Favorites'),
    ('fastest', 'Fastest'),
    ('recent', 'Recently used'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final updating = store.updatingSubs.values.any((v) => v);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(builder: (context, box) {
          // Below ~420px the title and the action cluster cannot share a
          // row: the four 32px icon buttons alone need more than the space
          // left over by the section label. Stack them instead of clipping.
          final narrow = box.maxWidth < 420;
          final title = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _SectionLabel('Servers'),
              const SizedBox(width: ConnectiveTheme.s8),
              Text(
                '${store.servers.length} total',
                style: t.caption.copyWith(color: t.textTertiary),
              ),
            ],
          );
          final search = ConstrainedBox(
            constraints: const BoxConstraints(
                maxWidth: ConnectiveTheme.chartTooltipMaxWidth),
            child: _ServerSearchField(
              key: const Key('dash-search'),
              controller: controller,
              onChanged: onQuery,
            ),
          );
          final buttons = <Widget>[
            CIconButton(
              key: const Key('dash-add-subscription'),
              icon: Icons.add_rounded,
              tooltip: 'Add subscription',
              tinted: true,
              onPressed: () => showSubscriptionDialog(context, store, null),
            ),
            CIconButton(
              ghost: true,
              key: const Key('dash-add-server'),
              icon: Icons.dns_outlined,
              tooltip: 'Add server',
              onPressed: () => showServerEditor(context, store, null),
            ),
            CIconButton(
              ghost: true,
              key: const Key('dash-import-server'),
              icon: Icons.link_rounded,
              tooltip: 'Import from link',
              onPressed: () => showImportDialog(context, store),
            ),
            CIconButton(
              ghost: true,
              key: const Key('dash-update-all'),
              icon: Icons.sync_rounded,
              tooltip: 'Update all subscriptions',
              onPressed: store.subscriptions.isEmpty || updating
                  ? null
                  : () => store.updateSubscriptions(),
            ),
          ];
          Widget actions() => Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (narrow)
                    Expanded(child: search)
                  else
                    Flexible(child: search),
                  for (final b in buttons) ...[
                    const SizedBox(width: ConnectiveTheme.s8),
                    b,
                  ],
                ],
              );
          if (!narrow) {
            return Row(
              children: [
                title,
                Expanded(child: actions()),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title,
              const SizedBox(height: ConnectiveTheme.s8),
              actions(),
            ],
          );
        }),
        const SizedBox(height: ConnectiveTheme.s12),
        LayoutBuilder(builder: (context, box) {
          final filters = Wrap(
            spacing: ConnectiveTheme.s6,
            runSpacing: ConnectiveTheme.s6,
            children: [
              for (final (value, label) in _filters)
                CChip(
                  label: label,
                  selected: store.serverFilter == value,
                  onTap: () => store.setServerFilter(value),
                ),
            ],
          );
          final sort = _SortMenu(store: store);
          if (box.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                filters,
                const SizedBox(height: ConnectiveTheme.s8),
                Align(alignment: Alignment.centerRight, child: sort),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: filters),
              const SizedBox(width: ConnectiveTheme.s8),
              sort,
            ],
          );
        }),
      ],
    );
  }
}

class _SortMenu extends StatelessWidget {
  final AppStore store;
  const _SortMenu({required this.store});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final current = switch (store.serverSort) {
      'name' => 'Name',
      'load' => 'Load',
      _ => 'Latency',
    };
    return CFocusRingScope(
      radius: ConnectiveTheme.rMd,
      child: PopupMenuButton<String>(
        key: const Key('dash-sort'),
        tooltip: 'Sort servers',
        onSelected: (v) => store.setServerSort(v),
        color: t.surface,
        elevation: ConnectiveTheme.s0,
        shadowColor: ConnectiveTheme.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ConnectiveTheme.rMd),
          side: BorderSide(color: t.border),
        ),
        itemBuilder: (context) => [
          _sortItem(t, 'latency', 'Latency'),
          _sortItem(t, 'name', 'Name'),
          _sortItem(t, 'load', 'Load / status'),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: ConnectiveTheme.s8,
            vertical: ConnectiveTheme.s4,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Sort',
                style: t.caption.copyWith(color: t.textTertiary),
              ),
              const SizedBox(width: ConnectiveTheme.s6),
              Text(
                current,
                style: t.body.copyWith(
                  fontSize: ConnectiveTheme.fs13,
                  fontWeight: FontWeight.w500,
                  color: t.textPrimary,
                ),
              ),
              const SizedBox(width: ConnectiveTheme.s4),
              Icon(Icons.unfold_more_rounded,
                  size: ConnectiveTheme.s14, color: t.textTertiary),
            ],
          ),
        ),
      ),
    );
  }

  PopupMenuItem<String> _sortItem(
      ConnectiveTheme t, String value, String label) {
    return PopupMenuItem<String>(
      value: value,
      height: ConnectiveTheme.s36,
      child: Text(label, style: t.body),
    );
  }
}

/// Compact 32px search field used by the servers header. Mirrors the
/// shared [CField] styling (no label, 16px leading icon, rMd, surface,
/// 1px border with an accent focus ring) but at the denser height the
/// dashboard toolbar calls for.
class _ServerSearchField extends StatefulWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const _ServerSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  @override
  State<_ServerSearchField> createState() => _ServerSearchFieldState();
}

class _ServerSearchFieldState extends State<_ServerSearchField> {
  late final FocusNode _focusNode;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode()..addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (!mounted) return;
    if (_focused != _focusNode.hasFocus) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return AnimatedContainer(
      duration: ConnectiveMotion.dur(context, ConnectiveMotion.fast),
      curve: ConnectiveMotion.standard,
      height: ConnectiveTheme.s36,
      padding: const EdgeInsets.symmetric(horizontal: ConnectiveTheme.s12),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(ConnectiveTheme.rMd),
        border: Border.all(
          color: _focused ? t.accent : t.border,
          width: _focused ? 1.5 : 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(Icons.search_rounded,
              size: ConnectiveTheme.s16, color: t.textTertiary),
          const SizedBox(width: ConnectiveTheme.s8),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _focusNode,
              onChanged: widget.onChanged,
              cursorColor: t.accent,
              style: t.body.copyWith(
                fontSize: ConnectiveTheme.fs13,
                color: t.textPrimary,
              ),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: 'Search servers…',
                hintStyle: t.body.copyWith(
                  fontSize: ConnectiveTheme.fs13,
                  color: t.textTertiary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ServerSelectionCard extends StatelessWidget {
  final AppStore store;

  const _ServerSelectionCard({required this.store});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionLabel('Server selection'),
        const SizedBox(height: ConnectiveTheme.s8),
        CGroup(children: [
          Padding(
            padding: const EdgeInsets.all(ConnectiveTheme.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Tooltip(
                  message: 'Choose how Connective picks a server',
                  child: CSegmented<bool>(
                    items: const [
                      CSegmentedItem(
                        value: false,
                        label: 'Manual',
                        icon: Icons.touch_app_outlined,
                      ),
                      CSegmentedItem(
                        value: true,
                        label: 'Auto',
                        icon: Icons.autorenew_rounded,
                      ),
                    ],
                    value: store.autoMode,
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
                const SizedBox(height: ConnectiveTheme.s8),
                Row(
                  children: [
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: ConnectiveMotion.dur(
                            context, ConnectiveMotion.helperSwitch),
                        switchInCurve: ConnectiveMotion.enter,
                        switchOutCurve: ConnectiveMotion.exit,
                        child: _SelectionHelp(
                          key: ValueKey(
                            'selection-help-${store.autoMode}-${store.selectedServer?.id}',
                          ),
                          store: store,
                        ),
                      ),
                    ),
                    if (!store.autoMode) ...[
                      const SizedBox(width: ConnectiveTheme.s8),
                      CButton(
                        label: 'Use Auto',
                        variant: CButtonVariant.text,
                        onPressed: () => store.selectServer('auto'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ]),
      ],
    );
  }
}

class _SubscriptionGroups extends StatelessWidget {
  final AppStore store;

  const _SubscriptionGroups({required this.store});

  @override
  Widget build(BuildContext context) {
    final groups = <Widget>[];
    for (var i = 0; i < store.subscriptions.length; i++) {
      final sub = store.subscriptions[i];
      final expanded = store.isExpandedSub(sub.id);
      final servers = expanded
          ? store.applyServerView(store.serversOf(sub.id))
          : const <Server>[];
      groups.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SubscriptionHeader(
              key: ValueKey('sub-${sub.id}'),
              store: store,
              sub: sub,
              embedded: true,
            ),
            AnimatedSize(
              duration: ConnectiveMotion.dur(context, ConnectiveMotion.expand),
              curve: ConnectiveMotion.standard,
              alignment: Alignment.topCenter,
              clipBehavior: Clip.hardEdge,
              child: expanded
                  ? _SubscriptionServerList(store: store, servers: servers)
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      );
    }
    return CGroup(children: groups);
  }
}

/// Expanded subscription body: revealed by the parent [AnimatedSize]
/// (160ms) alone — no extra delayed fade.
class _SubscriptionServerList extends StatelessWidget {
  final AppStore store;
  final List<Server> servers;

  const _SubscriptionServerList({required this.store, required this.servers});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final divider = Padding(
      padding: const EdgeInsets.symmetric(horizontal: ConnectiveTheme.s16),
      child: Container(height: ConnectiveTheme.borderWidth, color: t.divider),
    );
    final rows = <Widget>[];
    for (var i = 0; i < servers.length; i++) {
      if (i == 0) rows.add(divider);
      rows.add(ServerRow(
        key: ValueKey('dash-${servers[i].id}'),
        store: store,
        server: servers[i],
      ));
      if (i < servers.length - 1) rows.add(divider);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;

  const _SectionLabel(this.label);

  @override
  Widget build(BuildContext context) {
    return Text(label, style: ConnectiveTheme.of(context).sectionLabel);
  }
}

class _DashboardEmpty extends StatelessWidget {
  final String title;
  final Widget? action;

  const _DashboardEmpty({required this.title, this.action});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: ConnectiveTheme.s32,
        horizontal: ConnectiveTheme.s20,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: t.body.copyWith(color: t.textSecondary),
          ),
          if (action != null) ...[
            const SizedBox(height: ConnectiveTheme.s8),
            action!,
          ],
        ],
      ),
    );
  }
}

enum _NoticeTone { warning, info, danger }

/// Flat inline notice. Warning uses the spec's warning tint/border; the
/// info and danger variants use the same construction with their tone.
class _Notice extends StatelessWidget {
  final IconData icon;
  final String message;
  final _NoticeTone tone;
  final Widget? action;

  const _Notice({
    required this.icon,
    required this.message,
    required this.tone,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final Color fill;
    final Color border;
    final Color foreground;
    switch (tone) {
      case _NoticeTone.warning:
        fill = t.warningTint;
        border = t.warningBorder;
        foreground = t.warning;
        break;
      case _NoticeTone.info:
        fill = t.accentTint;
        border = t.border;
        foreground = t.accent;
        break;
      case _NoticeTone.danger:
        fill = t.dangerTint;
        border = t.danger.withValues(alpha: 0.4);
        foreground = t.danger;
        break;
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        vertical: ConnectiveTheme.s12,
        horizontal: ConnectiveTheme.s14,
      ),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(ConnectiveTheme.rMd),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: ConnectiveTheme.s16, color: foreground),
          const SizedBox(width: ConnectiveTheme.s12),
          Expanded(
            child: Text(
              message,
              style: t.body.copyWith(color: t.textPrimary),
            ),
          ),
          if (action != null) ...[
            const SizedBox(width: ConnectiveTheme.s8),
            action!,
          ],
        ],
      ),
    );
  }
}

class _SelectionHelp extends StatelessWidget {
  final AppStore store;

  const _SelectionHelp({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final style = t.caption.copyWith(color: t.textSecondary);
    final selected = store.selectedServer;
    if (store.autoMode) {
      return Text(
        'AUTO — Connective will choose an appropriate server.',
        style: style,
      );
    }
    if (selected == null) {
      return Text('Manual — select a server below.', style: style);
    }
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Manual — ', style: style),
        ServerNameText(selected.rawName, style: style),
        Text(' will be used.', style: style),
      ],
    );
  }
}

class _StateDot extends StatelessWidget {
  final String state;
  final double size;

  const _StateDot({required this.state, required this.size});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final Color c;
    if (ConnectionStates.isConnected(state)) {
      c = state == ConnectionStates.degraded ? t.warning : t.success;
    } else if (state == ConnectionStates.error) {
      c = t.danger;
    } else {
      c = t.textTertiary;
    }
    return CStatusDot(
      color: c,
      size: size,
      // The one allowed pulse: only while connecting (never steady,
      // never looping forever — stops as soon as the state settles).
      pulse: ConnectionStates.isBusy(state),
      label: 'State: ${ConnectionStates.label(state)}',
    );
  }
}
