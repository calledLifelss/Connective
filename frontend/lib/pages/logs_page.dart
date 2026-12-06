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
  static const double _pageMaxWidth = ConnectiveTheme.contentMaxWidth;
  static const double _pagePadH = ConnectiveTheme.pagePadH;
  static const double _pagePadTop = ConnectiveTheme.s20;
  static const double _pagePadBottom = ConnectiveTheme.s24;

  static const double _titleCaptionGap = ConnectiveTheme.s4;
  static const double _filterGapTop = ConnectiveTheme.s16;
  static const double _filterGapBottom = ConnectiveTheme.s12;

  static const double _headerHeight = 40;
  static const double _headerPadH = ConnectiveTheme.s16;
  static const double _liveDot = 6;
  static const double _headerGap = ConnectiveTheme.s8;

  final TextEditingController _filterController = TextEditingController();
  final ScrollController _scroll = ScrollController();
  String _filter = '';

  /// Row count + filter from the previous build, used to decide whether a
  /// new row may fade in (pinned to the top, fewer than five at once).
  int _lastCount = 0;
  String _lastFilter = '';

  @override
  void dispose() {
    _filterController.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final base = store.visibleLogs;
        final entries = base
            .where((e) =>
                _filter.isEmpty ||
                e.message.toLowerCase().contains(_filter.toLowerCase()))
            .toList()
            .reversed
            .toList();
        final noMatches =
            base.isNotEmpty && _filter.isNotEmpty && entries.isEmpty;

        // New rows fade only when the list is pinned to the top and a small
        // batch arrived; anything else appears instantly (no motion on live
        // updates or scrolling).
        final atTop = !_scroll.hasClients || _scroll.offset <= 0;
        final sameFilter = _filter == _lastFilter;
        final added = entries.length - _lastCount;
        final animateNew = sameFilter && atTop && added > 0 && added < 5;
        _lastCount = entries.length;
        _lastFilter = _filter;

        return Padding(
          padding: const EdgeInsets.fromLTRB(
            _pagePadH,
            _pagePadTop,
            _pagePadH,
            _pagePadBottom,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _pageMaxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Logs', style: t.pageTitle),
                  const SizedBox(height: _titleCaptionGap),
                  Text(
                    'Secrets are redacted before they reach this view.',
                    style: t.caption.copyWith(color: t.textSecondary),
                  ),
                  const SizedBox(height: _filterGapTop),
                  CField(
                    controller: _filterController,
                    hint: 'Filter logs…',
                    leadingIcon: Icons.search_rounded,
                    onChanged: (q) => setState(() => _filter = q),
                  ),
                  const SizedBox(height: _filterGapBottom),
                  Expanded(
                    child: CGroup(
                      children: [
                        _header(t, store, entries),
                        Expanded(
                          child: entries.isEmpty
                              ? Center(
                                  child: Text(
                                    noMatches
                                        ? 'No entries match "$_filter"'
                                        : 'No log entries yet',
                                    textAlign: TextAlign.center,
                                    style: t.body.copyWith(
                                      color: t.textTertiary,
                                    ),
                                  ),
                                )
                              : ListView.builder(
                                  key: const Key('logs-list'),
                                  controller: _scroll,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: ConnectiveTheme.s4,
                                  ),
                                  itemCount: entries.length,
                                  itemBuilder: (context, index) {
                                    final e = entries[index];
                                    return _LogRow(
                                      key: ValueKey(
                                          '${e.at.microsecondsSinceEpoch}-${e.message}'),
                                      entry: e,
                                      filter: _filter,
                                      animateIn: animateNew && index < added,
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _header(ConnectiveTheme t, AppStore store, List<LogEntry> entries) {
    final status = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _LogLiveDot(active: store.backendAlive, size: _liveDot),
        const SizedBox(width: _liveDot),
        Text(
          'Live',
          style: t.caption.copyWith(
            fontWeight: FontWeight.w600,
            color: t.textSecondary,
          ),
        ),
        const SizedBox(width: ConnectiveTheme.s12),
        Text(
          '${entries.length} '
          '${entries.length == 1 ? 'entry' : 'entries'}',
          style: t.caption.copyWith(color: t.textTertiary),
        ),
      ],
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _LevelFilter(store: store),
        const SizedBox(width: _headerGap),
        CIconButton(
          icon: Icons.copy_rounded,
          tooltip: 'Copy visible',
          onPressed: () => _copy(entries),
        ),
        const SizedBox(width: ConnectiveTheme.s4),
        CIconButton(
          icon: Icons.delete_outline_rounded,
          tooltip: 'Clear',
          onPressed: () => store.clearLogs(),
        ),
      ],
    );
    return LayoutBuilder(builder: (context, box) {
      // The status and the level/actions cluster need ~360px with the
      // bundled deterministic font. Below that, stack them instead of
      // clipping the clear button.
      if (box.maxWidth >= 460) {
        return SizedBox(
          height: _headerHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: _headerPadH),
            child: Row(
              children: [status, const Spacer(), actions],
            ),
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          _headerPadH,
          ConnectiveTheme.s8,
          _headerPadH,
          ConnectiveTheme.s8,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            status,
            const SizedBox(height: ConnectiveTheme.s8),
            Align(alignment: Alignment.centerRight, child: actions),
          ],
        ),
      );
    });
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

/// Live dot: pulses 1.0↔0.4 every 2s only while the backend is streaming.
class _LogLiveDot extends StatefulWidget {
  final bool active;
  final double size;

  const _LogLiveDot({required this.active, required this.size});

  @override
  State<_LogLiveDot> createState() => _LogLiveDotState();
}

class _LogLiveDotState extends State<_LogLiveDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: ConnectiveMotion.logPulse);
    if (widget.active) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _LogLiveDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _c.repeat(reverse: true);
    } else if (!widget.active && oldWidget.active) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final dot = Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(color: t.success, shape: BoxShape.circle),
    );
    if (!widget.active || ConnectiveMotion.reduced(context)) return dot;
    return FadeTransition(
      opacity: Tween(begin: 1.0, end: 0.4).animate(
        CurvedAnimation(parent: _c, curve: ConnectiveMotion.logPulseCurve),
      ),
      child: dot,
    );
  }
}

