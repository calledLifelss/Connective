import 'dart:async';

import 'package:flutter/material.dart';

import '../models/connection_state.dart';
import '../models/server.dart';
import '../services/android_bridge.dart';
import '../services/debug_log_store.dart';
import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../widgets/common.dart';

/// Resolved Home headline for the status card, following the four
/// Direction-B cases (connected/chosen, AUTO ready, no servers,
/// nothing chosen in manual mode).
class HomeHeadline {
  final String title;
  final String? caption;
  final bool addSubscription;
  final bool noSelection;

  const HomeHeadline({
    required this.title,
    this.caption,
    this.addSubscription = false,
    this.noSelection = false,
  });
}

HomeHeadline resolveHomeHeadline({
  required bool autoMode,
  required String connectionState,
  required List<Server> servers,
  required Server? active,
  required Server? selected,
}) {
  final connected = ConnectionStates.isConnected(connectionState);
  if (connected && active != null) {
    return HomeHeadline(title: active.displayName);
  }
  if (!autoMode && selected != null) {
    return HomeHeadline(title: selected.displayName);
  }
  if (servers.isEmpty) {
    return const HomeHeadline(
      title: 'No servers',
      addSubscription: true,
    );
  }
  if (autoMode) {
    return const HomeHeadline(
      title: 'AUTO · best server',
      caption: 'Picked at connect',
    );
  }
  return const HomeHeadline(
    title: 'No server selected',
    noSelection: true,
  );
}

/// Android home: permission card (only while missing), status card, stats
/// card and a single server row. Phone-first layout (no sidebar, no tray,
/// no window controls). Every value rendered here comes from the Go engine
/// via [AppStore]; the page invents no state.
class AndroidHomePage extends StatefulWidget {
  final AppStore store;
  final AndroidBridge bridge;
  final DebugLogStore debug;
  final VoidCallback onOpenServers;
  final VoidCallback onOpenSubscriptions;

  const AndroidHomePage({
    super.key,
    required this.store,
    required this.bridge,
    required this.debug,
    required this.onOpenServers,
    required this.onOpenSubscriptions,
  });

  @override
  State<AndroidHomePage> createState() => _AndroidHomePageState();
}

