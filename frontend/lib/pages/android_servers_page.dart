import 'package:flutter/material.dart';

import '../components/server_dialogs.dart';
import '../components/subscription_card.dart';
import '../models/connection_state.dart';
import '../models/server.dart';
import '../models/subscription.dart';
import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../widgets/common.dart';

/// Android servers tab: AUTO card, search, two outlined actions and one
/// grouped server list. Rows follow the Direction-B spec (radio, remark,
/// mono host, latency, status tag, favorite, expand chevron).
class AndroidServersPage extends StatefulWidget {
  final AppStore store;

  const AndroidServersPage({super.key, required this.store});

  @override
  State<AndroidServersPage> createState() => _AndroidServersPageState();
}

class _AndroidServersPageState extends State<AndroidServersPage> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final servers =
            store.applyServerView(store.servers, query: _query);
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                ConnectiveTheme.pagePadding,
                ConnectiveTheme.s12,
                ConnectiveTheme.pagePadding,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (store.lastError != null) ...[
                    ErrorBanner(
                      message: store.lastError!,
                      onDismiss: store.dismissError,
                    ),
                    const SizedBox(height: ConnectiveTheme.cardGap),
                  ],
                  _AutoCard(store: store),
                  const SizedBox(height: ConnectiveTheme.cardGap),
                  CSearchField(
                    key: const Key('android-server-search'),
                    controller: _search,
                    hint: 'Search servers',
                    prefixIcon: Icons.search_rounded,
                    onChanged: (v) => setState(() => _query = v),
                  ),
                  const SizedBox(height: ConnectiveTheme.cardGap),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: ConnectiveTheme.controlHeight,
                          child: OutlinedButton.icon(
                            key: const Key('android-test-servers'),
                            onPressed: store.testingServers.isNotEmpty
                                ? null
                                : () => store.testServers(),
                            icon: const Icon(Icons.speed_rounded),
                            label: Text(store.testingServers.isNotEmpty
                                ? 'Testing…'
                                : 'Test all'),
                          ),
                        ),
                      ),
                      const SizedBox(width: ConnectiveTheme.s12),
                      Expanded(
                        child: SizedBox(
                          height: ConnectiveTheme.controlHeight,
                          child: OutlinedButton.icon(
                            key: const Key('android-import-server'),
                            onPressed: () =>
                                showImportDialog(context, store),
                            icon: const Icon(Icons.add),
                            label: const Text('Import'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: ConnectiveTheme.s12),
                ],
              ),
            ),
            Expanded(
              child: servers.isEmpty
                  ? Center(
                      child: Text(
                        store.servers.isEmpty
                            ? 'No servers yet.'
                            : 'No servers match your search.',
                        textAlign: TextAlign.center,
                        style: t.caption,
                      ),
                    )
                  : ListView(
                      key: const Key('android-server-list'),
                      padding: const EdgeInsets.fromLTRB(
                        ConnectiveTheme.pagePadding,
                        0,
                        ConnectiveTheme.pagePadding,
                        ConnectiveTheme.pagePadding,
                      ),
                      children: [
                        CGroup(
                          children: [
                            for (final server in servers)
                              _AndroidServerRow(
                                key: ValueKey('android-${server.id}'),
                                store: store,
                                server: server,
                              ),
                          ],
                        ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// AUTO switch card: accent switch, title body w600, caption underneath.
class _AutoCard extends StatelessWidget {
  final AppStore store;

  const _AutoCard({required this.store});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final canToggle = store.servers.isNotEmpty;
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(ConnectiveTheme.radiusCard),
        border: Border.all(
          color: t.hairline,
          width: ConnectiveTheme.borderWidth,
        ),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: ConnectiveTheme.rowPadH,
        vertical: ConnectiveTheme.rowPadV,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('AUTO — best server', style: t.bodyStrong),
                const SizedBox(height: ConnectiveTheme.s4),
                Text(
                  'Measured selection with hysteresis',
                  style: t.caption,
                ),
              ],
            ),
          ),
          const SizedBox(width: ConnectiveTheme.s12),
          Switch(
            key: const Key('android-auto-switch'),
            value: store.autoMode,
            onChanged: canToggle
                ? (on) {
                    if (on) {
                      store.selectServer('auto');
                      return;
                    }
                    final target = store.activeServer ??
                        (store.servers.isNotEmpty
                            ? store.servers.first
                            : null);
                    if (target != null) store.selectServer(target.id);
                  }
                : null,
          ),
        ],
      ),
    );
  }
}