/// Compact minimum-level control. Values map to the store's existing
/// `logMinLevel` filter exactly as before.
class _LevelFilter extends StatelessWidget {
  final AppStore store;

  const _LevelFilter({required this.store});

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    const labels = <String>['All', 'Info+', 'Warn+', 'Errors'];
    final level = store.logMinLevel.clamp(0, labels.length - 1);
    return CFocusRingScope(
      radius: ConnectiveTheme.rMd,
      child: PopupMenuButton<int>(
        tooltip: 'Minimum level',
        initialValue: level,
        onSelected: store.setLogLevel,
        color: t.surface,
        elevation: 0,
        itemBuilder: (context) => [
          for (var i = 0; i < labels.length; i++)
            PopupMenuItem<int>(
              value: i,
              height: 36,
              child: Text(
                labels[i],
                style: t.body.copyWith(
                  color: i == level ? t.accent : t.textPrimary,
                ),
              ),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: ConnectiveTheme.s8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                labels[level],
                style: t.caption.copyWith(color: t.textSecondary),
              ),
              const SizedBox(width: ConnectiveTheme.s4),
              Icon(
                Icons.expand_more_rounded,
                size: 16,
                color: t.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LogRow extends StatefulWidget {
  final LogEntry entry;
  final String filter;
  final bool animateIn;

  const _LogRow({
    super.key,
    required this.entry,
    required this.filter,
    this.animateIn = false,
  });

  @override
  State<_LogRow> createState() => _LogRowState();
}

class _LogRowState extends State<_LogRow> {
  static const double _timeWidth = 64;
  static const double _badgeWidth = 52;
  static const double _badgeHeight = 18;
  static const double _badgeTextSize = 10.5;
  static const double _rowPadV = ConnectiveTheme.s4;
  static const double _rowPadH = ConnectiveTheme.s16;
  static const double _rowMinHeight = 28;
  static const double _rowGap = ConnectiveTheme.s12;

  static final RegExp _ansiPattern = RegExp(
    r'(?:\x1B\[[0-9;?]*[ -/]*[@-~])|(?:\[[0-9;]*m)',
  );

  bool _hover = false;

  String get _levelLabel => switch (widget.entry.level) {
        0 => 'DEBUG',
        1 => 'INFO',
        2 => 'WARN',
        3 => 'ERROR',
        _ => 'DEBUG',
      };

  @override
  Widget build(BuildContext context) {
    final t = ConnectiveTheme.of(context);
    final e = widget.entry;
    final displayed = _stripAnsi(e.message);
    final (fill, foreground) = _levelColors(t, e.level);

    final row = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: ConnectiveMotion.dur(context, ConnectiveMotion.hover),
        curve: ConnectiveMotion.standard,
        constraints: const BoxConstraints(minHeight: _rowMinHeight),
        padding: const EdgeInsets.symmetric(
          horizontal: _rowPadH,
          vertical: _rowPadV,
        ),
        color: _hover ? t.surfaceHover : ConnectiveTheme.transparent,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: _timeWidth,
              child: Text(
                _clock(e.at),
                style: t.logText.copyWith(
                  color: t.textTertiary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: _rowGap),
            Container(
              width: _badgeWidth,
              height: _badgeHeight,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(ConnectiveTheme.rXs),
              ),
              child: Text(
                _levelLabel,
                maxLines: 1,
                textAlign: TextAlign.center,
                style: t.caption.copyWith(
                  fontSize: _badgeTextSize,
                  fontWeight: FontWeight.w600,
                  height: 1,
                  color: foreground,
                ),
              ),
            ),
            const SizedBox(width: _rowGap),
            Expanded(
              child: SelectableText.rich(
                TextSpan(
                  style: t.logText,
                  children: _messageSpans(t, displayed),
                ),
                cursorColor: t.accent,
              ),
            ),
          ],
        ),
      ),
    );
    if (!widget.animateIn) return row;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: ConnectiveMotion.dur(context, ConnectiveMotion.logRow),
      curve: ConnectiveMotion.standard,
      builder: (context, v, child) =>
          Opacity(opacity: v.clamp(0.0, 1.0), child: child),
      child: row,
    );
  }

