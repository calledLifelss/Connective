import 'package:flutter/material.dart';

import '../services/android_bridge.dart';
import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../widgets/common.dart';

/// Android settings: only what the Android prototype implements.
/// Deliberately absent (desktop-only, hidden rather than faked):
/// auto-connect on boot (out of scope, engine forces off), sing-box /
/// helper paths, local proxy port (no mixed inbound on Android),
/// updater channel/checks, launch-on-login, theme selection.
class AndroidSettingsPage extends StatefulWidget {
  final AppStore store;
  final AndroidBridge bridge;

  const AndroidSettingsPage(
      {super.key, required this.store, required this.bridge});

  @override
  State<AndroidSettingsPage> createState() =>
      _AndroidSettingsPageState();
}

class _AndroidSettingsPageState
    extends State<AndroidSettingsPage> {
  final _pkgCtrl = TextEditingController();
  String? _pkgError;
  List<Map<String, dynamic>> _installed = [];
  bool _loadingApps = false;
  Map<String, dynamic>? _lockdown;

  @override
  void dispose() {
    _pkgCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadApps() async {
    setState(() => _loadingApps = true);
    try {
      final apps = await widget.bridge.installedApps();
      final lock = await widget.bridge.lockdown();
      if (!mounted) return;
      setState(() {
        _installed = apps;
        _lockdown = lock;
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingApps = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final t = ConnectiveTheme.of(context);
        final store = widget.store;
        final s = store.settings;
        return ListView(
          key: const Key('android-settings-scroll'),
          padding: const EdgeInsets.all(ConnectiveTheme.s16),
          children: [
            if (store.lastError != null)
              ErrorBanner(
                message: store.lastError!,
                onDismiss: store.dismissError,
              ),
            const SectionHeader(title: 'ROUTING'),
            Card(
              child: RadioGroup<String>(
                groupValue: s.routingMode,
                onChanged: (v) => store.updateSettings(
                    s.copyWith(routingMode: v!)),
                child: const Column(
                  children: [
                    RadioListTile<String>(
                      title: Text('Global'),
                      subtitle: Text(
                          'Almost everything goes through the proxy'),
                      value: 'global',
                    ),
                    RadioListTile<String>(
                      title: Text('Rules'),
                      subtitle: Text(
                          'Bypass LAN/private, route the rest by rule'),
                      value: 'rules',
                    ),
                  ],
                ),
              ),
            ),
            const SectionHeader(title: 'DNS'),
            Card(
              child: RadioGroup<String>(
                groupValue: s.dnsMode,
                onChanged: (v) => store.updateSettings(
                    s.copyWith(dnsMode: v!)),
                child: const Column(
                  children: [
                    RadioListTile<String>(
                      title: Text('Proxy-aware'),
                      subtitle: Text(
                          'Lookups go through the tunnel (anti-leak)'),
                      value: 'proxy-aware',
                    ),
                    RadioListTile<String>(
                      title: Text('System'),
                      subtitle: Text(
                          'Use the network resolver directly'),
                      value: 'system',
                    ),
                  ],
                ),
              ),
            ),
            const SectionHeader(title: 'KILL SWITCH'),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('Reconnect on drop'),
                    subtitle: const Text(
                        'Never leave the tunnel silently down after an unexpected drop'),
                    value: s.killSwitch,
                    onChanged: (v) => store.updateSettings(
                        s.copyWith(killSwitch: v)),
                  ),
                  Padding(
                    padding:
                        const EdgeInsets.fromLTRB(ConnectiveTheme.s16, 0, ConnectiveTheme.s16, ConnectiveTheme.s12),
                    child: Text(
                      'No app can bypass the VPN while connected. '
                      'Full device lockdown ("Block connections without '
                      'VPN") is controlled by Android itself under '
                      'Settings → VPN → Always-on VPN — Connective '
                      'cannot enable it for you and will not pretend to.',
                      style: t.caption.copyWith(color: t.textSecondary),
                    ),
                  ),
                  if (_lockdown != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                          ConnectiveTheme.s16, 0, ConnectiveTheme.s16, ConnectiveTheme.s12),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Bypass allowed: ${_lockdown!['bypassAllowed']} • '
                          'System lockdown: ${_lockdown!['systemLockdown']}',
                          style: t.caption
                              .copyWith(color: t.textTertiary),
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                        ConnectiveTheme.s16, 0, ConnectiveTheme.s16, ConnectiveTheme.s12),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            widget.bridge.openVpnSettings(),
                        icon: const Icon(Icons.settings,
                            size: 18),
                        label: const Text(
                            'Open Android VPN settings'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SectionHeader(title: 'SPLIT TUNNELING'),
            Card(
              child: Column(
                children: [
                  RadioGroup<String>(
                    groupValue: s.splitMode,
                    onChanged: (v) => store.setSplitMode(v!),
                    child: const Column(
                      children: [
                        RadioListTile<String>(
                          title: Text('Off'),
                          subtitle: Text(
                              'Everything uses the VPN'),
                          value: 'off',
                        ),
                        RadioListTile<String>(
                          title: Text('Bypass'),
                          subtitle: Text(
                              'Listed apps skip the VPN'),
                          value: 'bypass',
                        ),
                        RadioListTile<String>(
                          title: Text('Only'),
                          subtitle: Text(
                              'Only listed apps use the VPN'),
                          value: 'only',
                        ),
                      ],
                    ),
                  ),
                  if (s.splitMode != 'off') ...[
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.all(ConnectiveTheme.s12),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _pkgCtrl,
                              decoration: InputDecoration(
                                hintText:
                                    'com.example.app',
                                labelText:
                                    'Package name',
                                errorText: _pkgError,
                                border:
                                    const OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: ConnectiveTheme.s8),
                          FilledButton(
                            onPressed: () async {
                              final v = _pkgCtrl.text
                                  .trim();
                              if (v.isEmpty) return;
                              await store
                                  .addSplitApp(v);
                              if (store.lastError !=
                                  null) {
                                setState(() =>
                                    _pkgError =
                                        store.lastError);
                              } else {
                                _pkgCtrl.clear();
                                setState(() =>
                                    _pkgError = null);
                              }
                            },
                            child: const Text('Add'),
                          ),
                        ],
                      ),
                    ),
                    for (final id in s.splitApps)
                      ListTile(
                        dense: true,
                        leading: const Icon(
                            Icons.android,
                            size: 20),
                        title: Text(id),
                        trailing: IconButton(
                          icon: const Icon(
                              Icons.close,
                              size: 18),
                          onPressed: () => store
                              .removeSplitApp(id),
                        ),
                      ),
                    Padding(
                      padding:
                          const EdgeInsets.fromLTRB(
                              ConnectiveTheme.s12, 0, ConnectiveTheme.s12, ConnectiveTheme.s12),
                      child: SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _loadingApps
                              ? null
                              : _loadApps,
                          icon: const Icon(
                              Icons.apps,
                              size: 18),
                          label: Text(_installed
                                  .isEmpty
                              ? 'Show installed apps'
                              : 'Refresh installed apps'),
                        ),
                      ),
                    ),
                    if (_loadingApps)
                      const Padding(
                        padding:
                            EdgeInsets.only(bottom: ConnectiveTheme.s12),
                        child:
                            CircularProgressIndicator(),
                      ),
                    for (final app in _installed)
                      CheckboxListTile(
                        dense: true,
                        title: Text(
                            '${app['label'] ?? app['packageName']}'),
                        subtitle: Text(
                            '${app['packageName']}'),
                        value: s.splitApps.contains(
                            app['packageName']),
                        onChanged: (v) => store
                            .setSplitAppSelected(
                                '${app['packageName']}',
                                v ?? false),
                      ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(
                          ConnectiveTheme.s16, 0, ConnectiveTheme.s16, ConnectiveTheme.s12),
                      child: Text(
                        'Only launchable apps are listed (no broad package-visibility permission). Any package can still be added by name above.',
                        style: TextStyle(
                            fontSize: ConnectiveTheme.fs12,
                            color: ConnectiveTheme
                                .textSecondary),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SectionHeader(title: 'CONNECTION'),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    title:
                        const Text('Update subscriptions on startup'),
                    value: s.updateOnStart,
                    onChanged: (v) => store.updateSettings(
                        s.copyWith(updateOnStart: v)),
                  ),
                  _intTile(
                      'Health check interval (s)',
                      s.healthIntervalSec,
                      (v) => store.updateSettings(s.copyWith(
                          healthIntervalSec: v))),
                  _intTile(
                      'Test timeout (ms)',
                      s.testTimeoutMs,
                      (v) => store.updateSettings(s.copyWith(
                          testTimeoutMs: v))),
                  _intTile(
                      'Interface MTU',
                      s.mtu,
                      (v) => store.updateSettings(
                          s.copyWith(mtu: v))),
                ],
              ),
            ),
            const SectionHeader(title: 'NOTIFICATIONS'),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('Status notifications'),
                    subtitle: const Text(
                        'Connect, failover (never spam)'),
                    value: store.notificationsEnabled,
                    onChanged: (v) =>
                        store.setNotifications(v),
                  ),
                ],
              ),
            ),
            const SectionHeader(title: 'ABOUT THIS PROTOTYPE'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(ConnectiveTheme.s16),
                child: Text(
                  'No boot auto-connect. No self-update. '
                  'Settings apply on the next connect while connected.',
                  style: t.caption.copyWith(color: t.textSecondary),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _intTile(
      String title, int value, void Function(int) save) {
    return ListTile(
      title: Text(title),
      trailing: SizedBox(
        width: 90,
        child: TextFormField(
          key: ValueKey('$title-$value'),
          initialValue: '$value',
          keyboardType: TextInputType.number,
          textAlign: TextAlign.end,
          onFieldSubmitted: (v) {
            final n = int.tryParse(v);
            if (n != null) save(n);
          },
        ),
      ),
    );
  }
}