/// One server row in the grouped list.
class _AndroidServerRow extends StatelessWidget {
  final AppStore store;
  final Server server;

  const _AndroidServerRow({
    super.key,
    required this.store,
    required this.server,
  });

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final auto = store.autoMode;
    final selected = auto
        ? store.activeServerId == server.id
        : store.selectedServerId == server.id;
    final expanded = store.isExpandedServer(server.id);
    final testing = store.testingServers.contains(server.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => store.toggleServer(server.id),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: ConnectiveTheme.listRowHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: ConnectiveTheme.rowPadH,
                vertical: ConnectiveTheme.rowPadV,
              ),
              child: Row(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: auto
                        ? null
                        : () => selected
                            ? store.selectServer('auto')
                            : store.selectServer(server.id),
                    child: _RadioDot(
                      selected: selected,
                      interactive: !auto,
                    ),
                  ),
                  const SizedBox(width: ConnectiveTheme.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          ServerNameText.renderString(server.displayName),
                          maxLines: ConnectiveTheme.maxServerNameLines,
                          overflow: TextOverflow.ellipsis,
                          softWrap: true,
                          textDirection: TextDirection.ltr,
                          style: t.bodyStrong,
                        ),
                        const SizedBox(height: ConnectiveTheme.s4),
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text:
                                    '${server.protocol.toUpperCase()} · ',
                                style: t.caption,
                              ),
                              TextSpan(
                                text: server.address,
                                style: t.monoCaption,
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: ConnectiveTheme.s8),
                  _Latency(server: server, testing: testing),
                  const SizedBox(width: ConnectiveTheme.s8),
                  CTag(
                    label: _healthLabel(server.health),
                    dotColor: _healthTone(t, server.health),
                  ),
                  const SizedBox(width: ConnectiveTheme.s4),
                  IconButton(
                    tooltip: server.favorite
                        ? 'Remove from favorites'
                        : 'Mark as favorite',
                    onPressed: () => store.toggleFavorite(server.id),
                    icon: Icon(
                      server.favorite
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      color: server.favorite
                          ? t.favorite
                          : t.textSecondary,
                    ),
                  ),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0,
                    duration: ConnectiveMotion.dur(
                        context, ConnectiveMotion.chevron),
                    curve: ConnectiveMotion.standard,
                    child: Icon(
                      Icons.expand_more_rounded,
                      color: t.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (expanded) _Detail(store: store, server: server),
      ],
    );
  }

  static String _healthLabel(String health) {
    switch (health) {
      case 'healthy':
        return 'Healthy';
      case 'degraded':
        return 'Degraded';
      case 'unhealthy':
        return 'Offline';
      default:
        return 'Unknown';
    }
  }

  static Color _healthTone(ConnectiveTheme t, String health) {
    switch (health) {
      case 'healthy':
        return t.success;
      case 'degraded':
        return t.warning;
      case 'unhealthy':
        return t.danger;
      default:
        return t.textSecondary;
    }
  }
}

/// Custom radio circle so AUTO-on rows can be shown selected while the
/// control stays non-interactive (Flutter's disabled radio greys out).
class _RadioDot extends StatelessWidget {
  final bool selected;
  final bool interactive;

