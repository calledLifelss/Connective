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

  /// Desktop pages carry their own title via [CPageScaffold]; the
  /// Android embedding passes false because its app bar shows "Logs".
  final bool showTitle;

  const LogsPage({super.key, required this.store, this.showTitle = true});

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  // Rebuild only when log data actually changes. Listening to the whole
  // store rebuilt (and re-created) every row on every stats tick (~1/s
  // while connected) even though stats can't affect this page — a
  // measurable share of the UI's idle CPU while the tunnel is up.
  List<LogEntry>? _seenLogs;
  int _seenLevel = -1;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStoreChanged);
    // Refresh on open: the store's boot-time snapshot goes stale the
    // moment the daemon logs anything new (live event.log appends cover
    // the desktop socket transport; this pull covers every transport
    // and every revisit path that remounts the page).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.store.refreshLogs();
    });
  }

  void _onStoreChanged() {
    final logs = widget.store.logs;
    final level = widget.store.logMinLevel;
    if (identical(logs, _seenLogs) && level == _seenLevel) return;
    _seenLogs = logs;
    _seenLevel = level;
    if (mounted) setState(() {});
  }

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
    widget.store.removeListener(_onStoreChanged);
    _filterController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    {
      final store = widget.store;
      final entries = store.visibleLogs
          .where((e) =>
              _filter.isEmpty ||
              e.message.toLowerCase().contains(_filter.toLowerCase()))
          .toList()
          .reversed
          .toList();

      // Display-only collapse: identical consecutive lines (same
      // level + message, newest first) render as one row with an
      // "xN" badge. The underlying buffer is untouched and Copy
      // still copies every raw line via [entries].
      final collapsed = _collapse(entries);

      return CPageScaffold(
        title: 'Logs',
        showTitle: widget.showTitle,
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
                    onChanged: (v) => setState(() => _filter = v),
                  ),
                ),
                const SizedBox(width: ConnectiveTheme.s8),
                _LevelDropdown(store: store, labels: _levelLabels),
                const SizedBox(width: ConnectiveTheme.s8),
                CIconButton(
                  ghost: true,
                  icon: Icons.refresh_rounded,
                  tooltip: 'Refresh logs',
                  onPressed: store.refreshLogs,
                ),
                const SizedBox(width: ConnectiveTheme.s4),
                CIconButton(
                  ghost: true,
                  icon: Icons.copy_rounded,
                  tooltip: 'Copy visible',
                  onPressed: () => _copy(entries),
                ),
                const SizedBox(width: ConnectiveTheme.s4),
                CIconButton(
                  ghost: true,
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
                CStatusDot(
                  color: t.success,
                  size: ConnectiveTheme.dotSize,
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
            Expanded(
              child: ListView(
                key: const Key('logs-list'),
                padding: const EdgeInsets.only(bottom: ConnectiveTheme.s24),
                children: [
                  CGroup(
                    children: collapsed.isEmpty
                        ? const [_EmptyLogs()]
                        : [
                            for (final c in collapsed)
                              _LogRow(
                                key: ValueKey(
                                    '${c.entry.at.microsecondsSinceEpoch}-'
                                    '${c.entry.message}'),
                                entry: c.entry,
                                count: c.count,
                              ),
                          ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
  }

  static List<_CollapsedLog> _collapse(List<LogEntry> entries) {
    final out = <_CollapsedLog>[];
    for (final e in entries) {
      if (out.isNotEmpty &&
          out.last.entry.message == e.message &&
          out.last.entry.level == e.level) {
        out.last.count++;
      } else {
        out.add(_CollapsedLog(e));
      }
    }
    return out;
  }

  Future<void> _copy(List<LogEntry> entries) async {
    final text = entries
        .map((e) => '${e.at.toIso8601String()} [${e.levelName}] ${e.message}')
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
        height: ConnectiveTheme.s36,
        padding: const EdgeInsets.symmetric(horizontal: ConnectiveTheme.s12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(ConnectiveTheme.radiusButton),
          border: Border.all(
            color: t.border,
            width: ConnectiveTheme.borderWidth,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(labels[level], style: t.tagText),
            const SizedBox(width: ConnectiveTheme.s4),
            Icon(
              Icons.expand_more_rounded,
              size: ConnectiveTheme.s18,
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

/// One collapsed display row: [entry] rendered [count] times in the
/// underlying buffer (count > 1 only for identical consecutive lines).
class _CollapsedLog {
  final LogEntry entry;
  int count = 1;
  _CollapsedLog(this.entry);
}

class _LogRow extends StatelessWidget {
  final LogEntry entry;
  final int count;

  const _LogRow({super.key, required this.entry, this.count = 1});

  static final RegExp _ansiPattern = RegExp(
    r'(?:\x1B\[[0-9;?]*[ -/]*[@-~])|(?:\[[0-9;]*m)',
  );

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final message = entry.message.replaceAll(_ansiPattern, '');
    final (levelColor, levelTint) = switch (entry.level) {
      2 => (t.warning, t.warningTint),
      3 => (t.danger, t.dangerTint),
      _ => (t.textSecondary, t.neutralChip),
    };
    final emphasized = entry.level == 2 || entry.level == 3;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: ConnectiveTheme.s16,
        vertical: ConnectiveTheme.logRowPadV,
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 2px left rule, warn/error only; the row itself is never
            // tinted (only the pill + rule carry the colour).
            Container(
              width: ConnectiveTheme.s2,
              color: emphasized ? levelColor : ConnectiveTheme.transparent,
            ),
            const SizedBox(width: ConnectiveTheme.s8),
            SizedBox(
              width: ConnectiveTheme.logTimeWidth,
              child: Text(
                _clock(entry.at),
                style: t.monoCaption.copyWith(color: t.textTertiary),
              ),
            ),
            const SizedBox(width: ConnectiveTheme.s8),
            // Fixed-width pill: message text always starts at the
            // same x regardless of level word length.
            SizedBox(
              width: ConnectiveTheme.logLevelWidth,
              child: Container(
                height: ConnectiveTheme.s24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: levelTint,
                  borderRadius: BorderRadius.circular(ConnectiveTheme.rPill),
                ),
                child: Text(
                  entry.levelName,
                  style: t.caption.copyWith(
                    color: levelColor,
                    fontSize: ConnectiveTheme.fs11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(width: ConnectiveTheme.s8),
            Expanded(
              child: SelectableText(
                message,
                style: t.logText,
              ),
            ),
            if (count > 1) ...[
              const SizedBox(width: ConnectiveTheme.s8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: ConnectiveTheme.s6,
                  vertical: ConnectiveTheme.s2,
                ),
                decoration: BoxDecoration(
                  color: t.neutralChip,
                  borderRadius: BorderRadius.circular(ConnectiveTheme.rPill),
                ),
                child: Text(
                  'x$count',
                  style: t.caption.copyWith(color: t.textSecondary),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _clock(DateTime at) {
    final h = at.hour.toString().padLeft(2, '0');
    final m = at.minute.toString().padLeft(2, '0');
    final s = at.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}
