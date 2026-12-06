import 'package:flutter/material.dart';

import '../components/server_dialogs.dart';
import '../components/server_row.dart';
import '../components/subscription_card.dart';
import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../widgets/common.dart';

/// Android servers tab: AUTO toggle + compact server list with test,
/// select/connect, import, edit, delete. Reuses the shared [ServerRow]
/// component and dialogs; phone layout only.
class AndroidServersPage extends StatefulWidget {
  final AppStore store;

  const AndroidServersPage({super.key, required this.store});

  @override
  State<AndroidServersPage> createState() =>
      _AndroidServersPageState();
}

class _AndroidServersPageState extends State<AndroidServersPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final servers = store.applyServerView(store.servers,
            query: _query.isEmpty ? store.serverSearch : _query);
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(ConnectiveTheme.s16, ConnectiveTheme.s12, ConnectiveTheme.s16, 0),
              child: Column(
                children: [
                  if (store.lastError != null)
                    ErrorBanner(
                      message: store.lastError!,
                      onDismiss: store.dismissError,
                    ),
                  SwitchListTile(
                    title: const Text('AUTO — best server'),
                    subtitle: const Text(
                        'Measured selection with hysteresis'),
                    value: store.autoMode,
                    onChanged: (_) =>
                        store.selectServer('auto'),
                  ),
                  TextField(
                    key: const Key('android-server-search'),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search, size: 20),
                      hintText: 'Search servers',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (v) =>
                        setState(() => _query = v),
                  ),
                  const SizedBox(height: ConnectiveTheme.s8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key(
                              'android-test-servers'),
                          onPressed: store.testingServers
                                  .isNotEmpty
                              ? null
                              : () => store.testServers(),
                          icon: const Icon(Icons.speed,
                              size: 18),
                          label: Text(store.testingServers
                                  .isNotEmpty
                              ? 'Testing…'
                              : 'Test all'),
                        ),
                      ),
                      const SizedBox(width: ConnectiveTheme.s8),
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key(
                              'android-import-server'),
                          onPressed: () =>
                              showImportDialog(
                                  context, store),
                          icon: const Icon(Icons.add,
                              size: 18),
                          label: const Text('Import'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: servers.isEmpty
                  ? const Center(
                      child: Text(
                        'No servers yet.\nAdd a subscription first.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: ConnectiveTheme
                                .textSecondary),
                      ),
                    )
                  : ListView.builder(
                      padding:
                          const EdgeInsets.all(ConnectiveTheme.s16),
                      itemCount: servers.length,
                      itemBuilder: (context, i) {
                        final s = servers[i];
                        return ServerRow(
                          key: ValueKey(
                              'android-${s.id}'),
                          store: store,
                          server: s,
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// Android subscriptions tab: compact cards with update/edit/remove.
class AndroidSubscriptionsPage extends StatelessWidget {
  final AppStore store;

  const AndroidSubscriptionsPage(
      {super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final subs = store.subscriptions;
        return Column(
          children: [
            Padding(
              padding:
                  const EdgeInsets.fromLTRB(ConnectiveTheme.s16, ConnectiveTheme.s12, ConnectiveTheme.s16, 0),
              child: Column(
                children: [
                  if (store.lastError != null)
                    ErrorBanner(
                      message: store.lastError!,
                      onDismiss: store.dismissError,
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key(
                              'android-update-subs'),
                          onPressed:
                              store.updatingSubs.isNotEmpty
                                  ? null
                                  : () => store
                                      .updateSubscriptions(),
                          icon: const Icon(Icons.sync,
                              size: 18),
                          label: const Text(
                              'Update all'),
                        ),
                      ),
                      const SizedBox(width: ConnectiveTheme.s8),
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key(
                              'android-add-sub'),
                          onPressed: () =>
                              showSubscriptionDialog(
                                  context, store, null),
                          icon: const Icon(Icons.add,
                              size: 18),
                          label:
                              const Text('Add'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: subs.isEmpty
                  ? const Center(
                      child: Text(
                        'No subscriptions.\nPaste a subscription URL to begin.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: ConnectiveTheme
                                .textSecondary),
                      ),
                    )
                  : ListView.builder(
                      padding:
                          const EdgeInsets.all(ConnectiveTheme.s16),
                      itemCount: subs.length,
                      itemBuilder: (context, i) {
                        final sub = subs[i];
                        final updating = store
                                .updatingSubs[sub.id] ==
                            true;
                        return Card(
                          child: ListTile(
                            title: Text(sub.name),
                            subtitle: Text(
                              updating
                                  ? 'Updating…'
                                  : '${sub.serverCount} servers'
                                      '${sub.lastError.isNotEmpty ? '\n${sub.lastError}' : ''}',
                            ),
                            isThreeLine: sub.lastError.isNotEmpty,
                            trailing: PopupMenuButton(
                              itemBuilder: (_) => [
                                const PopupMenuItem(
                                    value: 'update',
                                    child:
                                        Text('Update')),
                                const PopupMenuItem(
                                    value: 'edit',
                                    child: Text('Edit')),
                                const PopupMenuItem(
                                    value: 'remove',
                                    child:
                                        Text('Remove')),
                              ],
                              onSelected: (v) {
                                if (v == 'update') {
                                  store.updateSubscriptions(
                                      sub.id);
                                } else if (v ==
                                    'edit') {
                                  showSubscriptionDialog(
                                      context,
                                      store,
                                      sub);
                                } else {
                                  store.removeSubscription(
                                      sub.id);
                                }
                              },
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
