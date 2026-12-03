import 'package:flutter/material.dart';

import '../models/connection_state.dart';
import '../models/server.dart';
import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../utils/country.dart';
import '../widgets/common.dart';
import '../widgets/honey.dart';
import 'server_dialogs.dart';

/// One server row: flag + name + protocol line + latency, with an
/// inline expandable detail section. Hierarchy is carried by
/// typography, spacing and soft states — not nested cards.
///
/// Priority (left → right): favorite star, flag, selection radio,
/// name + protocol, latency, health, expand chevron. Secondary info
/// (protocol, subscription, diagnostics) stays muted.
class ServerRow extends StatefulWidget {
  final AppStore store;
  final Server server;
  final String? subscriptionName;

  const ServerRow(
      {super.key,
      required this.store,
      required this.server,
      this.subscriptionName});

  @override
  State<ServerRow> createState() => _ServerRowState();
}

class _ServerRowState extends State<ServerRow> {
  bool _hover = false;

  AppStore get store => widget.store;
  Server get server => widget.server;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final expanded = store.isExpandedServer(server.id);
        final testing = store.testingServers.contains(server.id);
        final isActive = store.activeServerId == server.id &&
            ConnectionStates.isConnected(store.connectionState);
        final isSelected =
            !store.autoMode && store.selectedServerId == server.id;
        final code = countryCodeOf(
            country: server.country, displayName: server.displayName);
        final highlighted = isActive || isSelected;

        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 230),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.symmetric(vertical: 3),
            decoration: BoxDecoration(
              gradient: isActive
                  ? LinearGradient(colors: [
                      ConnectiveTheme.success.withValues(alpha: 0.10),
                      ConnectiveTheme.surface.withValues(alpha: 0.30),
                    ])
                  : isSelected
                      ? LinearGradient(colors: [
                          ConnectiveTheme.accent.withValues(alpha: 0.10),
                          ConnectiveTheme.surface.withValues(alpha: 0.25),
                        ])
                      : null,
              color: highlighted
                  ? null
                  : _hover
                      ? ConnectiveTheme.surfaceElevated.withValues(alpha: 0.55)
                      : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isActive
                    ? ConnectiveTheme.success.withValues(alpha: 0.34)
                    : isSelected
                        ? ConnectiveTheme.accent.withValues(alpha: 0.34)
                        : _hover
                            ? ConnectiveTheme.border
                            : ConnectiveTheme.borderSubtle
                                .withValues(alpha: 0.55),
              ),
              boxShadow: highlighted
                  ? [
                      BoxShadow(
                        color: (isActive
                                ? ConnectiveTheme.success
                                : ConnectiveTheme.accent)
                            .withValues(alpha: 0.06),
                        blurRadius: 22,
                        offset: const Offset(0, 8),
                      ),
                    ]
                  : null,
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => store.toggleServer(server.id),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // Favorite: subtle star, never dominates the row.
                          SizedBox(
                            width: 30,
                            height: 32,
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                  minWidth: 30, minHeight: 32),
                              icon: Icon(
                                server.favorite
                                    ? Icons.star_rounded
                                    : Icons.star_border_rounded,
                                size: 17,
                                color: server.favorite
                                    ? ConnectiveTheme.warning
                                    : ConnectiveTheme.textMuted,
                              ),
                              tooltip: server.favorite
                                  ? 'Remove from favorites'
                                  : 'Mark as favorite',
                              onPressed: () =>
                                  store.toggleFavorite(server.id),
                            ),
                          ),
                          CountryFlag(code: code, width: 24, height: 17),
                          const SizedBox(width: 4),
                          // Manual selection control: obvious, keyboard
                          // accessible, never starts a connection by itself.
                          SizedBox(
                            width: 32,
                            height: 32,
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              icon: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 180),
                                child: Icon(
                                  isSelected
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_unchecked,
                                  key: ValueKey(isSelected),
                                  size: 17,
                                  color: isSelected
                                      ? ConnectiveTheme.accent
                                      : ConnectiveTheme.textMuted,
                                ),
                              ),
                              tooltip: isSelected
                                  ? 'Selected for connection'
                                  : 'Select for connection',
                              onPressed: () => isSelected
                                  ? store.selectServer('auto')
                                  : store.selectServer(server.id),
                            ),
                          ),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(server.displayName,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13.5,
                                              letterSpacing: -0.1,
                                              height: 1.25)),
                                    ),
                                    if (isActive) ...[
                                      const SizedBox(width: 8),
                                      const _RowChip(
                                        label: 'CONNECTED',
                                        color: ConnectiveTheme.success,
                                        icon: Icons.check,
                                      ),
                                    ] else if (isSelected) ...[
                                      const SizedBox(width: 8),
                                      const Text('SELECTED',
                                          style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.7,
                                              color: ConnectiveTheme.accent)),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  _subline(server, widget.subscriptionName),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 11.5,
                                      height: 1.25,
                                      color: ConnectiveTheme.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (testing)
                            const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2))
                          else
                            Tooltip(
                              message: server.latencyMs < 0
                                  ? 'Not tested yet'
                                  : 'Latency: ${server.latencyMs} ms',
                              child: SizedBox(
                                width: 72,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.signal_cellular_alt_rounded,
                                        size: 13,
                                        color: _latencyColor(server)),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(server.latencyLabel,
                                          textAlign: TextAlign.end,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: server.latencyMs < 0
                                                  ? ConnectiveTheme.textMuted
                                                  : ConnectiveTheme
                                                      .textPrimary,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures()
                                              ])),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          const SizedBox(width: 8),
                          Tooltip(
                            message: 'Health: ${server.health}',
                            child: HealthBadge(
                                health: server.health, compact: true),
                          ),
                          const SizedBox(width: 4),
                          AnimatedRotation(
                            turns: expanded ? 0.5 : 0,
                            duration: const Duration(milliseconds: 240),
                            curve: Curves.easeOutCubic,
                            child: const Icon(Icons.expand_more_rounded,
                                size: 18, color: ConnectiveTheme.textMuted),
                          ),
                        ],
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topCenter,
                        child: expanded
                            ? _detail(context,
                                isSelected: isSelected, isActive: isActive)
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  static String _subline(Server s, String? subName) {
    final parts = <String>[s.compactInfo];
    if (subName != null && subName.isNotEmpty) parts.add(subName);
    return parts.join('  ·  ');
  }

  static Color _latencyColor(Server s) {
    if (s.latencyMs < 0) return ConnectiveTheme.textMuted;
    if (s.latencyMs < 120) return ConnectiveTheme.success;
    if (s.latencyMs < 300) return ConnectiveTheme.warning;
    return ConnectiveTheme.textSecondary;
  }

  Widget _detail(BuildContext context,
          {required bool isSelected, required bool isActive}) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: ConnectiveTheme.background.withValues(alpha: 0.32),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: ConnectiveTheme.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final row in server.detailRows())
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                          width: 104,
                          child: Text(row.key,
                              style: const TextStyle(
                                  fontSize: 11.5,
                                  color: ConnectiveTheme.textMuted))),
                      Expanded(
                          child: SelectableText(row.value,
                              style: const TextStyle(
                                  fontSize: 11.5,
                                  color: ConnectiveTheme.textSecondary))),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => store.connectToServer(server.id),
                    icon: const Icon(Icons.bolt_rounded, size: 15),
                    label: Text(isActive
                        ? 'Reconnect'
                        : ConnectionStates.isConnected(store.connectionState)
                            ? 'Switch'
                            : 'Connect'),
                  ),
                  OutlinedButton.icon(
                    onPressed: isSelected
                        ? null
                        : () => store.selectServer(server.id),
                    icon: const Icon(Icons.check_rounded, size: 15),
                    label: const Text('Select'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => store.testServers([server.id]),
                    icon: const Icon(Icons.speed_rounded, size: 15),
                    label: const Text('Test'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => showServerEditor(context, store, server),
                    icon: const Icon(Icons.edit_outlined, size: 15),
                    label: const Text('Edit'),
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_horiz_rounded, size: 18),
                    tooltip: 'More actions',
                    onSelected: (v) => _action(context, v),
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                      PopupMenuItem(
                          value: 'export', child: Text('Copy share link')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      );

  Future<void> _action(BuildContext context, String v) async {
    switch (v) {
      case 'duplicate':
        await store.duplicateServer(server.id);
        break;
      case 'export':
        final link = await store.exportServer(server.id);
        if (link != null && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Share link ready (${link.length} chars)')),
          );
        }
        break;
      case 'delete':
        final ok = await showDialog<bool>(
              context: context,
              builder: (c) => HoneyDialog(
                title: 'Delete server?',
                subtitle: 'This removes it from your saved endpoints',
                icon: Icons.delete_outline_rounded,
                width: 410,
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      style: FilledButton.styleFrom(
                        backgroundColor: ConnectiveTheme.danger,
                        foregroundColor: ConnectiveTheme.background,
                      ),
                      child: const Text('Delete')),
                ],
                child: Text('"${server.displayName}" will be removed.',
                    style: const TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: ConnectiveTheme.textSecondary)),
              ),
            ) ??
            false;
        if (ok) await store.removeServer(server.id);
        break;
    }
  }
}

class _RowChip extends StatelessWidget {
  final String label;
  final Color color;
  final IconData icon;

  const _RowChip(
      {required this.label, required this.color, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.32)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 3),
          Text(label,
              style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: color)),
        ],
      ),
    );
  }
}

/// Tiny uppercase label used next to latency (selected marker).
/// Kept for API compatibility; renders as flat text, not a pill.
class StatusDot extends StatelessWidget {
  final Color color;
  final String label;

  const StatusDot({super.key, required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Text(label.toUpperCase(),
        style: const TextStyle(
            color: ConnectiveTheme.textSecondary,
            fontSize: 10,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5));
  }
}