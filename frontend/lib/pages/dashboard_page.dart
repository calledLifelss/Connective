import 'dart:math' as math;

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

class _DashboardPageState extends State<DashboardPage>
    with SingleTickerProviderStateMixin {
  final ScrollController _scroll = ScrollController();
  final TextEditingController _search = TextEditingController();
  final List<double> _downHist = [];
  final List<double> _upHist = [];

  /// Sample times aligned with the rate histories: the graph's axis
  /// and hover readout label real moments, never a derived offset.
  final List<DateTime> _times = [];
  late final AnimationController _entrance;
  bool _entranceStarted = false;
  bool _showCompact = false;
  String _query = '';

  static const double _compactThreshold = 260;
  static const double _contentMaxWidth = ConnectiveTheme.contentMaxWidth;
  static const double _pagePadH = ConnectiveTheme.pagePadH;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _entrance = AnimationController(
      vsync: this,
      duration: ConnectiveMotion.listEntrance,
      value: 0,
    );
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _search.dispose();
    _entrance.dispose();
    super.dispose();
  }

  void _startEntranceIfNeeded(AppStore store) {
    if (_entranceStarted) return;
    if (store.servers.isEmpty && store.localServers.isEmpty) return;
    _entranceStarted = true;
    if (ConnectiveMotion.reduced(context)) {
      _entrance.value = 1;
    } else {
      _entrance.forward(from: 0);
    }
  }

  Widget _stagger(int index, Widget child) {
    if (index >= 10) return child;
    return CStaggeredItem(
      animation: _entrance,
      index: index,
      child: child,
    );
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
    await _scroll.animateTo(
      0,
      duration: ConnectiveMotion.dur(context, ConnectiveMotion.scroll),
      curve: ConnectiveMotion.scrollCurve,
    );
  }

  Future<void> _backToTop() async {
    if (!mounted || !_scroll.hasClients) return;
    await _scroll.animateTo(
      0,
      duration: ConnectiveMotion.dur(context, ConnectiveMotion.scroll),
      curve: ConnectiveMotion.scrollCurve,
    );
  }

  SliverToBoxAdapter _section(Widget child, {double top = 24}) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: EdgeInsets.fromLTRB(_pagePadH, top, _pagePadH, 0),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _contentMaxWidth),
            child: child,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        _pushHistory(store);
        _startEntranceIfNeeded(store);
        final conflict = store.settings.tunEnabled &&
            store.foreignTun.isNotEmpty &&
            !ConnectionStates.isConnected(store.connectionState);
        return Column(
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
                    child: AnimatedSlide(
                      offset: _showCompact
                          ? Offset.zero
                          : const Offset(0, -6 / 44),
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
                  _section(
                    Text(
                      'Connection',
                      style: ConnectiveTheme.of(context).pageTitle,
                    ),
                    top: 20,
                  ),
                  ..._notices(store, conflict: conflict),
                  if (store.updateAvailable)
                    _section(UpdateBanner(store: store), top: 12),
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
                    top: 24,
                  ),
                  ..._body(store),
                  const SliverToBoxAdapter(child: SizedBox(height: ConnectiveTheme.s24)),
                ],
              ),
            ),
          ],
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
        top: 12,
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
        top: 12,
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
        top: 12,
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
          top: 12,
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
            top: 12,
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
                  for (var i = 0; i < results.length; i++)
                    _stagger(
                      i,
                      ServerRow(
                        key: ValueKey('dash-${results[i].id}'),
                        store: store,
                        server: results[i],
                        subscriptionName: store
                            .subscriptionName(results[i].subscriptionId),
                      ),
                    ),
                ]),
              ),
            ),
            top: 8,
          ),
      ];
    }

    final locals = store.applyServerView(store.localServers);
    return [
      _section(
        _ServerSelectionCard(store: store),
        top: 24,
      ),
      if (store.subscriptions.isNotEmpty)
        _section(
          _SubscriptionGroups(store: store, entrance: _entrance),
          top: 24,
        ),
      if (locals.isNotEmpty)
        _section(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionLabel('Local servers'),
              const SizedBox(height: ConnectiveTheme.s8),
              CGroup(children: [
                for (var i = 0; i < locals.length; i++)
                  _stagger(
                    i,
                    ServerRow(
                      key: ValueKey('dash-${locals[i].id}'),
                      store: store,
                      server: locals[i],
                    ),
                  ),
              ]),
            ],
          ),
          top: 24,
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
          top: 24,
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
  final Future<void> Function() onTop;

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
        final flagServer =
            connected ? store.activeServer : store.selectedServer;
        final flagCode = flagServer == null
            ? null
            : countryCodeOf(
                country: flagServer.country,
                displayName: flagServer.rawName);
        return Container(
          constraints: const BoxConstraints(minHeight: 44),
          decoration: BoxDecoration(
            color: t.surface,
            border: Border(bottom: BorderSide(color: t.border)),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: ConnectiveTheme.contentMaxWidth),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: _DashboardPageState._pagePadH,
                    vertical: ConnectiveTheme.s4),
                child: Row(
                  children: [
                    _StateDot(state: state, size: 8),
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
                    if (connected && flagServer != null) ...[
                      const SizedBox(width: ConnectiveTheme.s8),
                      CFlag(countryCode: flagCode),
                      const SizedBox(width: ConnectiveTheme.s8),
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: ServerNameText(
                                flagServer.rawName,
                                style: t.body
                                    .copyWith(color: t.textSecondary),
                              ),
                            ),
                            if (flagServer.latencyMs >= 0) ...[
                              const SizedBox(width: ConnectiveTheme.s4),
                              Text(
                                '· ${flagServer.latencyLabel}',
                                style: t.body.copyWith(
                                  color: t.textSecondary,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ] else
                      const Spacer(),
                    CIconButton(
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
    final secured = connected && state != ConnectionStates.degraded;
    final busy = ConnectionStates.isBusy(state);
    final failed = state == ConnectionStates.error;
    final daemonDown = !store.backendAlive;
    final selected = store.selectedServer;
    final shown = connected ? store.activeServer : store.connectTarget;
    final lat =
        shown != null && shown.latencyMs >= 0 ? shown.latencyLabel : '';

    final (String chipLabel, CStatusTone chipTone) = daemonDown
        ? ('Daemon offline', CStatusTone.danger)
        : connected
            ? secured
                ? ('Protected', CStatusTone.success)
                : ('Not protected', CStatusTone.warning)
            : busy
                ? (
                    state == ConnectionStates.disconnecting
                        ? 'Disconnecting'
                        : 'Connecting',
                    CStatusTone.neutral,
                  )
                : failed
                    ? (_failureChipText(store), CStatusTone.danger)
                    : ('Not protected', CStatusTone.warning);

    final statusTitle = daemonDown
        ? 'Daemon not running'
        : failed
            ? 'Connection failed'
            : ConnectionStates.label(state);

    final identity = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ConnectionOrb(
          state: state,
          busy: busy,
          enabled: !daemonDown,
          onTap: busy ? null : onConnect,
        ),
        const SizedBox(width: ConnectiveTheme.s16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: ConnectiveTheme.s8,
                runSpacing: ConnectiveTheme.s4,
                children: [
                  CStatusSwap(
                    child: Text(
                      statusTitle,
                      key: ValueKey('status-$statusTitle'),
                      style: t.statusTitle,
                    ),
                  ),
                  CStatusSwap(
                    child: CStatusChip(
                      key: ValueKey('chip-$chipLabel'),
                      label: chipLabel,
                      tone: chipTone,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: ConnectiveTheme.s4),
              if (shown != null)
                _HeroServerLine(server: shown, latencySuffix: lat)
              else if (store.autoMode)
                Row(
                  children: [
                    Icon(Icons.autorenew, size: 14, color: t.textSecondary),
                    const SizedBox(width: ConnectiveTheme.s6),
                    Expanded(
                      child: Text(
                        'AUTO — best server is picked automatically',
                        style: t.caption.copyWith(color: t.textSecondary),
                      ),
                    ),
                  ],
                )
              else
                Text(
                  'Manual — selection unavailable',
                  style: t.caption.copyWith(color: t.textSecondary),
                ),
              if (shown != null) ...[
                const SizedBox(height: ConnectiveTheme.s4),
                Text(
                  shown.compactInfo,
                  style: t.caption.copyWith(color: t.textTertiary),
                ),
              ],
              const SizedBox(height: ConnectiveTheme.s8),
              Row(
                children: [
                  Icon(
                    Icons.shield_outlined,
                    size: 14,
                    color: connected ? t.success : t.textSecondary,
                  ),
                  const SizedBox(width: ConnectiveTheme.s6),
                  Expanded(
                    child: CStatusSwap(
                      child: Text(
                        connected
                            ? 'Traffic is protected through tunnel'
                            : 'Traffic is not protected',
                        key: ValueKey('protected-$connected'),
                        style: t.caption.copyWith(
                          color: connected ? t.success : t.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: ConnectiveTheme.s4),
              _ModeCaption(store: store),
            ],
          ),
        ),
      ],
    );

    final action = _ConnectionActionColumn(
      store: store,
      state: state,
      connected: connected,
      busy: busy,
      onConnect: onConnect,
    );

    return Padding(
      padding: const EdgeInsets.all(ConnectiveTheme.s20),
      child: LayoutBuilder(builder: (context, box) {
        final stacked = box.maxWidth < 540;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (stacked) ...[
              identity,
              const SizedBox(height: ConnectiveTheme.s16),
              Align(alignment: Alignment.centerLeft, child: action),
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: identity),
                  const SizedBox(width: ConnectiveTheme.s16),
                  action,
                ],
              ),
            if (connected &&
                selected != null &&
                selected.id != store.activeServerId) ...[
              const SizedBox(height: ConnectiveTheme.s12),
              Row(
                children: [
                  Text(
                    'Selected: ',
                    style: t.caption.copyWith(color: t.textSecondary),
                  ),
                  Flexible(
                    child: ServerNameText(
                      selected.rawName,
                      style: t.caption.copyWith(color: t.textSecondary),
                    ),
                  ),
                  const SizedBox(width: ConnectiveTheme.s8),
                  CButton(
                    label: 'Switch',
                    variant: CButtonVariant.text,
                    onPressed: busy
                        ? null
                        : () => store.connectToServer(selected.id),
                  ),
                ],
              ),
            ],
            if (!connected && busy) ...[
              const SizedBox(height: ConnectiveTheme.s8),
              Text(
                'Working — please wait…',
                style: t.caption.copyWith(color: t.textSecondary),
              ),
            ],
          ],
        );
      }),
    );
  }
}

class _ConnectionActionColumn extends StatelessWidget {
  final AppStore store;
  final String state;
  final bool connected;
  final bool busy;
  final Future<void> Function() onConnect;

  const _ConnectionActionColumn({
    required this.store,
    required this.state,
    required this.connected,
    required this.busy,
    required this.onConnect,
  });

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final daemonDown = !store.backendAlive;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (daemonDown)
          // No daemon means no tunnel: the action is inert here, and the
          // retry lives in the "Backend unavailable" notice as a secondary
          // button so it is not duplicated.
          const CButton(
            key: Key('connect-button'),
            label: 'Connect',
            icon: Icons.bolt_rounded,
            onPressed: null,
          )
        else if (connected)
          CButton(
            key: const Key('connect-button'),
            label: 'Disconnect',
            icon: Icons.link_off,
            onPressed: busy ? null : onConnect,
          )
        else
          CButton(
            key: const Key('connect-button'),
            label: state == ConnectionStates.error ? 'Retry' : 'Connect',
            icon: Icons.bolt_rounded,
            variant: CButtonVariant.primary,
            loading: busy,
            onPressed: busy ? null : onConnect,
          ),
        const SizedBox(height: ConnectiveTheme.s4),
        Text(
          daemonDown
              ? 'Start the daemon, then retry'
              : connected
                  ? 'Close the tunnel'
                  : 'Open a secure tunnel',
          style: t.caption.copyWith(color: t.textTertiary),
        ),
        const SizedBox(height: ConnectiveTheme.s12),
        _TunSection(store: store),
      ],
    );
  }
}

