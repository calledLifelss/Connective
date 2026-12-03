import 'package:flutter/material.dart';

import '../models/running_app.dart';
import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../widgets/common.dart';
import '../widgets/honey.dart';

/// Routing + TUN + DNS + kill-switch + per-app split tunneling
/// (§9, §10). Every control maps to a real backend setting; applied on
/// change. Split-tunnel app rules render into the sing-box config on the
/// next connect; the picker lists currently-running apps first.
class RoutingPage extends StatefulWidget {
  final AppStore store;

  const RoutingPage({super.key, required this.store});

  @override
  State<RoutingPage> createState() => _RoutingPageState();
}

class _RoutingPageState extends State<RoutingPage> {
  final _addCtrl = TextEditingController();
  String _filter = '';
  String? _addError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.store.runningApps.isEmpty &&
          !widget.store.runningAppsLoading) {
        widget.store.refreshRunningApps();
      }
    });
  }

  @override
  void dispose() {
    _addCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final s = store.settings;
        return ListView(
          padding: const EdgeInsets.fromLTRB(
              ConnectiveTheme.pad, 24, ConnectiveTheme.pad, 32),
          children: [
            const PageHeader(
              eyebrow: 'Network',
              title: 'Routing & privacy',
              subtitle:
                  'Decide precisely what travels through the tunnel — and what stays local.',
            ),
            if (store.lastError != null)
              ErrorBanner(
                message: store.lastError!,
                onDismiss: store.dismissError,
              ),
            const SectionHeader(title: 'Routing mode'),
            SurfaceCard(
              padding: const EdgeInsets.all(6),
              child: Column(
                children: [
                  _ChoiceTile<String>(
                    value: 'global',
                    groupValue: s.routingMode,
                    icon: Icons.public_rounded,
                    title: 'Global',
                    subtitle: 'Almost everything goes through the proxy',
                    onChanged: (v) =>
                        store.updateSettings(s.copyWith(routingMode: v)),
                  ),
                  _ChoiceTile<String>(
                    value: 'rules',
                    groupValue: s.routingMode,
                    icon: Icons.account_tree_outlined,
                    title: 'Rules',
                    subtitle: 'Bypass LAN/private, route the rest by rule',
                    onChanged: (v) =>
                        store.updateSettings(s.copyWith(routingMode: v)),
                  ),
                ],
              ),
            ),
            const SectionHeader(title: 'TUN'),
            SurfaceCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 14),
                    secondary: _SectionIcon(
                      icon: Icons.shield_outlined,
                      active: s.tunEnabled,
                    ),
                    title: const Text('Enable TUN'),
                    subtitle: const Text(
                        'Capture device traffic (needs elevation on connect)'),
                    value: s.tunEnabled,
                    onChanged: (v) =>
                        store.updateSettings(s.copyWith(tunEnabled: v)),
                  ),
                  const Divider(height: 1, indent: 14, endIndent: 14),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    child: Row(
                      children: [
                        const _SectionIcon(icon: Icons.straighten_rounded),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Interface MTU',
                                  style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w500)),
                              SizedBox(height: 2),
                              Text('Lower it if large packets misbehave',
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      color: ConnectiveTheme.textSecondary)),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 88,
                          child: TextFormField(
                            key: ValueKey(s.mtu),
                            initialValue: '${s.mtu}',
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.end,
                            decoration: const InputDecoration(
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 9),
                            ),
                            onFieldSubmitted: (v) {
                              final mtu = int.tryParse(v) ?? s.mtu;
                              store.updateSettings(s.copyWith(mtu: mtu));
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SectionHeader(title: 'DNS'),
            SurfaceCard(
              padding: const EdgeInsets.all(6),
              child: Column(
                children: [
                  _ChoiceTile<String>(
                    value: 'proxy-aware',
                    groupValue: s.dnsMode,
                    icon: Icons.travel_explore_rounded,
                    title: 'Proxy-aware',
                    subtitle: 'DNS through the proxy (anti-leak)',
                    onChanged: (v) =>
                        store.updateSettings(s.copyWith(dnsMode: v)),
                  ),
                  _ChoiceTile<String>(
                    value: 'system',
                    groupValue: s.dnsMode,
                    icon: Icons.computer_rounded,
                    title: 'System',
                    subtitle: 'Leave the OS resolver alone',
                    onChanged: (v) =>
                        store.updateSettings(s.copyWith(dnsMode: v)),
                  ),
                ],
              ),
            ),
            const SectionHeader(title: 'Kill switch'),
            SurfaceCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                secondary:
                    _SectionIcon(icon: Icons.block_rounded, active: s.killSwitch),
                title: const Text('Kill switch'),
                subtitle: const Text(
                    'Block non-tunnel egress (nftables, needs elevation)'),
                value: s.killSwitch,
                onChanged: (v) =>
                    store.updateSettings(s.copyWith(killSwitch: v)),
              ),
            ),
            const SectionHeader(title: 'Split tunneling'),
            SurfaceCard(
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ChoiceTile<String>(
                    value: 'off',
                    groupValue: s.splitMode,
                    icon: Icons.layers_clear_outlined,
                    title: 'Off',
                    subtitle: 'Everything follows the routing mode above',
                    onChanged: (v) => store.setSplitMode(v),
                  ),
                  _ChoiceTile<String>(
                    value: 'bypass',
                    groupValue: s.splitMode,
                    icon: Icons.call_split_rounded,
                    title: 'Bypass VPN for these apps',
                    subtitle:
                        'Listed apps connect directly, rest uses the VPN',
                    onChanged: (v) => store.setSplitMode(v),
                  ),
                  _ChoiceTile<String>(
                    value: 'only',
                    groupValue: s.splitMode,
                    icon: Icons.filter_alt_outlined,
                    title: 'Only these apps use VPN',
                    subtitle:
                        'Listed apps use the VPN, rest connects directly',
                    onChanged: (v) => store.setSplitMode(v),
                  ),
                  if (s.splitMode != 'off') ...[
                    const Divider(height: 1, indent: 8, endIndent: 8),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('split-app-add-field'),
                              controller: _addCtrl,
                              decoration: InputDecoration(
                                hintText:
                                    'Add app by exe name (e.g. firefox)',
                                isDense: true,
                                border: const OutlineInputBorder(),
                                errorText: _addError,
                              ),
                              onChanged: (_) {
                                if (_addError != null) {
                                  setState(() => _addError = null);
                                }
                              },
                              onSubmitted: (_) => _add(store),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            key: const Key('split-app-add-button'),
                            onPressed: () => _add(store),
                            child: const Text('Add'),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                      child: TextField(
                        decoration: const InputDecoration(
                          hintText: 'Filter apps…',
                          isDense: true,
                          prefixIcon: Icon(Icons.search_rounded, size: 18),
                        ),
                        onChanged: (v) =>
                            setState(() => _filter = v.trim().toLowerCase()),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                      child: Row(
                        children: [
                          const Icon(Icons.monitor_heart_outlined,
                              size: 13, color: ConnectiveTheme.textMuted),
                          const SizedBox(width: 5),
                          const Text('Running apps appear first',
                              style: TextStyle(
                                  color: ConnectiveTheme.textMuted,
                                  fontSize: 11)),
                          const Spacer(),
                          if (store.runningAppsLoading)
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          else
                            TextButton(
                              onPressed: store.refreshRunningApps,
                              child: const Text('Refresh'),
                            ),
                        ],
                      ),
                    ),
                    for (final row in _visibleRows(store))
                      CheckboxListTile(
                        key: ValueKey('split-app-${row.id}'),
                        dense: true,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 8),
                        controlAffinity: ListTileControlAffinity.leading,
                        value: row.selected,
                        onChanged: (_) =>
                            store.setSplitAppSelected(row.id, !row.selected),
                        title: Text(row.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13)),
                        subtitle: row.running
                            ? Text(
                                'Running${row.count > 1 ? ' ×${row.count}' : ''} · ${row.id}',
                                style: const TextStyle(fontSize: 11),
                              )
                            : Text('Not running · ${row.id}',
                                style: const TextStyle(fontSize: 11)),
                        secondary: Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: row.running
                                ? ConnectiveTheme.success
                                : ConnectiveTheme.textSecondary
                                    .withValues(alpha: 0.4),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    if (_visibleRows(store).isEmpty)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(8, 8, 8, 14),
                        child: Text(
                          'No apps match. Add one by exe name above.',
                          style: TextStyle(
                              color: ConnectiveTheme.textSecondary,
                              fontSize: 12),
                        ),
                      ),
                    const SizedBox(height: 6),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
              decoration: BoxDecoration(
                color: ConnectiveTheme.surface.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: ConnectiveTheme.borderSubtle),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 15, color: ConnectiveTheme.textMuted),
                  SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Routing, TUN, kill-switch and split-tunnel changes apply on the next connect. Per-app rules need TUN enabled.',
                      style: TextStyle(
                          color: ConnectiveTheme.textMuted,
                          fontSize: 11.5,
                          height: 1.45),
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

  void _add(AppStore store) {
    final raw = _addCtrl.text.trim();
    if (raw.isEmpty) return;
    // Validate client-side with the same rules as the daemon
    // (apps.NormalizeAppID) so bad input gets an inline error instead of
    // a bounced settings.update (B15).
    final id = normalizeSplitAppId(raw);
    if (id == null) {
      setState(() => _addError =
          'Enter an executable name like "firefox" '
          '(letters, digits, . _ - +).');
      return;
    }
    setState(() => _addError = null);
    store.addSplitApp(id);
    _addCtrl.clear();
  }

  List<SplitAppRow> _visibleRows(AppStore store) {
    final rows = store.splitAppRows();
    if (_filter.isEmpty) return rows;
    return rows
        .where((r) =>
            r.name.toLowerCase().contains(_filter) ||
            r.id.toLowerCase().contains(_filter))
        .toList();
  }
}

