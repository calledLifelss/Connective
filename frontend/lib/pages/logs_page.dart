import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/stats.dart';
import '../state/app_store.dart';
import '../theme/connective_theme.dart';
import '../widgets/honey.dart';

/// In-app log viewer (§12): timestamp, level, message, filtering,
/// copy, clear, export. Secrets stay redacted by the backend.
class LogsPage extends StatefulWidget {
  final AppStore store;

  const LogsPage({super.key, required this.store});

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final entries = store.visibleLogs
            .where((e) => _filter.isEmpty ||
                e.message.toLowerCase().contains(_filter.toLowerCase()))
            .toList()
            .reversed
            .toList();
        return Padding(
          padding: const EdgeInsets.fromLTRB(
              ConnectiveTheme.pad, 24, ConnectiveTheme.pad, 22),
          child: Column(
            children: [
              const PageHeader(
                eyebrow: 'Diagnostics',
                title: 'Logs',
                subtitle:
                    'A live, searchable paper trail. Secrets are redacted before they reach this view.',
              ),
              SurfaceCard(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    Expanded(
                      child: SearchBar(
                        hintText: 'Filter logs…',
                        leading: const Icon(Icons.search_rounded, size: 18),
                        onChanged: (q) => setState(() => _filter = q),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      height: 44,
                      padding: const EdgeInsets.only(left: 12, right: 6),
                      decoration: BoxDecoration(
                        color: ConnectiveTheme.surfaceElevated,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: ConnectiveTheme.border),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          value: store.logMinLevel,
                          borderRadius: BorderRadius.circular(12),
                          icon: const Icon(Icons.expand_more_rounded, size: 18),
                          items: const [
                            DropdownMenuItem(value: 0, child: Text('All')),
                            DropdownMenuItem(value: 1, child: Text('Info+')),
                            DropdownMenuItem(value: 2, child: Text('Warn+')),
                            DropdownMenuItem(
                                value: 3, child: Text('Errors')),
                          ],
                          onChanged: (v) => store.setLogLevel(v ?? 0),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      tooltip: 'Copy visible',
                      onPressed: () => _copy(entries),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, size: 19),
                      tooltip: 'Clear',
                      onPressed: () => store.clearLogs(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: SurfaceCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 10, 14, 9),
                        decoration: const BoxDecoration(
                          border: Border(
                              bottom:
                                  BorderSide(color: ConnectiveTheme.borderSubtle)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 5,
                              height: 5,
                              decoration: const BoxDecoration(
                                  color: ConnectiveTheme.success,
                                  shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 7),
                            const Text('LIVE',
                                style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.3,
                                    color: ConnectiveTheme.textMuted)),
                            const Spacer(),
                            Text('${entries.length} entries',
                                style: const TextStyle(
                                    fontSize: 11,
                                    color: ConnectiveTheme.textMuted,
                                    fontFeatures: [
                                      FontFeature.tabularFigures()
                                    ])),
                          ],
                        ),
                      ),
                      Expanded(
                        child: entries.isEmpty
                            ? const EmptyState(
                                icon: Icons.receipt_long_outlined,
                                title: 'No log entries.',
                                body:
                                    'Connect or update a subscription to see daemon activity here.',
                              )
                            : ListView.builder(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 5),
                                itemCount: entries.length,
                                itemBuilder: (c, i) => _row(entries[i], i),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _row(LogEntry e, int index) {
    final color = switch (e.level) {
      3 => ConnectiveTheme.danger,
      2 => ConnectiveTheme.warning,
      0 => ConnectiveTheme.textMuted,
      _ => ConnectiveTheme.textSecondary,
    };
    return _LogRow(entry: e, color: color, index: index);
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

class _LogRow extends StatefulWidget {
  final LogEntry entry;
  final Color color;
  final int index;

  const _LogRow(
      {required this.entry, required this.color, required this.index});

  @override
  State<_LogRow> createState() => _LogRowState();
}

class _LogRowState extends State<_LogRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        color: _hover
            ? ConnectiveTheme.surfaceElevated.withValues(alpha: 0.55)
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 66,
              child: Text(
                  '${e.at.hour.toString().padLeft(2, '0')}:${e.at.minute.toString().padLeft(2, '0')}:${e.at.second.toString().padLeft(2, '0')}',
                  style: const TextStyle(
                      fontSize: 10.5,
                      color: ConnectiveTheme.textMuted,
                      fontFeatures: [FontFeature.tabularFigures()])),
            ),
            Container(
              width: 54,
              margin: const EdgeInsets.only(top: 1),
              padding: const EdgeInsets.symmetric(vertical: 1),
              decoration: BoxDecoration(
                color: widget.color.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(e.levelName,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 8.5,
                      letterSpacing: 0.4,
                      color: widget.color,
                      fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SelectableText(e.message,
                  style: const TextStyle(fontSize: 12, height: 1.45)),
            ),
          ],
        ),
      ),
    );
  }
}
