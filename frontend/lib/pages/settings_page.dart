import 'package:flutter/material.dart';

import '../models/update.dart';
import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../widgets/common.dart';
import '../widgets/honey.dart';

/// Organized settings (§13): Connection / Auto Server / Subscriptions /
/// Appearance / Advanced (core paths) — progressive disclosure, no giant
/// dump. Everything persists through the backend.
class SettingsPage extends StatelessWidget {
  final AppStore store;

  const SettingsPage({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final s = store.settings;
        return ListView(
          key: const Key('settings-scroll'),
          padding: const EdgeInsets.fromLTRB(
              ConnectiveTheme.pad, 24, ConnectiveTheme.pad, 32),
          children: [
            const PageHeader(
              eyebrow: 'Preferences',
              title: 'Make it yours',
              subtitle:
                  'Small decisions that shape how Connective behaves and feels.',
            ),
            if (store.lastError != null)
              ErrorBanner(
                message: store.lastError!,
                onDismiss: store.dismissError,
              ),
            const SectionHeader(title: 'Connection'),
            _Group(
              children: [
                SwitchListTile(
                  secondary: const _LeadIcon(Icons.power_settings_new_rounded),
                  title: const Text('Auto-connect on startup'),
                  value: s.autoConnect,
                  onChanged: (v) =>
                      store.updateSettings(s.copyWith(autoConnect: v)),
                ),
                SwitchListTile(
                  secondary: const _LeadIcon(Icons.sync_rounded),
                  title: const Text('Update subscriptions on startup'),
                  value: s.updateOnStart,
                  onChanged: (v) =>
                      store.updateSettings(s.copyWith(updateOnStart: v)),
                ),
                _NumberTile(
                  icon: Icons.lan_outlined,
                  title: 'Local proxy port',
                  subtitle: 'Mixed SOCKS5+HTTP inbound',
                  fieldKey: ValueKey(s.mixedPort),
                  value: '${s.mixedPort}',
                  onSubmitted: (v) => store.updateSettings(s.copyWith(
                      mixedPort: int.tryParse(v) ?? s.mixedPort)),
                ),
              ],
            ),
            const SectionHeader(title: 'Auto server'),
            _Group(
              children: [
                _NumberTile(
                  icon: Icons.monitor_heart_outlined,
                  title: 'Health check interval',
                  subtitle: 'Seconds between path probes',
                  fieldKey: ValueKey(s.healthIntervalSec),
                  value: '${s.healthIntervalSec}',
                  onSubmitted: (v) => store.updateSettings(s.copyWith(
                      healthIntervalSec:
                          int.tryParse(v) ?? s.healthIntervalSec)),
                ),
                _NumberTile(
                  icon: Icons.timer_outlined,
                  title: 'Test timeout',
                  subtitle: 'Milliseconds per server test',
                  fieldKey: ValueKey(s.testTimeoutMs),
                  value: '${s.testTimeoutMs}',
                  onSubmitted: (v) => store.updateSettings(s.copyWith(
                      testTimeoutMs: int.tryParse(v) ?? s.testTimeoutMs)),
                ),
                _NumberTile(
                  icon: Icons.speed_rounded,
                  title: 'Test concurrency',
                  subtitle: 'Parallel server tests',
                  fieldKey: ValueKey(s.testConcurrency),
                  value: '${s.testConcurrency}',
                  onSubmitted: (v) => store.updateSettings(s.copyWith(
                      testConcurrency: int.tryParse(v) ?? s.testConcurrency)),
                ),
              ],
            ),
            const SectionHeader(title: 'Appearance'),
            SurfaceCard(
              padding: const EdgeInsets.all(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => store.updateSettings(s.copyWith(theme: 'dark')),
                child: Row(
                  children: [
                    Container(
                      width: 66,
                      height: 46,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF241D15), Color(0xFF0E0C09)],
                        ),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: ConnectiveTheme.border),
                      ),
                      child: Stack(
                        children: [
                          Positioned(
                            left: 7,
                            top: 7,
                            child: Container(
                              width: 12,
                              height: 32,
                              decoration: BoxDecoration(
                                color: const Color(0xFF17130E),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 25,
                            top: 9,
                            child: Container(
                              width: 24,
                              height: 5,
                              decoration: BoxDecoration(
                                gradient: ConnectiveTheme.honeyGradient,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 25,
                            top: 19,
                            child: Container(
                              width: 32,
                              height: 4,
                              decoration: BoxDecoration(
                                color: ConnectiveTheme.border,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 25,
                            top: 27,
                            child: Container(
                              width: 20,
                              height: 4,
                              decoration: BoxDecoration(
                                color: ConnectiveTheme.borderSubtle,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 13),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Dark theme',
                              style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600)),
                          SizedBox(height: 2),
                          Text('Midnight honey · warm charcoal',
                              style: TextStyle(
                                  fontSize: 11.5,
                                  color: ConnectiveTheme.textSecondary)),
                        ],
                      ),
                    ),
                    Container(
                      width: 20,
                      height: 20,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: ConnectiveTheme.accent,
                      ),
                      child: const Icon(Icons.check_rounded,
                          size: 13, color: ConnectiveTheme.onAccent),
                    ),
                  ],
                ),
              ),
            ),
            const SectionHeader(title: 'Updates'),
            SurfaceCard(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      const _LeadIcon(Icons.auto_awesome_outlined),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Current version',
                                style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500)),
                            SizedBox(height: 2),
                            Text('Stable channel',
                                style: TextStyle(
                                    fontSize: 11.5,
                                    color: ConnectiveTheme.textSecondary)),
                          ],
                        ),
                      ),
                      Text(
                        store.updateCurrent.isEmpty
                            ? '—'
                            : store.updateCurrent,
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()]),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Divider(height: 1),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 2),
                    leading: const _LeadIcon(Icons.tune_rounded),
                    title: const Text('Update channel'),
                    trailing: DropdownButton<String>(
                      value:
                          const ['stable', 'beta', 'dev'].contains(s.updateChannel)
                              ? s.updateChannel
                              : 'stable',
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(value: 'stable', child: Text('Stable')),
                        DropdownMenuItem(value: 'beta', child: Text('Beta')),
                        DropdownMenuItem(value: 'dev', child: Text('Dev')),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          store.updateSettings(s.copyWith(updateChannel: v));
                        }
                      },
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 2),
                    secondary: const _LeadIcon(Icons.update_rounded),
                    title: const Text('Check automatically'),
                    subtitle:
                        const Text('Background check at most every few hours'),
                    value: s.updateAutoCheck,
                    onChanged: (v) =>
                        store.updateSettings(s.copyWith(updateAutoCheck: v)),
                  ),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 2),
                    leading: const _LeadIcon(Icons.history_rounded),
                    title: const Text('Last checked'),
                    trailing: Text(store.updateLastCheckLabel(),
                        style: const TextStyle(
                            fontSize: 12,
                            color: ConnectiveTheme.textSecondary)),
                  ),
                  const SizedBox(height: 2),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('settings-check-updates'),
                      onPressed: store.updateBusy
                          ? null
                          : () => store.checkForUpdates(),
                      icon: store.updateState == UpdateStates.checking
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.sync_rounded, size: 17),
                      label: Text(
                          'Check for updates — ${UpdateStates.label(store.updateState)}'),
                    ),
                  ),
                ],
              ),
            ),
            const SectionHeader(title: 'Notifications'),
            _Group(
              children: [
                SwitchListTile(
                  secondary: const _LeadIcon(Icons.notifications_none_rounded),
                  title: const Text('Desktop notifications'),
                  subtitle: const Text(
                      'Connect, failover, updates (never spam)'),
                  value: store.notificationsEnabled,
                  onChanged: (v) => store.setNotifications(v),
                ),
                SwitchListTile(
                  secondary: const _LeadIcon(Icons.rocket_launch_outlined),
                  title: const Text('Launch on login'),
                  subtitle:
                      const Text('Start Connective with the desktop session'),
                  value: store.launchOnLogin,
                  onChanged: (v) => store.setLaunchOnLogin(v),
                ),
              ],
            ),
            const SectionHeader(title: 'Advanced'),
            _Group(
              children: [
                _pathTile(context, 'sing-box binary', s.corePath, 'Core',
                    (v) => store.updateSettings(s.copyWith(corePath: v))),
                _pathTile(context, 'Privileged helper', s.helperPath, 'Helper',
                    (v) => store.updateSettings(s.copyWith(helperPath: v))),
                _NumberTile(
                  icon: Icons.api_rounded,
                  title: 'Clash API port',
                  subtitle: 'Local stats/control (127.0.0.1 only)',
                  fieldKey: ValueKey(s.clashApiPort),
                  value: '${s.clashApiPort}',
                  onSubmitted: (v) => store.updateSettings(s.copyWith(
                      clashApiPort: int.tryParse(v) ?? s.clashApiPort)),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 14, 4, 0),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 13, color: ConnectiveTheme.textMuted),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Port and path changes apply on the next connect.',
                      style: TextStyle(
                          color: ConnectiveTheme.textMuted, fontSize: 11.5),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _pathTile(BuildContext context, String title, String value,
      String label, void Function(String) save) {
    final c = TextEditingController(text: value);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      leading: const _LeadIcon(Icons.folder_outlined),
      title: Text(title),
      subtitle: Text(value.isEmpty ? 'Auto-detect' : value,
          overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.edit_outlined, size: 16),
      onTap: () async {
        await showDialog(
          context: context,
          builder: (d) => AlertDialog(
            title: Text(title),
            content: TextField(
                controller: c,
                decoration: const InputDecoration(
                    labelText: 'Absolute path (empty = auto)')),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(d),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () {
                    Navigator.pop(d);
                    save(c.text.trim());
                  },
                  child: const Text('Save')),
            ],
          ),
        );
      },
    );
  }
}

class _Group extends StatelessWidget {
  final List<Widget> children;
  const _Group({required this.children});

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(children: children),
    );
  }
}

class _LeadIcon extends StatelessWidget {
  final IconData icon;
  const _LeadIcon(this.icon);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: ConnectiveTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: ConnectiveTheme.borderSubtle),
      ),
      child: Icon(icon, size: 16, color: ConnectiveTheme.textSecondary),
    );
  }
}

class _NumberTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Key fieldKey;
  final String value;
  final ValueChanged<String> onSubmitted;

  const _NumberTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.fieldKey,
    required this.value,
    required this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      leading: _LeadIcon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: SizedBox(
        width: 86,
        child: TextFormField(
          key: fieldKey,
          initialValue: value,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.end,
          decoration: const InputDecoration(
            isDense: true,
            contentPadding:
                EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          ),
          onFieldSubmitted: onSubmitted,
        ),
      ),
    );
  }
}
