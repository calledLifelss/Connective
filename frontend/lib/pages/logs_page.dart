import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/stats.dart';
import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../widgets/common.dart';

/// In-app log viewer: timestamp, level, message, filtering, copy and clear.
/// Secrets stay redacted by the backend; this screen only displays the
/// already-derived log stream.
class LogsPage extends StatefulWidget {
  final AppStore store;

  const LogsPage({super.key, required this.store});

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  static const List<String> _levelLabels = <String>[
    'All',
    'Info+',
    'Warn+',
    'Errors',
  ];

  final TextEditingController _filterController = TextEditingController();
  String _filter = '';

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final entries = store.visibleLogs
            .where((e) =>
                _filter.isEmpty ||
                e.message.toLowerCase().contains(_filter.toLowerCase()))
            .toList()
            .reversed
            .toList();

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
                  Row(
                    children: [
                      Expanded(
                        child: CSearchField(
                          key: const Key('android-log-filter'),
                          controller: _filterController,
                          hint: 'Filter logs',
                          prefixIcon: Icons.search_rounded,
                          onChanged: (v) =>
                              setState(() => _filter = v),
                        ),
                      ),
                      const SizedBox(width: ConnectiveTheme.s8),
                      _LevelDropdown(store: store, labels: _levelLabels),
                      const SizedBox(width: ConnectiveTheme.s8),
                      CIconButton(
                        icon: Icons.copy_rounded,
                        tooltip: 'Copy visible',
                        onPressed: () => _copy(entries),
                      ),
                      const SizedBox(width: ConnectiveTheme.s4),
                      CIconButton(
                        icon: Icons.delete_outline_rounded,
                        tooltip: 'Clear',
                        onPressed: store.clearLogs,
                      ),
                    ],
                  ),
                  const SizedBox(height: ConnectiveTheme.s8),
                  Text(
                    'Secrets are redacted before they reach this view.',
                    style: t.caption,
                  ),
                  const SizedBox(height: ConnectiveTheme.s12),
                  Row(
                    children: [
                      Container(
                        width: ConnectiveTheme.dotSize,
                        height: ConnectiveTheme.dotSize,
                        decoration: BoxDecoration(
                          color: t.success,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: ConnectiveTheme.s4),
                      Text(
                        'Live · ${entries.length} '
                        '${entries.length == 1 ? 'entry' : 'entries'}',
                        style: t.caption,
                      ),
                    ],
                  ),
                  const SizedBox(height: ConnectiveTheme.s8),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                key: const Key('logs-list'),
                padding: const EdgeInsets.fromLTRB(
                  ConnectiveTheme.pagePadding,
                  0,
                  ConnectiveTheme.pagePadding,
                  ConnectiveTheme.pagePadding,
                ),
                children: [
                  CGroup(
                    children: entries.isEmpty
                        ? [
                            const _EmptyLogs(),
                          ]
                        : [
                            for (final e in entries)
                              _LogRow(
                                key: ValueKey(
                                    '${e.at.microsecondsSinceEpoch}-'
                                    '${e.message}'),
                                entry: e,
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

  Future<void> _copy(List<LogEntry> entries) async {
    final text = entries
        .map((e) =>
            '${e.at.toIso8601String()} [${e.levelName}] ${e.message}')
        .join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${entries.length} entries copied')),
      );
    }
  }
}

/// Tag-shaped minimum-level dropdown. The tag itself is neutral; the
/// menu uses ordinary primary text (accent stays for actions only).
class _LevelDropdown extends StatelessWidget {
  final AppStore store;
  final List<String> labels;

  const _LevelDropdown({required this.store, required this.labels});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final level = store.logMinLevel.clamp(0, labels.length - 1);
    return PopupMenuButton<int>(
      tooltip: 'Minimum level',
      initialValue: level,
      onSelected: store.setLogLevel,
      itemBuilder: (context) => [
        for (var i = 0; i < labels.length; i++)
          PopupMenuItem<int>(
            value: i,
            child: Text(
              labels[i],
              style: t.body.copyWith(color: t.textPrimary),
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: ConnectiveTheme.tagPadH,
          vertical: ConnectiveTheme.tagPadV,
        ),
        decoration: BoxDecoration(
          color: t.surfaceMuted,
          borderRadius:
              BorderRadius.circular(ConnectiveTheme.radiusButton),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(labels[level], style: t.tagText),
            const SizedBox(width: ConnectiveTheme.s4),
            Icon(
              Icons.expand_more_rounded,
              size: ConnectiveTheme.iconSize,
              color: t.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyLogs extends StatelessWidget {
  const _EmptyLogs();

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: ConnectiveTheme.emptyPanelMinHeight,
      ),
      child: Center(
        child: Text('No log entries', style: t.caption),
      ),
    );
  }
}

class _LogRow extends StatelessWidget {
  final LogEntry entry;

  const _LogRow({super.key, required this.entry});

  static final RegExp _ansiPattern = RegExp(
    r'(?:\x1B\[[0-9;?]*[ -/]*[@-~])|(?:\[[0-9;]*m)',
  );

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final message = entry.message.replaceAll(_ansiPattern, '');
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: ConnectiveTheme.rowPadH,
        vertical: ConnectiveTheme.rowPadV,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: ConnectiveTheme.logTimeWidth,
            child: Text(
              _clock(entry.at),
              style: t.monoCaption.copyWith(color: t.textSecondary),
            ),
          ),
          const SizedBox(width: ConnectiveTheme.s8),
          CTag(
            label: entry.levelName,
            textColor: _levelColor(t, entry.level),
          ),
          const SizedBox(width: ConnectiveTheme.s8),
          Expanded(
            child: SelectableText(
              message,
              style: t.monoCaption.copyWith(color: t.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  static Color _levelColor(ConnectiveTheme t, int level) {
    switch (level) {
      case 2:
        return t.warning;
      case 3:
        return t.danger;
      default:
        return t.textSecondary;
    }
  }

  static String _clock(DateTime at) {
    final h = at.hour.toString().padLeft(2, '0');
    final m = at.minute.toString().padLeft(2, '0');
    final s = at.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}
