import 'package:flutter/material.dart';

import '../models/subscription.dart';
import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../widgets/honey.dart';
import 'server_row.dart';

/// Header row shared by the management cards and the Dashboard sliver
/// sections: name + traffic/expiry always visible, per-subscription
/// update + menu, error indicator, expand chevron.
class SubscriptionHeader extends StatefulWidget {
  final AppStore store;
  final Subscription sub;

  /// When true the parent supplies the card shell (used by
  /// [SubscriptionCard]); otherwise the header paints its own account
  /// card (used directly by the dashboard sliver).
  final bool embedded;

  const SubscriptionHeader(
      {super.key,
      required this.store,
      required this.sub,
      this.embedded = false});

  @override
  State<SubscriptionHeader> createState() => _SubscriptionHeaderState();
}

class _SubscriptionHeaderState extends State<SubscriptionHeader> {
  bool _hover = false;

  AppStore get store => widget.store;
  Subscription get sub => widget.sub;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final expanded = store.isExpandedSub(sub.id);
        final updating = store.updatingSubs[sub.id] ?? false;
        final count = store.serversOf(sub.id).length;
        final initial = sub.name.trim().isEmpty
            ? '?'
            : sub.name.trim().characters.first.toUpperCase();

        final content = Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => store.toggleSubscription(sub.id),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 13, 8, 13),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Account affordance, never another server row.
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          ConnectiveTheme.accent.withValues(alpha: 0.20),
                          ConnectiveTheme.accent.withValues(alpha: 0.045),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(
                          color:
                              ConnectiveTheme.accent.withValues(alpha: 0.26)),
                    ),
                    child: Center(
                      child: Text(
                        initial,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: ConnectiveTheme.accent,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(sub.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                      height: 1.25,
                                      letterSpacing: -0.1,
                                      color: ConnectiveTheme.textPrimary)),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '$count servers',
                              style: const TextStyle(
                                  fontSize: 11,
                                  color: ConnectiveTheme.textMuted),
                            ),
                            if (sub.lastError.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              const Tooltip(
                                message: 'Update error — see Logs',
                                child: Icon(Icons.error_outline_rounded,
                                    color: ConnectiveTheme.warning, size: 14),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        TrafficBar(traffic: sub.traffic),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  if (updating)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  else ...[
                    IconButton(
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      tooltip: 'Refresh subscription',
                      onPressed: () => store.updateSubscriptions(sub.id),
                    ),
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_horiz_rounded, size: 18),
                      tooltip: 'Manage subscription',
                      onSelected: (v) =>
                          subscriptionMenu(context, store, sub, v),
                      itemBuilder: (context) => const [
                        PopupMenuItem(
                            value: 'test', child: Text('Test all servers')),
                        PopupMenuItem(
                            value: 'edit', child: Text('Edit subscription')),
                        PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete subscription')),
                      ],
                    ),
                  ],
                  AnimatedRotation(
                    turns: expanded ? 0.25 : 0,
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    child: const Icon(Icons.chevron_right_rounded,
                        size: 18, color: ConnectiveTheme.textMuted),
                  ),
                ],
              ),
            ),
          ),
        );

        if (widget.embedded) return content;

        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 230),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              gradient: expanded
                  ? LinearGradient(colors: [
                      ConnectiveTheme.accent.withValues(alpha: 0.075),
                      ConnectiveTheme.surface.withValues(alpha: 0.60),
                    ])
                  : ConnectiveTheme.panelGradient,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: expanded
                    ? ConnectiveTheme.accent.withValues(alpha: 0.30)
                    : _hover
                        ? ConnectiveTheme.border
                        : ConnectiveTheme.borderSubtle,
              ),
              boxShadow: expanded
                  ? [
                      BoxShadow(
                        color: ConnectiveTheme.accent.withValues(alpha: 0.05),
                        blurRadius: 28,
                        offset: const Offset(0, 10),
                      ),
                    ]
                  : null,
            ),
            child: content,
          ),
        );
      },
    );
  }
}

/// Traffic quota: plain usage label above a thin animated meter.
/// Fill is honey while healthy, warning past 80%, danger past 95%.
/// Falls back to the plain text summary when the subscription
/// reports no quota, and renders nothing when there is no traffic
/// data at all.
class TrafficBar extends StatelessWidget {
  final TrafficInfo traffic;

  const TrafficBar({super.key, required this.traffic});