class _AndroidHomePageState extends State<AndroidHomePage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entranceController;
  bool _entranceStarted = false;

  Timer? _statsTimer;
  StreamSubscription<Map<String, dynamic>>? _consentSub;
  bool _vpnChecked = false;
  bool _vpnGranted = false;
  bool _consentNeeded = false;
  String? _vpnError;

  @override
  void initState() {
    super.initState();
    _checkVpn();
    _statsTimer =
        Timer.periodic(ConnectiveMotion.statsPoll, (_) => _pollStats());
    // Consent result arrives as event.vpnConsent: when the user grants
    // it, continue the pending connect automatically instead of
    // making them tap Connect a second time.
    _consentSub = widget.bridge.events.listen(
      (frame) {
        if (frame['type'] == 'event.vpnConsent' &&
            frame['payload'] is Map &&
            (frame['payload'] as Map)['granted'] == true &&
            mounted) {
          setState(() {
            _vpnGranted = true;
            _consentNeeded = false;
          });
          _onConnectPressed();
        }
      },
      onError: (_) {},
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_entranceStarted) return;

    _entranceStarted = true;
    _entranceController = AnimationController(
      vsync: this,
      duration: ConnectiveMotion.dur(
        context,
        ConnectiveMotion.pageEnter * 3,
      ),
    )..forward();
  }

  @override
  void dispose() {
    _statsTimer?.cancel();
    _consentSub?.cancel();
    _entranceController.dispose();
    super.dispose();
  }

  Future<void> _pollStats() async {
    // Foreground-only richer updates: while the UI is visible and the
    // tunnel is up, refresh real clash-API stats. Background service
    // cadence stays at the engine health interval (no 1 Hz polling).
    if (!mounted) return;
    final s = widget.store.connectionState;
    if (!ConnectionStates.isConnected(s)) return;
    try {
      final out = await widget.bridge.call('stats.get');
      // Feed through the same event path as backend pushes so stats
      // rendering stays single-sourced.
      if (out is Map) {
        widget.store.applyEvent({
          'type': 'event.stats',
          'payload': Map<String, dynamic>.from(out),
        });
      }
    } catch (_) {}
  }

  Future<void> _checkVpn() async {
    try {
      final prep = await widget.bridge.vpnPrepare();
      if (!mounted) return;
      setState(() {
        _vpnChecked = true;
        _vpnGranted = prep['granted'] == true;
        _consentNeeded = prep['consentRequired'] == true;
        _vpnError = prep['error'] as String?;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _vpnChecked = true;
        _vpnError = e.toString();
      });
    }
  }

  Future<void> _onConnectPressed() async {
    final store = widget.store;
    if (ConnectionStates.isConnected(store.connectionState)) {
      widget.debug.info('Flutter',
          'DISCONNECT pressed state=${store.connectionState} server=${store.activeServer?.displayName}');
      await store.toggleConnection();
      return;
    }
    final target = store.connectTarget;
    widget.debug.info('Flutter',
        'CONNECT pressed state=${store.connectionState} auto=${store.autoMode} target=${target?.displayName}');
    // VPN consent first (system activity when required), then connect.
    try {
      final prep = await widget.bridge.vpnPrepare();
      if (prep['granted'] != true) {
        await widget.bridge.requestVpnConsent();
        return; // Result arrives as event.vpnConsent.
      }
    } catch (e) {
      store.reportConnectFailure('VPN setup failed: $e');
      return;
    }
    await store.toggleConnection();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final state = store.connectionState;
        final busy = ConnectionStates.isBusy(state);
        final headline = resolveHomeHeadline(
          autoMode: store.autoMode,
          connectionState: state,
          servers: store.servers,
          active: store.activeServer,
          selected: store.selectedServer,
        );

        final statusEntrance = CurvedAnimation(
          parent: _entranceController,
          curve: const Interval(0.0, 0.45, curve: ConnectiveMotion.enter),
        );
        final statsEntrance = CurvedAnimation(
          parent: _entranceController,
          curve: const Interval(0.25, 0.7, curve: ConnectiveMotion.enter),
        );
        final serverEntrance = CurvedAnimation(
          parent: _entranceController,
          curve: const Interval(0.5, 1.0, curve: ConnectiveMotion.enter),
        );

        return RefreshIndicator(
          onRefresh: () => store.refreshAll(),
          child: ListView(
            key: const Key('android-home-scroll'),
            padding: const EdgeInsets.all(ConnectiveTheme.pagePadding),
            children: [
              if (store.lastError != null) ...[
                _InlineError(
                  message: store.lastError!,
                  onDismiss: store.dismissError,
                ),
                const SizedBox(height: ConnectiveTheme.cardGap),
              ],
              if (_vpnError != null) ...[
                _InlineError(
                  message: _vpnError!,
                  onDismiss: () => setState(() => _vpnError = null),
                ),
                const SizedBox(height: ConnectiveTheme.cardGap),
              ],
              if (_vpnChecked && !_vpnGranted) ...[
                _PermissionCard(
                  canAsk: _consentNeeded,
                  onAllow: () => widget.bridge.requestVpnConsent(),
                ),
                const SizedBox(height: ConnectiveTheme.cardGap),
              ],
              FadeTransition(
                opacity: statusEntrance,
                child: SlideTransition(
                  position: statusEntrance.drive(
                    Tween<Offset>(
                      begin: const Offset(0, 0.035),
                      end: Offset.zero,
                    ),
                  ),
                  child: _StatusCard(
                    store: store,
                    headline: headline,
                    busy: busy,
                    onConnect: _onConnectPressed,
                    onAddSubscription: widget.onOpenSubscriptions,
                  ),
                ),
              ),
              const SizedBox(height: ConnectiveTheme.cardGap),
              FadeTransition(
                opacity: statsEntrance,
                child: SlideTransition(
                  position: statsEntrance.drive(
                    Tween<Offset>(
                      begin: const Offset(0, 0.035),
                      end: Offset.zero,
                    ),
                  ),
                  child: _StatsCard(store: store),
                ),
              ),
              const SizedBox(height: ConnectiveTheme.cardGap),
              FadeTransition(
                opacity: serverEntrance,
                child: SlideTransition(
                  position: serverEntrance.drive(
                    Tween<Offset>(
                      begin: const Offset(0, 0.035),
                      end: Offset.zero,
                    ),
                  ),
                  child: _ServerCard(
                    store: store,
                    headline: headline,
                    onOpenServers: widget.onOpenServers,
                    onOpenSubscriptions: widget.onOpenSubscriptions,
                  ),
                ),
              ),
              // Errors render once, at the top (_InlineError above);
              // a second "Last error:" line here only duplicated it
              // (and reappeared after the top banner was dismissed).
            ],
          ),
        );
      },
    );
  }
}

class _StatusCard extends StatelessWidget {
  final AppStore store;
  final HomeHeadline headline;
  final bool busy;
  final VoidCallback onConnect;
  final VoidCallback onAddSubscription;