  const _RadioDot({required this.selected, required this.interactive});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: selected,
      enabled: interactive,
      child: SizedBox(
        width: ConnectiveTheme.iconSize,
        height: ConnectiveTheme.iconSize,
        child: Center(
          child: AnimatedContainer(
            duration: ConnectiveMotion.dur(
                context, ConnectiveMotion.selection),
            curve: ConnectiveMotion.standard,
            width: ConnectiveTheme.s16,
            height: ConnectiveTheme.s16,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? t.accent : t.textSecondary,
                width: ConnectiveTheme.borderWidth,
              ),
            ),
            alignment: Alignment.center,
            child: AnimatedScale(
              scale: selected ? 1 : 0,
              duration: ConnectiveMotion.dur(
                  context, ConnectiveMotion.radio),
              curve: ConnectiveMotion.enter,
              child: Container(
                width: ConnectiveTheme.s8,
                height: ConnectiveTheme.s8,
                decoration: BoxDecoration(
                  color: t.accent,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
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
        width: ConnectiveTheme.latencyWidth,
        child: Text(
          '…',
          textAlign: TextAlign.right,
          style: t.monoCaption,
        ),
      );
    }
    final untested = server.latencyMs < 0;
    final text = untested ? '—' : server.latencyLabel;
    final color = untested
        ? t.textSecondary
        : _latencyColor(t, server.latencyMs);
    return SizedBox(
      width: ConnectiveTheme.latencyWidth,
      child: Text(
        text,
        textAlign: TextAlign.right,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: t.monoCaption.copyWith(color: color),
      ),
    );
  }

  static Color _latencyColor(ConnectiveTheme t, int ms) {
    if (ms < 150) return t.success;
    if (ms < 400) return t.warning;
    return t.danger;
  }
}

/// Expanded technical details and actions. The chevron controls this.
class _Detail extends StatelessWidget {
  final AppStore store;
  final Server server;