class _SectionIcon extends StatelessWidget {
  final IconData icon;
  final bool active;

  const _SectionIcon({required this.icon, this.active = false});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: active
            ? ConnectiveTheme.accent.withValues(alpha: 0.12)
            : ConnectiveTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: active
                ? ConnectiveTheme.accent.withValues(alpha: 0.25)
                : ConnectiveTheme.borderSubtle),
      ),
      child: Icon(icon,
          size: 17,
          color: active
              ? ConnectiveTheme.accent
              : ConnectiveTheme.textSecondary),
    );
  }
}

class _ChoiceTile<T> extends StatefulWidget {
  final T value;
  final T groupValue;
  final String title;
  final String subtitle;
  final IconData icon;
  final ValueChanged<T> onChanged;

  const _ChoiceTile({
    required this.value,
    required this.groupValue,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onChanged,
  });

  @override
  State<_ChoiceTile<T>> createState() => _ChoiceTileState<T>();
}

class _ChoiceTileState<T> extends State<_ChoiceTile<T>> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.value == widget.groupValue;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: selected,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => widget.onChanged(widget.value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 210),
              curve: Curves.easeOutCubic,
              margin: const EdgeInsets.symmetric(vertical: 2),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              decoration: BoxDecoration(
                gradient: selected
                    ? LinearGradient(colors: [
                        ConnectiveTheme.accent.withValues(alpha: 0.10),
                        ConnectiveTheme.accent.withValues(alpha: 0.025),
                      ])
                    : null,
                color: selected
                    ? null
                    : _hover
                        ? ConnectiveTheme.surfaceElevated
                            .withValues(alpha: 0.55)
                        : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: selected
                      ? ConnectiveTheme.accent.withValues(alpha: 0.24)
                      : Colors.transparent,
                ),
              ),
              child: Row(
                children: [
                  _SectionIcon(icon: widget.icon, active: selected),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.title,
                            style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: ConnectiveTheme.textPrimary)),
                        const SizedBox(height: 2),
                        Text(widget.subtitle,
                            style: const TextStyle(
                                fontSize: 11.5,
                                height: 1.35,
                                color: ConnectiveTheme.textSecondary)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: 19,
                    height: 19,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected
                          ? ConnectiveTheme.accent
                          : Colors.transparent,
                      border: Border.all(
                          color: selected
                              ? ConnectiveTheme.accent
                              : ConnectiveTheme.border,
                          width: 1.4),
                    ),
                    child: selected
                        ? const Icon(Icons.check_rounded,
                            size: 13, color: ConnectiveTheme.onAccent)
                        : null,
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