  @override
  Widget build(BuildContext context) {
    if (traffic.hasLimit && traffic.total > 0) {
      final fraction = traffic.usedFraction.clamp(0.0, 1.0);
      final fill = fraction >= 0.95
          ? ConnectiveTheme.danger
          : fraction >= 0.8
              ? ConnectiveTheme.warning
              : ConnectiveTheme.accent;
      final expiry = traffic.expiryLong();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  traffic.usageShort(),
                  style: const TextStyle(
                    fontSize: 11,
                    color: ConnectiveTheme.textSecondary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (expiry.isNotEmpty)
                Text(
                  expiry,
                  style: const TextStyle(
                      fontSize: 10.5, color: ConnectiveTheme.textMuted),
                ),
            ],
          ),
          const SizedBox(height: 6),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: fraction),
            duration: const Duration(milliseconds: 560),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) =>
                HoneyMeter(value: value, color: fill, height: 5),
          ),
        ],
      );
    }
    final summary = traffic.summary();
    if (summary.isEmpty) return const SizedBox.shrink();
    return Text(
      summary,
      style:
          const TextStyle(fontSize: 11.5, color: ConnectiveTheme.textSecondary),
    );
  }
}

/// Independently collapsible subscription card: header with
/// name + traffic/expiry always visible; servers hide on collapse;
/// per-subscription update + menu.
class SubscriptionCard extends StatelessWidget {
  final AppStore store;
  final Subscription sub;

  const SubscriptionCard({super.key, required this.store, required this.sub});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final expanded = store.isExpandedSub(sub.id);
        final children = store.serversOf(sub.id);
        return Card(
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              SubscriptionHeader(store: store, sub: sub, embedded: true),
              AnimatedSize(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: expanded
                    ? Column(
                        children: [
                          const Divider(height: 1),
                          const SizedBox(height: 6),
                          for (final s in children)
                            Padding(
                              padding: const EdgeInsets.only(
                                  left: 10, right: 10, bottom: 2),
                              child: ServerRow(
                                  key: ValueKey(s.id), store: store, server: s),
                            ),
                          const SizedBox(height: 6),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        );
      },
    );
  }
}

Future<void> subscriptionMenu(
    BuildContext context, AppStore store, Subscription sub, String v) async {
  switch (v) {
    case 'test':
      await store
          .testServers(store.serversOf(sub.id).map((s) => s.id).toList());
      break;
    case 'edit':
      if (context.mounted) {
        await showSubscriptionDialog(context, store, sub);
      }
      break;
    case 'delete':
      final ok = await showDialog<bool>(
            context: context,
            builder: (c) => HoneyDialog(
              title: 'Delete subscription?',
              subtitle: 'Every server it brought in goes with it',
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
              child: Text('"${sub.name}" and its servers will be removed.',
                  style: const TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: ConnectiveTheme.textSecondary)),
            ),
          ) ??
          false;
      if (ok) await store.removeSubscription(sub.id);
      break;
  }
}

/// Add/edit subscription dialog.
Future<void> showSubscriptionDialog(
    BuildContext context, AppStore store, Subscription? existing) async {
  final isNew = existing == null;
  final name = TextEditingController(text: existing?.name ?? '');
  final url = TextEditingController(text: existing?.url ?? '');
  var enabled = existing?.enabled ?? true;

  await showDialog(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => HoneyDialog(
        title: isNew ? 'Add subscription' : 'Edit subscription',
        subtitle: isNew
            ? 'Bring a whole server list into Connective'
            : 'Update the source or pause refreshing',
        icon: Icons.cloud_download_outlined,
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              Navigator.pop(c);
              if (isNew) {
                store.addSubscription(name.text.trim(), url.text.trim());
              } else {
                store.editSubscription(existing.id,
                    name: name.text.trim(),
                    url: url.text.trim(),
                    enabled: enabled);
              }
            },
            child: const Text('Save'),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
                controller: name,
                autofocus: isNew,
                decoration: const InputDecoration(
                    labelText: 'Name', hintText: 'e.g. Germany Servers')),
            const SizedBox(height: 10),
            TextField(
                controller: url,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                    labelText: 'Subscription URL (https://…)',
                    hintText: 'https://provider.example/sub')),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: ConnectiveTheme.surface.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: ConnectiveTheme.borderSubtle),
              ),
              child: Material(
                color: Colors.transparent,
                child: SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  title: const Text('Enabled', style: TextStyle(fontSize: 13)),
                  subtitle: const Text(
                      'Disabled subscriptions are skipped on update',
                      style: TextStyle(fontSize: 11.5)),
                  value: enabled,
                  onChanged: (v) => setState(() => enabled = v),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