  const _Detail({required this.store, required this.server});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final isActive = store.activeServerId == server.id &&
        ConnectionStates.isConnected(store.connectionState);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ConnectiveTheme.rowPadH,
        0,
        ConnectiveTheme.rowPadH,
        ConnectiveTheme.rowPadV,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: ConnectiveTheme.borderWidth, color: t.hairline),
          const SizedBox(height: ConnectiveTheme.s8),
          for (final row in server.detailRows())
            Padding(
              padding:
                  const EdgeInsets.symmetric(vertical: ConnectiveTheme.s4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: ConnectiveTheme.detailLabelWidth,
                    child: Text(row.key, style: t.caption),
                  ),
                  Expanded(
                    child: SelectableText(
                      row.value,
                      style: t.monoCaption.copyWith(color: t.textSecondary),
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
                label: isActive ? 'Reconnect' : 'Connect',
                icon: Icons.bolt_rounded,
                variant: CButtonVariant.primary,
                onPressed: () => store.connectToServer(server.id),
              ),
              CButton(
                label: 'Select',
                icon: Icons.check_rounded,
                onPressed: store.autoMode ||
                        store.selectedServerId == server.id
                    ? null
                    : () => store.selectServer(server.id),
              ),
              CButton(
                label: 'Test',
                icon: Icons.speed_rounded,
                onPressed: () => store.testServers([server.id]),
              ),
              CButton(
                label: 'Edit',
                icon: Icons.edit_outlined,
                onPressed: () =>
                    showServerEditor(context, store, server),
              ),
              CButton(
                label: 'Delete',
                icon: Icons.delete_outline_rounded,
                onPressed: () => _confirmDelete(context),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Delete server?'),
            content: Text(
              'Remove "${server.displayName}" from your saved servers?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        ) ??
        false;
    if (ok) await store.removeServer(server.id);
  }
}

/// Android subscriptions tab: a bare empty state in the upper third, or a
/// toolbar plus one grouped list of subscription rows.
class AndroidSubscriptionsPage extends StatelessWidget {
  final AppStore store;

  const AndroidSubscriptionsPage({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final subs = store.subscriptions;
        if (subs.isEmpty) {
          return _EmptySubscriptions(store: store);
        }
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                ConnectiveTheme.pagePadding,
                ConnectiveTheme.s12,
                ConnectiveTheme.pagePadding,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (store.lastError != null) ...[
                    ErrorBanner(
                      message: store.lastError!,
                      onDismiss: store.dismissError,
                    ),
                    const SizedBox(height: ConnectiveTheme.cardGap),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: ConnectiveTheme.controlHeight,
                          child: OutlinedButton.icon(
                            key: const Key('android-update-subs'),
                            onPressed:
                                store.updatingSubs.isNotEmpty
                                    ? null
                                    : () =>
                                        store.updateSubscriptions(),
                            icon: const Icon(Icons.sync),
                            label: const Text('Update all'),
                          ),
                        ),
                      ),
                      const SizedBox(width: ConnectiveTheme.s12),
                      Expanded(
                        child: SizedBox(
                          height: ConnectiveTheme.controlHeight,
                          child: OutlinedButton.icon(
                            key: const Key('android-add-sub'),
                            onPressed: () => showSubscriptionDialog(
                                context, store, null),
                            icon: const Icon(Icons.add),
                            label: const Text('Add'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: ConnectiveTheme.s12),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  ConnectiveTheme.pagePadding,
                  0,
                  ConnectiveTheme.pagePadding,
                  ConnectiveTheme.pagePadding,
                ),
                children: [
                  CGroup(
                    children: [
                      for (final sub in subs)
                        _SubscriptionRow(store: store, sub: sub),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _EmptySubscriptions extends StatelessWidget {
  final AppStore store;

  const _EmptySubscriptions({required this.store});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(
        top: ConnectiveTheme.subsEmptyTop,
        left: ConnectiveTheme.pagePadding,
        right: ConnectiveTheme.pagePadding,
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: ConnectiveTheme.subsEmptyWell,
              height: ConnectiveTheme.subsEmptyWell,
              decoration: BoxDecoration(
                color: t.surfaceMuted,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.rss_feed_rounded,
                size: ConnectiveTheme.iconSize,
                color: t.textSecondary,
              ),
            ),
            const SizedBox(height: ConnectiveTheme.s16),
            Text('No subscriptions yet', style: t.bodyStrong),
            const SizedBox(height: ConnectiveTheme.s4),
            Text(
              'Paste a subscription link to import its servers.',
              style: t.caption,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: ConnectiveTheme.s8),
            SizedBox(
              height: ConnectiveTheme.controlHeight,
              child: FilledButton(
                key: const Key('android-empty-add-sub'),
                onPressed: () =>
                    showSubscriptionDialog(context, store, null),
                child: const Text('Add subscription'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubscriptionRow extends StatelessWidget {
  final AppStore store;
  final Subscription sub;

  const _SubscriptionRow({required this.store, required this.sub});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final updating = store.updatingSubs[sub.id] == true;
    final caption = updating
        ? 'Updating…'
        : '${sub.serverCount} '
            '${sub.serverCount == 1 ? 'server' : 'servers'} · '
            'updated ${_relativeTime(sub.lastUpdate)}';
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: ConnectiveTheme.rowPadH,
        vertical: ConnectiveTheme.rowPadV,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(sub.name, style: t.bodyStrong),
                const SizedBox(height: ConnectiveTheme.s4),
                Text(caption, style: t.caption),
                if (!updating && sub.lastError.isNotEmpty) ...[
                  const SizedBox(height: ConnectiveTheme.s4),
                  Text(
                    sub.lastError,
                    style: t.caption.copyWith(color: t.danger),
                  ),
                ],
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Subscription actions',
            icon: Icon(Icons.more_horiz_rounded, color: t.textSecondary),
            onSelected: (v) {
              if (v == 'update') {
                store.updateSubscriptions(sub.id);
              } else if (v == 'edit') {
                showSubscriptionDialog(context, store, sub);
              } else if (v == 'remove') {
                store.removeSubscription(sub.id);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem<String>(
                value: 'update',
                child: Text('Update'),
              ),
              PopupMenuItem<String>(
                value: 'edit',
                child: Text('Edit'),
              ),
              PopupMenuItem<String>(
                value: 'remove',
                child: Text('Remove'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _relativeTime(DateTime? at) {
    if (at == null) return 'never';
    final diff = DateTime.now().difference(at);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}