class _ConnectionOrb extends StatefulWidget {
  final String state;
  final bool busy;
  final bool enabled;
  final Future<void> Function()? onTap;

  const _ConnectionOrb({
    required this.state,
    required this.busy,
    this.enabled = true,
    this.onTap,
  });

  @override
  State<_ConnectionOrb> createState() => _ConnectionOrbState();
}

class _ConnectionOrbState extends State<_ConnectionOrb>
    with TickerProviderStateMixin {
  late final AnimationController _ring;
  late final AnimationController _ripple;
  bool _hover = false;
  bool _pressed = false;

  static const double _ringSize = 64;
  static const double _orbSize = 56;

  @override
  void initState() {
    super.initState();
    _ring = AnimationController(
      vsync: this,
      duration: ConnectiveMotion.connectingRing,
    );
    _ripple = AnimationController(
      vsync: this,
      duration: ConnectiveMotion.ripple,
    );
    if (widget.busy) _ring.repeat();
  }

  @override
  void didUpdateWidget(covariant _ConnectionOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The connecting arc runs only while a transition is in flight.
    if (widget.busy && !oldWidget.busy) {
      _ring.repeat();
    } else if (!widget.busy && oldWidget.busy) {
      _ring.stop();
    }
    // Exactly one arrival ripple per connection.
    final wasConnected = ConnectionStates.isConnected(oldWidget.state);
    final connected = ConnectionStates.isConnected(widget.state);
    if (connected && !wasConnected) {
      if (ConnectiveMotion.reduced(context)) {
        _ripple.value = 1;
      } else {
        _ripple.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _ring.dispose();
    _ripple.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final state = widget.state;
    final connected = ConnectionStates.isConnected(state);
    final error = state == ConnectionStates.error;

    final Color fill;
    final Color border;
    final Color iconColor;
    if (connected) {
      fill = _hover && widget.enabled ? t.accentHover : t.accent;
      border = ConnectiveTheme.transparent;
      iconColor = t.onAccent;
    } else if (error) {
      fill = t.dangerTint;
      border = t.danger.withValues(alpha: 0.4);
      iconColor = t.danger;
    } else {
      fill = _hover && widget.enabled ? t.surfaceHover : t.surface;
      border = t.border;
      iconColor = widget.busy ? t.accent : t.textSecondary;
    }

    final interactive = widget.enabled && widget.onTap != null;
    final iconKey = connected
        ? 'on'
        : error
            ? 'error'
            : widget.busy
                ? 'busy'
                : 'off';

    return Opacity(
      opacity: widget.enabled ? 1 : 0.45,
      child: CFocusRing(
        radius: ConnectiveTheme.rPill,
        enabled: interactive,
        onActivate: interactive ? () => widget.onTap!() : null,
        child: Semantics(
          button: true,
          enabled: interactive,
          label: connected ? 'Disconnect' : 'Connect',
          child: MouseRegion(
            cursor: interactive
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            onEnter:
                widget.enabled ? (_) => setState(() => _hover = true) : null,
            onExit:
                widget.enabled ? (_) => setState(() => _hover = false) : null,
            child: GestureDetector(
              onTapDown: interactive
                  ? (_) => setState(() => _pressed = true)
                  : null,
              onTapUp: interactive
                  ? (_) => setState(() => _pressed = false)
                  : null,
              onTapCancel: interactive
                  ? () => setState(() => _pressed = false)
                  : null,
              onTap: interactive ? () => widget.onTap!() : null,
              child: AnimatedScale(
                scale: _pressed && interactive
                    ? ConnectiveMotion.powerPressScale
                    : 1,
                duration: ConnectiveMotion.dur(
                  context,
                  _pressed
                      ? ConnectiveMotion.press
                      : ConnectiveMotion.pressRelease,
                ),
                curve: ConnectiveMotion.standard,
                child: SizedBox(
                  width: _ringSize,
                  height: _ringSize,
                  child: Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      // ONE arriving ripple per successful connection.
                      AnimatedBuilder(
                        animation: _ripple,
                        builder: (context, _) {
                          final raw = _ripple.value;
                          if (raw <= 0 || raw >= 1) {
                            return const SizedBox.shrink();
                          }
                          final p = ConnectiveMotion.enter
                              .transform(raw.clamp(0.0, 1.0));
                          return Transform.scale(
                            scale:
                                1 + (ConnectiveMotion.rippleScale - 1) * p,
                            child: Opacity(
                              opacity: (1 - p).clamp(0.0, 1.0),
                              child: CustomPaint(
                                size: const Size.square(_ringSize),
                                painter: _RippleRingPainter(color: t.accent),
                              ),
                            ),
                          );
                        },
                      ),
                      // Connecting arc: fades in/out and rotates linearly.
                      AnimatedOpacity(
                        opacity: widget.busy ? 1 : 0,
                        duration: ConnectiveMotion.dur(
                            context, ConnectiveMotion.ringFade),
                        curve: ConnectiveMotion.standard,
                        child: AnimatedBuilder(
                          animation: _ring,
                          builder: (context, _) => CustomPaint(
                            size: const Size.square(_ringSize),
                            painter: _ArcRingPainter(
                              angle: _ring.value * 2 * math.pi,
                              color: t.accent,
                            ),
                          ),
                        ),
                      ),
                      AnimatedContainer(
                        duration: ConnectiveMotion.dur(
                            context,
                            error
                                ? ConnectiveMotion.failureCrossFade
                                : ConnectiveMotion.powerColor),
                        curve: ConnectiveMotion.standard,
                        width: _orbSize,
                        height: _orbSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: fill,
                          border: Border.all(color: border, width: 1),
                        ),
                        child: Center(
                          child: AnimatedSwitcher(
                            duration: ConnectiveMotion.dur(
                                context, ConnectiveMotion.iconSwap),
                            transitionBuilder: (child, animation) =>
                                FadeTransition(
                                    opacity: animation, child: child),
                            child: Icon(
                              Icons.power_settings_new_rounded,
                              key: ValueKey('power-$iconKey'),
                              size: 22,
                              color: iconColor,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Rotating arc used only while connecting: 2.5px accent stroke, 100° sweep,
/// round caps. No gradient and no glow.
class _ArcRingPainter extends CustomPainter {
  final double angle;
  final Color color;

  static const double _strokeWidth = 2.5;
  static const double _sweep = math.pi * 100 / 180;

  const _ArcRingPainter({required this.angle, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2 - _strokeWidth / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, angle, _sweep, false, paint);
  }

  @override
  bool shouldRepaint(covariant _ArcRingPainter old) =>
      old.angle != angle || old.color != color;
}

/// Single arrival ripple: 1.5px accent ring at 25% alpha.
class _RippleRingPainter extends CustomPainter {
  final Color color;

  static const double _strokeWidth = 1.5;

  const _RippleRingPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2 - _strokeWidth / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth
      ..color = color.withValues(alpha: 0.25);
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(covariant _RippleRingPainter old) =>
      old.color != color;
}

class _HeroServerLine extends StatelessWidget {
  final Server server;
  final String latencySuffix;

  const _HeroServerLine({required this.server, required this.latencySuffix});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final code =
        countryCodeOf(country: server.country, displayName: server.rawName);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: ConnectiveTheme.s2),
          child: CFlag(countryCode: code),
        ),
        const SizedBox(width: ConnectiveTheme.s8),
        Expanded(
          child: ServerNameText(
            server.rawName,
            style: t.body.copyWith(
              fontSize: ConnectiveTheme.fs14,
              fontWeight: FontWeight.w600,
              color: t.textPrimary,
            ),
          ),
        ),
        if (latencySuffix.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: ConnectiveTheme.s8),
            child: Text(
              latencySuffix,
              style: t.body.copyWith(
                fontSize: ConnectiveTheme.fs13,
                color: t.textSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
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
    final t = ConnectiveTheme.of(context);
    if (store.autoMode) {
      return Row(
        children: [
          Icon(Icons.autorenew, size: 13, color: t.textTertiary),
          const SizedBox(width: ConnectiveTheme.s6),
          Expanded(
            child: Text(
              'via AUTO selection',
              style: t.caption.copyWith(color: t.textTertiary),
            ),
          ),
        ],
      );
    }
    return Row(
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: t.success,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: ConnectiveTheme.s6),
        Text(
          'SELECTED',
          style: t.caption.copyWith(
            fontSize: ConnectiveTheme.fs12,
            fontWeight: FontWeight.w600,
            color: t.textSecondary,
          ),
        ),
        const SizedBox(width: ConnectiveTheme.s6),
        Expanded(
          child: Text(
            'Manual selection',
            overflow: TextOverflow.ellipsis,
            style: t.caption.copyWith(color: t.textTertiary),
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
        label: 'Down',
        icon: Icons.arrow_downward_rounded,
        value: connected ? ConnectiveTheme.rate(s.downRate) : '—',
        semantic: 'download rate',
        tweenValue: connected ? s.downRate.toDouble() : null,
        tweenFormat: (v) => ConnectiveTheme.rate(v.round()),
      ),
      _TrafficCell(
        label: 'Up',
        icon: Icons.arrow_upward_rounded,
        value: connected ? ConnectiveTheme.rate(s.upRate) : '—',
        semantic: 'upload rate',
        tweenValue: connected ? s.upRate.toDouble() : null,
        tweenFormat: (v) => ConnectiveTheme.rate(v.round()),
      ),
      _TrafficCell(
        label: 'Session',
        icon: Icons.list_alt_rounded,
        value: ConnectiveTheme.total(s.downTotal + s.upTotal),
        semantic: 'session total',
      ),
      _TrafficCell(
        label: 'Time',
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
                if (i > 0) Container(width: 1, color: t.divider),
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
  final String value;
  final String semantic;

  /// When set, the value eases from its previous number to this one over
  /// [ConnectiveMotion.statTween]. Session/time pass null and tick instantly.
  final double? tweenValue;
  final String Function(double)? tweenFormat;

  const _TrafficCell({
    required this.label,
    required this.icon,
    required this.value,
    required this.semantic,
    this.tweenValue,
    this.tweenFormat,
  });

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final style = t.statValue.copyWith(
      color: value == '—' ? t.textTertiary : t.textPrimary,
    );
    final Widget valueWidget = tweenValue != null && tweenFormat != null
        ? TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: tweenValue, end: tweenValue),
            duration: ConnectiveMotion.dur(
                context, ConnectiveMotion.statTween),
            curve: ConnectiveMotion.statCurve,
            builder: (context, v, _) => Text(
              tweenFormat!(v),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          )
        : Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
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
                    size: _LiveTrafficSection._iconSize, color: t.textTertiary),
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
            valueWidget,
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
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: t.success,
            shape: BoxShape.circle,
          ),
        ),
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
        height: 28,
        padding: const EdgeInsets.only(left: ConnectiveTheme.s12, right: ConnectiveTheme.s2),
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
              size: 13,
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
            Transform.scale(
              scale: 0.74,
              child: CSwitch(
                key: const Key('dash-tun-toggle'),
                value: tun,
                onChanged: (v) => store
                    .updateSettings(store.settings.copyWith(tunEnabled: v)),
              ),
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
            constraints: const BoxConstraints(maxWidth: 220),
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
              key: const Key('dash-add-server'),
              icon: Icons.dns_outlined,
              tooltip: 'Add server',
              onPressed: () => showServerEditor(context, store, null),
            ),
            CIconButton(
              key: const Key('dash-import-server'),
              icon: Icons.link_rounded,
              tooltip: 'Import from link',
              onPressed: () => showImportDialog(context, store),
            ),
            CIconButton(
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
        elevation: 0,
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
              Icon(Icons.unfold_more_rounded, size: 14, color: t.textTertiary),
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
      height: 36,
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
    return CFocusFrame(
      focused: _focused,
      radius: ConnectiveTheme.rMd,
      child: AnimatedContainer(
        duration: ConnectiveMotion.dur(context, ConnectiveMotion.fast),
        curve: ConnectiveMotion.standard,
        height: 32,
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
            Icon(Icons.search_rounded, size: 16, color: t.textTertiary),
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
  final Animation<double> entrance;

  const _SubscriptionGroups({required this.store, required this.entrance});

  @override
  Widget build(BuildContext context) {
    final groups = <Widget>[];
    for (var i = 0; i < store.subscriptions.length; i++) {
      final sub = store.subscriptions[i];
      final expanded = store.isExpandedSub(sub.id);
      final servers = expanded
          ? store.applyServerView(store.serversOf(sub.id))
          : const <Server>[];
      groups.add(CStaggeredItem(
        animation: entrance,
        index: i,
        child: Column(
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
      ));
    }
    return CGroup(children: groups);
  }
}

/// Expanded subscription body: rows fade in 160ms after a 40ms delay while
/// the parent [AnimatedSize] reveals them over 200ms.
class _SubscriptionServerList extends StatelessWidget {
  final AppStore store;
  final List<Server> servers;

  const _SubscriptionServerList({required this.store, required this.servers});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final divider = Padding(
      padding: const EdgeInsets.symmetric(horizontal: ConnectiveTheme.s16),
      child: Container(height: 1, color: t.divider),
    );
    final rows = <Widget>[];
    for (var i = 0; i < servers.length; i++) {
      if (i == 0) rows.add(divider);
      rows.add(Padding(
        padding: const EdgeInsets.only(left: ConnectiveTheme.s16),
        child: ServerRow(
          key: ValueKey('dash-${servers[i].id}'),
          store: store,
          server: servers[i],
        ),
      ));
      if (i < servers.length - 1) rows.add(divider);
    }
    final total = ConnectiveMotion.expandChildren + ConnectiveMotion.expandDelay;
    final delay = ConnectiveMotion.expandDelay.inMilliseconds /
        total.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: ConnectiveMotion.dur(context, total),
      curve: Interval(
        delay.clamp(0.0, 1.0),
        1,
        curve: ConnectiveMotion.standard,
      ),
      builder: (context, v, child) =>
          Opacity(opacity: v.clamp(0.0, 1.0), child: child),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      ),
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
          Icon(icon, size: 16, color: foreground),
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

/// Short label for the failed-state chip. The daemon reports no separate
/// failure reason through the state event, so the last surfaced error is the
/// closest thing to "the failure text"; fall back to a plain "Failed" and
/// keep the chip compact.
String _failureChipText(AppStore store) {
  final error = store.lastError?.trim() ?? '';
  if (error.isEmpty) return 'Failed';
  return error.length > 48 ? '${error.substring(0, 47)}…' : error;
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
    } else if (ConnectionStates.isBusy(state)) {
      c = t.textTertiary;
    } else if (state == ConnectionStates.error) {
      c = t.danger;
    } else {
      c = t.textTertiary;
    }
    return Semantics(
      label: 'State: ${ConnectionStates.label(state)}',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
      ),
    );
  }
}
