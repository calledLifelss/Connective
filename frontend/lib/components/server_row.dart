import 'package:flutter/material.dart';

import '../models/connection_state.dart';
import '../models/server.dart';
import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../utils/country.dart';
import '../widgets/common.dart';
import '../widgets/honey.dart' show HoneyDialog;
import 'server_dialogs.dart';

/// One server row: favorite, flag, selection radio, name + protocol,
/// latency and health. Expanding the row reveals technical details and
/// the existing server actions.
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

  static const double _rowHeight = 52;
  static const double _radioSize = 18;
  static const double _radioDot = 8;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final t = ConnectiveTheme.of(context);
        final expanded = store.isExpandedServer(server.id);
        final testing = store.testingServers.contains(server.id);
        final isActive = store.activeServerId == server.id &&
            ConnectionStates.isConnected(store.connectionState);
        final isSelected =
            !store.autoMode && store.selectedServerId == server.id;
        final code = countryCodeOf(
            country: server.country, displayName: server.rawName);

        final background = isActive
            ? t.successTint
            : isSelected
                ? t.accentTint
                : _hover
                    ? t.surfaceHover
                    : ConnectiveTheme.transparent;

        return CFocusRing(
          radius: ConnectiveTheme.rSm,
          onActivate: () => store.toggleServer(server.id),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hover = true),
            onExit: (_) => setState(() => _hover = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => store.toggleServer(server.id),
              child: AnimatedContainer(
                duration:
                    ConnectiveMotion.dur(context, ConnectiveMotion.selection),
                curve: ConnectiveMotion.standard,
                color: background,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ConstrainedBox(
                      constraints:
                          const BoxConstraints(minHeight: _rowHeight),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: ConnectiveTheme.s16,
                          vertical: ConnectiveTheme.s6,
                        ),
                        child: LayoutBuilder(builder: (context, box) {
                          final compact =
                              box.maxWidth < ConnectiveTheme.compactRowWidth;
                          return Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            CIconButton(
                              icon: server.favorite
                                  ? Icons.star_rounded
                                  : Icons.star_border_rounded,
                              tooltip: server.favorite
                                  ? 'Remove from favorites'
                                  : 'Mark as favorite',
                              iconColor:
                                  server.favorite ? t.favorite : t.textTertiary,
                              onPressed: () => store.toggleFavorite(server.id),
                            ),
                            const SizedBox(width: ConnectiveTheme.s4),
                            CFlag(countryCode: code),
                            const SizedBox(width: ConnectiveTheme.s12),
                            _SelectionRadio(
                              selected: isSelected,
                              onTap: () => isSelected
                                  ? store.selectServer('auto')
                                  : store.selectServer(server.id),
                            ),
                            const SizedBox(width: ConnectiveTheme.s12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: ServerNameText(
                                          server.rawName,
                                          style: t.rowTitle.copyWith(
                                            color: t.textPrimary,
                                          ),
                                        ),
                                      ),
                                      if (isActive) ...[
                                        const SizedBox(
                                            width: ConnectiveTheme.s8),
                                        const _ConnectedChip(),
                                      ] else if (isSelected) ...[
                                        const SizedBox(
                                            width: ConnectiveTheme.s8),
                                        const CTag(label: 'SELECTED'),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: ConnectiveTheme.s2),
                                  Text(
                                    _subline(server, widget.subscriptionName),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: t.caption.copyWith(
                                      color: t.textTertiary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: ConnectiveTheme.s8),
                            _Latency(
                              server: server,
                              testing: testing,
                            ),
                            const SizedBox(width: ConnectiveTheme.s8),
                            if (!compact) ...[
                              Tooltip(
                                message: 'Health: ${server.health}',
                                child: _HealthTag(health: server.health),
                              ),
                              const SizedBox(width: ConnectiveTheme.s4),
                            ],
                            AnimatedRotation(
                              turns: expanded ? 0.5 : 0,
                              duration: ConnectiveMotion.dur(
                                  context, ConnectiveMotion.chevron),
                              curve: ConnectiveMotion.standard,
                              child: Icon(
                                Icons.expand_more_rounded,
                                size: 18,
                                color: t.textTertiary,
                              ),
                            ),
                          ],
                          );
                        }),
                      ),
                    ),
                    AnimatedSize(
                      duration:
                          ConnectiveMotion.dur(context, ConnectiveMotion.expand),
                      curve: ConnectiveMotion.standard,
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
        );
      },
    );
  }

  static String _subline(Server s, String? subName) {
    final parts = <String>[s.compactInfo];
    if (subName != null && subName.isNotEmpty) parts.add(subName);
    return parts.join('  ·  ');
  }

  Widget _detail(BuildContext context,
      {required bool isSelected, required bool isActive}) {
    final t = ConnectiveTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ConnectiveTheme.s16,
        0,
        ConnectiveTheme.s16,
        ConnectiveTheme.s12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Divider(height: 1, color: t.divider),
          const SizedBox(height: ConnectiveTheme.s8),
          for (final row in server.detailRows())
            Padding(
              padding: const EdgeInsets.symmetric(vertical: ConnectiveTheme.s2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 104,
                    child: Text(
                      row.key,
                      style: t.caption.copyWith(color: t.textTertiary),
                    ),
                  ),
                  Expanded(
                    child: SelectableText(
                      row.value,
                      style: t.caption.copyWith(color: t.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: ConnectiveTheme.s8),
          Wrap(
            spacing: ConnectiveTheme.s8,
            runSpacing: ConnectiveTheme.s8,
            children: [
              CButton(
                label: isActive
                    ? 'Reconnect'
                    : ConnectionStates.isConnected(store.connectionState)
                        ? 'Switch'
                        : 'Connect',
                icon: Icons.bolt_rounded,
                variant: CButtonVariant.primary,
                onPressed: () => store.connectToServer(server.id),
              ),
              CButton(
                label: isSelected ? 'Selected' : 'Select',
                icon: Icons.check_rounded,
                variant: isSelected ? CButtonVariant.secondary : CButtonVariant.secondary,
                onPressed:
                    isSelected ? null : () => store.selectServer(server.id),
              ),
              CButton(
                label: 'Test',
                icon: Icons.speed_rounded,
                onPressed: () => store.testServers([server.id]),
              ),
              CButton(
                label: 'Edit',
                icon: Icons.edit_outlined,
                onPressed: () => showServerEditor(context, store, server),
              ),
              CFocusRingScope(
                radius: ConnectiveTheme.rSm,
                child: PopupMenuButton<String>(
                  tooltip: 'More actions',
                  onSelected: (v) => _action(context, v),
                  color: t.surface,
                  elevation: 0,
                  shadowColor: ConnectiveTheme.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(ConnectiveTheme.rMd),
                    side: BorderSide(color: t.border),
                  ),
                  icon: Icon(Icons.more_horiz_rounded,
                      size: 18, color: t.textSecondary),
                  itemBuilder: (context) => [
                    _menuItem(t, 'duplicate', 'Duplicate'),
                    _menuItem(t, 'export', 'Copy share link'),
                    _menuItem(t, 'delete', 'Delete'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _menuItem(
      ConnectiveTheme t, String value, String label) {
    return PopupMenuItem<String>(
      value: value,
      height: 36,
      child: Text(label, style: t.body),
    );
  }

  Future<void> _action(BuildContext context, String v) async {
    final t = ConnectiveTheme.of(context);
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
        final ok = await showConnectiveDialog<bool>(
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
                        backgroundColor: t.danger,
                        foregroundColor: t.onAccent,
                      ),
                      child: const Text('Delete')),
                ],
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('"',
                        style: t.body.copyWith(color: t.textSecondary)),
                    Flexible(
                      child: ServerNameText(
                        server.rawName,
                        style: t.body.copyWith(color: t.textSecondary),
                      ),
                    ),
                    Text('" will be removed.',
                        style: t.body.copyWith(color: t.textSecondary)),
                  ],
                ),
              ),
            ) ??
            false;
        if (ok) await store.removeServer(server.id);
        break;
    }
  }
}

class _SelectionRadio extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;

  const _SelectionRadio({required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return Tooltip(
      message: selected ? 'Selected for connection' : 'Select for connection',
      child: CFocusRing(
        radius: ConnectiveTheme.rPill,
        onActivate: onTap,
        child: Semantics(
          button: true,
          selected: selected,
          label: selected ? 'Selected for connection' : 'Select for connection',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: SizedBox(
              width: _ServerRowState._radioSize,
              height: _ServerRowState._radioSize,
              child: AnimatedContainer(
                duration:
                    ConnectiveMotion.dur(context, ConnectiveMotion.selection),
                curve: ConnectiveMotion.standard,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? t.accent : t.switchOff,
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: AnimatedScale(
                  scale: selected ? 1 : 0,
                  duration: ConnectiveMotion.dur(context, ConnectiveMotion.radio),
                  curve: ConnectiveMotion.enter,
                  child: Container(
                    width: _ServerRowState._radioDot,
                    height: _ServerRowState._radioDot,
                    decoration: BoxDecoration(
                      color: t.accent,
                      shape: BoxShape.circle,
                    ),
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

class _ConnectedChip extends StatelessWidget {
  const _ConnectedChip();

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration:
          ConnectiveMotion.dur(context, ConnectiveMotion.connectedChip),
      curve: ConnectiveMotion.enter,
      builder: (context, v, child) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.scale(
          scale: ConnectiveMotion.connectedChipScale +
              (1 - ConnectiveMotion.connectedChipScale) * v,
          child: child,
        ),
      ),
      child: Container(
        height: 22,
        padding: const EdgeInsets.symmetric(
          horizontal: ConnectiveTheme.s8,
        ),
        decoration: BoxDecoration(
          color: t.successTint,
          borderRadius: BorderRadius.circular(ConnectiveTheme.rPill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check, size: 12, color: t.success),
            const SizedBox(width: ConnectiveTheme.s4),
            Text(
              'Connected',
              style: t.chipText.copyWith(color: t.success),
            ),
          ],
        ),
      ),
    );
  }
}

class _Latency extends StatelessWidget {
  final Server server;
  final bool testing;

  const _Latency({required this.server, required this.testing});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    if (testing) {
      return SizedBox(
        width: 64,
        child: Align(
          alignment: Alignment.centerRight,
          child: SizedBox(
            width: ConnectiveTheme.s12,
            height: ConnectiveTheme.s12,
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: t.textTertiary,
            ),
          ),
        ),
      );
    }
    final unhealthy = server.health == 'unhealthy';
    final untested = server.latencyMs < 0;
    final text = unhealthy || untested ? '—' : server.latencyLabel;
    final color = unhealthy
        ? t.danger
        : untested
            ? t.textTertiary
            : _latencyColor(t, server.latencyMs);
    return Tooltip(
      message: untested ? 'Not tested yet' : 'Latency: ${server.latencyMs} ms',
      child: SizedBox(
        width: 64,
        child: Text(
          text,
          textAlign: TextAlign.right,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: t.caption.copyWith(
            fontSize: ConnectiveTheme.fs12,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: color,
          ),
        ),
      ),
    );
  }

  static Color _latencyColor(ConnectiveTheme t, int ms) {
    if (ms < 150) return t.success;
    if (ms <= 400) return t.warning;
    return t.danger;
  }
}

class _HealthTag extends StatelessWidget {
  final String health;

  const _HealthTag({required this.health});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final Color tone;
    final String label;
    switch (health) {
      case 'healthy':
        tone = t.success;
        label = 'Healthy';
        break;
      case 'degraded':
        tone = t.warning;
        label = 'Degraded';
        break;
      case 'unhealthy':
        tone = t.danger;
        label = 'Offline';
        break;
      default:
        tone = t.textTertiary;
        label = 'Unknown';
        break;
    }
    return Container(
      height: 18,
      padding: const EdgeInsets.symmetric(horizontal: ConnectiveTheme.s6),
      decoration: BoxDecoration(
        color: t.neutralChip,
        borderRadius: BorderRadius.circular(ConnectiveTheme.rPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(color: tone, shape: BoxShape.circle),
          ),
          const SizedBox(width: ConnectiveTheme.s4),
          Text(
            label,
            style: t.caption.copyWith(
              fontSize: ConnectiveTheme.fs10_5,
              color: t.textSecondary,
            ),
          ),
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
    return Text(label,
        style: TextStyle(
            color: color, fontSize: ConnectiveTheme.fs11, fontWeight: FontWeight.w500));
  }
}