  const _StatusCard({
    required this.store,
    required this.headline,
    required this.busy,
    required this.onConnect,
    required this.onAddSubscription,
  });

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    // A failed connect must settle on Disconnected rather than leaving the
    // card stuck on the transient engine error state.
    final state = store.connectionState == ConnectionStates.error
        ? ConnectionStates.disconnected
        : store.connectionState;
    final connected = ConnectionStates.isConnected(state);
    final Color dot;
    if (connected) {
      dot = state == ConnectionStates.degraded ? t.warning : t.success;
    } else if (busy) {
      dot = t.warning;
    } else {
      dot = t.textSecondary;
    }

    final String actionLabel;
    final VoidCallback? action;
    if (headline.addSubscription) {
      actionLabel = 'Add subscription';
      action = onAddSubscription;
    } else if (headline.noSelection) {
      actionLabel = 'Connect';
      action = null;
    } else {
      actionLabel = connected ? 'Disconnect' : 'Connect';
      action = busy ? null : onConnect;
    }

    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(ConnectiveTheme.radiusCard),
        border: Border.all(color: t.hairline, width: ConnectiveTheme.borderWidth),
      ),
      padding: const EdgeInsets.all(ConnectiveTheme.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedSwitcher(
            duration: ConnectiveMotion.dur(
              context,
              ConnectiveMotion.statusSwitch,
            ),
            switchInCurve: ConnectiveMotion.enter,
            switchOutCurve: ConnectiveMotion.exit,
            transitionBuilder: (child, animation) {
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: animation.drive(
                    Tween<Offset>(
                      begin: const Offset(0, 0.15),
                      end: Offset.zero,
                    ),
                  ),
                  child: child,
                ),
              );
            },
            child: CTag(
              key: ValueKey(ConnectionStates.label(state)),
              label: ConnectionStates.label(state),
              dotColor: dot,
            ),
          ),
          const SizedBox(height: ConnectiveTheme.s12),
          Text(
            ServerNameText.renderString(headline.title),
            maxLines: ConnectiveTheme.maxServerNameLines,
            overflow: TextOverflow.ellipsis,
            softWrap: true,
            textDirection: TextDirection.ltr,
            style: t.title,
          ),
          if (headline.caption != null) ...[
            const SizedBox(height: ConnectiveTheme.s4),
            Text(headline.caption!, style: t.caption),
          ],
          const SizedBox(height: ConnectiveTheme.s16),
          SizedBox(
            width: double.infinity,
            height: ConnectiveTheme.controlHeight,
            child: FilledButton.icon(
              key: const Key('android-connect-button'),
              onPressed: action,
              icon: Icon(
                headline.addSubscription
                    ? Icons.add
                    : Icons.power_settings_new_rounded,
              ),
              label: Text(actionLabel),
            ),
          ),
          if (busy) ...[
            const SizedBox(height: ConnectiveTheme.s12),
            ClipRRect(
              borderRadius: BorderRadius.circular(
                ConnectiveTheme.radiusButton,
              ),
              child: SizedBox(
                height: 3,
                child: LinearProgressIndicator(
                  value: ConnectiveMotion.reduced(context) ? 0.5 : null,
                  minHeight: 3,
                  color: dot,
                  backgroundColor: t.hairline,
                ),
              ),
            ),
          ],
          // Permission state is explained once by _PermissionCard
          // above the status card — no second caption here.
        ],
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  final AppStore store;

  const _StatsCard({required this.store});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final s = store.stats;
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(ConnectiveTheme.radiusCard),
        border: Border.all(color: t.hairline, width: ConnectiveTheme.borderWidth),
      ),
      padding: const EdgeInsets.symmetric(
        vertical: ConnectiveTheme.rowPadV,
        horizontal: ConnectiveTheme.rowPadH,
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _stat(
                context,
                t,
                'Down',
                s.downRate.toDouble(),
                (v) => _rate(v.round()),
              ),
            ),
            _divider(t),
            Expanded(
              child: _stat(
                context,
                t,
                'Up',
                s.upRate.toDouble(),
                (v) => _rate(v.round()),
              ),
            ),
            _divider(t),
            Expanded(
              child: _stat(
                context,
                t,
                'Time',
                s.durationMs.toDouble(),
                (v) => _duration(v.round()),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _divider(ConnectiveTheme t) => Container(
        width: ConnectiveTheme.borderWidth,
        color: t.hairline,
      );

  Widget _stat(
    BuildContext context,
    ConnectiveTheme t,
    String label,
    double value,
    String Function(double) format,
  ) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween<double>(end: value),
          duration: ConnectiveMotion.dur(
            context,
            ConnectiveMotion.statTween,
          ),
          builder: (context, animatedValue, child) {
            return Text(
              format(animatedValue),
              style: t.monoStat,
            );
          },
        ),
        const SizedBox(height: ConnectiveTheme.s4),
        Text(label, style: t.caption),
      ],
    );
  }

  String _rate(int b) {
    if (b < 1024) return '$b B/s';
    if (b < 1024 * 1024) {
      return '${(b / 1024).toStringAsFixed(1)} KB/s';
    }
    return '${(b / 1048576).toStringAsFixed(2)} MB/s';
  }

  String _duration(int ms) {
    final s = ms ~/ 1000;
    final m = s ~/ 60;
    if (m < 60) return '${m}m ${s % 60}s';
    return '${m ~/ 60}h ${m % 60}m';
  }
}

