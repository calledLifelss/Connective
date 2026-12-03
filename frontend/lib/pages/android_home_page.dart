import 'dart:async';

import 'package:flutter/material.dart';
import '../models/connection_state.dart';
import '../services/android_bridge.dart';
import '../services/debug_log_store.dart';
import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../widgets/common.dart';

/// Android home: status hero + Connect/Disconnect + target server +
/// live stats + VPN permission state. Phone-first layout (no sidebar,
/// no tray, no window controls). Every value rendered here comes from
/// the Go engine via [AppStore]; the page invents no state.
class AndroidHomePage extends StatefulWidget {
  final AppStore store;
  final AndroidBridge bridge;
  final DebugLogStore debug;
  final VoidCallback onOpenServers;

  const AndroidHomePage(
      {super.key,
      required this.store,
      required this.bridge,
      required this.debug,
      required this.onOpenServers});

  @override
  State<AndroidHomePage> createState() => _AndroidHomePageState();
}

class _AndroidHomePageState extends State<AndroidHomePage> {
  Timer? _statsTimer;
  StreamSubscription<Map<String, dynamic>>? _consentSub;
  bool _vpnGranted = false;
  bool _consentNeeded = false;
  String? _vpnError;

  @override
  void initState() {
    super.initState();
    _checkVpn();
    _statsTimer =
        Timer.periodic(const Duration(seconds: 2), (_) => _pollStats());
    // Consent result arrives as event.vpnConsent: when the user grants
    // it, continue the pending connect automatically instead of
    // making them tap Connect a second time.
    _consentSub = widget.bridge.events.listen((frame) {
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
    });
  }

  @override
  void dispose() {
    _statsTimer?.cancel();
    _consentSub?.cancel();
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
        _vpnGranted = prep['granted'] == true;
        _consentNeeded = prep['consentRequired'] == true;
        _vpnError = prep['error'] as String?;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _vpnError = e.toString());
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
        return; // Result arrives as event.vpnConsent; user taps again.
      }
    } catch (e) {
      store.lastError = 'VPN setup failed: $e';
      store.notifyListeners();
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
        final connected = ConnectionStates.isConnected(state);
        final busy = ConnectionStates.isBusy(state);
        final Color dot;
        if (connected) {
          dot = state == ConnectionStates.degraded
              ? ConnectiveTheme.warning
              : ConnectiveTheme.success;
        } else if (busy) {
          dot = ConnectiveTheme.info;
        } else if (state == ConnectionStates.error) {
          dot = ConnectiveTheme.danger;
        } else {
          dot = ConnectiveTheme.textMuted;
        }
        final target = store.connectTarget;
        return RefreshIndicator(
          onRefresh: () => store.refreshAll(),
          child: ListView(
            key: const Key('android-home-scroll'),
            padding: const EdgeInsets.all(16),
            children: [
              if (store.lastError != null)
                ErrorBanner(
                  message: store.lastError!,
                  onDismiss: store.dismissError,
                ),
              if (!store.backendAlive)
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.cloud_off),
                    title: Text('Backend unavailable'),
                    subtitle: Text(
                        'Restart the app and try again.'),
                  ),
                ),
              if (_vpnError != null)
                ErrorBanner(
                    message: _vpnError!, onDismiss: () => setState(() {
                          _vpnError = null;
                        })),
              if (_consentNeeded && !connected)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.vpn_key_outlined),
                    title: const Text('VPN permission needed'),
                    subtitle: const Text(
                        'Android asks once to allow Connective to set up a VPN.'),
                    trailing: FilledButton(
                      key: const Key('android-vpn-consent'),
                      onPressed: () =>
                          widget.bridge.requestVpnConsent(),
                      child: const Text('Allow'),
                    ),
                  ),
                ),
              // Status hero.
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      StatusBadge(
                          label: ConnectionStates.label(state),
                          color: dot),
                      const SizedBox(height: 12),
                      Text(
                        connected
                            ? (store.activeServer?.displayName ??
                                'Connected')
                            : (target != null
                                ? target.displayName
                                : 'No server selected'),
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600),
                        textAlign: TextAlign.center,
                      ),
                      if (store.headerLatency.isNotEmpty)
                        Padding(
                          padding:
                              const EdgeInsets.only(top: 4),
                          child: Text(
                            store.headerLatency,
                            style: const TextStyle(
                                color: ConnectiveTheme
                                    .textSecondary),
                          ),
                        ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: FilledButton.icon(
                          key: const Key(
                              'android-connect-button'),
                          onPressed: busy
                              ? null
                              : _onConnectPressed,
                          icon: busy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child:
                                      CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white))
                              : Icon(connected
                                  ? Icons.power_settings_new
                                  : Icons.power_settings_new_outlined),
                          label: Text(
                              connected
                                  ? 'Disconnect'
                                  : 'Connect',
                              style: const TextStyle(
                                  fontSize: 16)),
                        ),
                      ),
                      if (!_vpnGranted && !connected)
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            'First connect asks for Android VPN permission.',
                            style: TextStyle(
                                fontSize: 12,
                                color: ConnectiveTheme
                                    .textSecondary),
                            textAlign: TextAlign.center,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SectionHeader(title: 'LIVE STATS'),
              _StatsCard(store: store),
              const SectionHeader(title: 'SERVER'),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.dns_outlined),
                  title: Text(store.autoMode
                      ? 'AUTO — best server'
                      : (store.selectedServer?.displayName ??
                          'Select a server')),
                  subtitle: Text(store.autoMode
                      ? 'Measured + hysteresis selection'
                      : 'Pinned manual selection'),
                  trailing:
                      const Icon(Icons.chevron_right),
                  onTap: widget.onOpenServers,
                ),
              ),
              if (state == ConnectionStates.error)
                Padding(
                  padding:
                      const EdgeInsets.only(top: 8),
                  child: Text(
                    'Last error: ${store.lastError ?? 'see Logs'}',
                    style: const TextStyle(
                        color: ConnectiveTheme.danger,
                        fontSize: 12),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _StatsCard extends StatelessWidget {
  final AppStore store;

  const _StatsCard({required this.store});

  @override
  Widget build(BuildContext context) {
    final s = store.stats;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          mainAxisAlignment:
              MainAxisAlignment.spaceAround,
          children: [
            _stat('↓', _rate(s.downRate), 'Down'),
            _stat('↑', _rate(s.upRate), 'Up'),
            _stat('⏱', _duration(s.durationMs), 'Time'),
          ],
        ),
      ),
    );
  }

  Widget _stat(String icon, String value, String label) {
    return Column(
      children: [
        Text('$icon $value',
            style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(label,
            style: const TextStyle(
                fontSize: 11,
                color: ConnectiveTheme.textSecondary)),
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