  static (Color, Color) _levelColors(ConnectiveTheme t, int level) {
    return switch (level) {
      1 => (t.neutralChip, t.textPrimary),
      2 => (t.warningTint, t.warning),
      3 => (t.dangerTint, t.danger),
      _ => (t.neutralChip, t.textSecondary),
    };
  }

  static String _clock(DateTime at) {
    final h = at.hour.toString().padLeft(2, '0');
    final m = at.minute.toString().padLeft(2, '0');
    final s = at.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  static String _stripAnsi(String raw) => raw.replaceAll(_ansiPattern, '');

  List<TextSpan> _messageSpans(ConnectiveTheme t, String message) {
    final filter = widget.filter;
    if (filter.isEmpty) {
      return <TextSpan>[TextSpan(text: message, style: t.logText)];
    }
    final highlight = t.logText.copyWith(backgroundColor: t.accentTint);
    final matches = RegExp(
      RegExp.escape(filter),
      caseSensitive: false,
    ).allMatches(message);
    final spans = <TextSpan>[];
    var start = 0;
    for (final match in matches) {
      if (match.start > start) {
        spans.add(
          TextSpan(
              text: message.substring(start, match.start), style: t.logText),
        );
      }
      if (match.end > match.start) {
        spans.add(
          TextSpan(
              text: message.substring(match.start, match.end),
              style: highlight),
        );
      }
      start = match.end;
    }
    if (start < message.length) {
      spans.add(TextSpan(text: message.substring(start), style: t.logText));
    }
    if (spans.isEmpty) {
      spans.add(TextSpan(text: message, style: t.logText));
    }
    return spans;
  }
}