class _ServerCard extends StatelessWidget {
  final AppStore store;
  final HomeHeadline headline;
  final VoidCallback onOpenServers;
  final VoidCallback onOpenSubscriptions;

  const _ServerCard({
    required this.store,
    required this.headline,
    required this.onOpenServers,
    required this.onOpenSubscriptions,
  });

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final subId = store.activeServer?.subscriptionId ??
        store.selectedServer?.subscriptionId ??
        '';
    final caption = headline.addSubscription
        ? 'Add a subscription to begin'
        : headline.noSelection
            ? 'Choose a server'
            : ConnectionStates.isConnected(store.connectionState)
                ? store.subscriptionName(subId)
                : store.autoMode
                    ? 'Picked at connect'
                    : store.subscriptionName(subId);
    final VoidCallback tap =
        headline.addSubscription ? onOpenSubscriptions : onOpenServers;
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(ConnectiveTheme.radiusCard),
        border: Border.all(color: t.hairline, width: ConnectiveTheme.borderWidth),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(
            ConnectiveTheme.radiusCard,
          ),
          onTap: tap,
          child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: ConnectiveTheme.listRowHeight,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: ConnectiveTheme.rowPadV,
              horizontal: ConnectiveTheme.rowPadH,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.dns_outlined,
                  size: ConnectiveTheme.iconSize,
                  color: t.textSecondary,
                ),
                const SizedBox(width: ConnectiveTheme.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        ServerNameText.renderString(headline.title),
                        maxLines: ConnectiveTheme.maxServerNameLines,
                        overflow: TextOverflow.ellipsis,
                        softWrap: true,
                        textDirection: TextDirection.ltr,
                        style: t.bodyStrong,
                      ),
                      const SizedBox(height: ConnectiveTheme.s4),
                      Text(caption, style: t.caption),
                    ],
                  ),
                ),
                const SizedBox(width: ConnectiveTheme.s8),
                if (headline.noSelection)
                  TextButton(
                    onPressed: onOpenServers,
                    child: const Text('Choose a server'),
                  )
                else
                  Icon(
                    Icons.chevron_right_rounded,
                    size: ConnectiveTheme.iconSize,
                    color: t.textSecondary,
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

class _PermissionCard extends StatelessWidget {
  final bool canAsk;
  final VoidCallback onAllow;

  const _PermissionCard({required this.canAsk, required this.onAllow});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(ConnectiveTheme.radiusCard),
        border: Border.all(color: t.hairline, width: ConnectiveTheme.borderWidth),
      ),
      padding: const EdgeInsets.all(ConnectiveTheme.cardPadding),
      child: Row(
        children: [
          Icon(
            Icons.vpn_key_outlined,
            size: ConnectiveTheme.iconSize,
            color: t.textSecondary,
          ),
          const SizedBox(width: ConnectiveTheme.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('VPN permission needed', style: t.bodyStrong),
                const SizedBox(height: ConnectiveTheme.s4),
                Text('Android asks once to allow VPN setup.', style: t.caption),
              ],
            ),
          ),
          const SizedBox(width: ConnectiveTheme.s12),
          SizedBox(
            height: ConnectiveTheme.controlHeight,
            child: FilledButton(
              key: const Key('android-vpn-consent'),
              onPressed: canAsk ? onAllow : null,
              child: const Text('Allow'),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  final String message;
  final VoidCallback onDismiss;

  const _InlineError({required this.message, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.error_outline, size: ConnectiveTheme.iconSize, color: t.danger),
        const SizedBox(width: ConnectiveTheme.s8),
        Expanded(
          child: Text(
            message,
            style: t.body.copyWith(color: t.danger),
          ),
        ),
        IconButton(
          tooltip: 'Dismiss',
          onPressed: onDismiss,
          icon: const Icon(Icons.close),
        ),
      ],
    );
  }
}
