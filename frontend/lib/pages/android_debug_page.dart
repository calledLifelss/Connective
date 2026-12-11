import 'dart:async';

import 'package:flutter/material.dart';

import '../services/debug_log_store.dart';
import '../theme/connective_theme.dart';

/// Session diagnostics screen (additional to the normal Logs
/// tab, which shows backend log-viewer output). Live session lines
/// from Flutter + Kotlin + Go, newest at the bottom with autoscroll,
/// severity filter, display clear, and one-tap export.
class AndroidDebugPage extends StatefulWidget {
  final DebugLogStore debug;
  final Future<Map<String, dynamic>> Function() fetchInfo;
  final Future<String?> Function() onExport;

  const AndroidDebugPage(
      {super.key,
      required this.debug,
      required this.fetchInfo,
      required this.onExport});

  @override
  State<AndroidDebugPage> createState() => _AndroidDebugPageState();
}

class _AndroidDebugPageState extends State<AndroidDebugPage> {
  Timer? _poll;
  final _scroll = ScrollController();
  int _minLevel = 0;
  bool _paused = false;
  Map<String, dynamic>? _info;
  String? _exportMsg;

  @override
  void initState() {
    super.initState();
    widget.debug.pullRecent(n: 500);
    _poll = Timer.periodic(
        ConnectiveMotion.debugPoll, (_) => widget.debug.pullRecent(n: 200));
    widget.fetchInfo().then((m) {
      if (mounted) setState(() => _info = m);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _maybeFollow() {
    if (_paused || !_scroll.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.debug,
      builder: (context, _) {
        final t = ConnectiveTheme.of(context);
        final shown = widget.debug.entries
            .where((e) => e.level >= _minLevel)
            .toList();
        _maybeFollow();
        return Column(
          children: [
            _infoHeader(t),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: ConnectiveTheme.s12, vertical: ConnectiveTheme.s6),
              // Chips scroll horizontally so the action buttons are
              // never pushed off-screen (previously the Row overflowed
              // on narrow phones and Export was unreachable).
              child: Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (var i = 0; i < 4; i++)
                            Padding(
                              padding: const EdgeInsets.only(right: ConnectiveTheme.s6),
                              child: ChoiceChip(
                                label: Text(DebugEntry.levelName(i)),
                                selected: _minLevel == i,
                                onSelected: (_) =>
                                    setState(() => _minLevel = i),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _paused ? 'Resume' : 'Pause',
                    icon: Icon(
                        _paused ? Icons.play_arrow : Icons.pause),
                    onPressed: () =>
                        setState(() => _paused = !_paused),
                  ),
                  IconButton(
                    tooltip: 'Clear display (file kept)',
                    icon: const Icon(Icons.clear_all),
                    onPressed: widget.debug.clearDisplay,
                  ),
                  IconButton(
                    tooltip: 'Export log',
                    icon: const Icon(Icons.share),
                    onPressed: _export,
                  ),
                ],
              ),
            ),
            if (_exportMsg != null)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: ConnectiveTheme.s12),
                child: Text(_exportMsg!,
                    style: t.caption.copyWith(color: t.textSecondary)),
              ),
            Expanded(
              child: Container(
                margin: const EdgeInsets.fromLTRB(ConnectiveTheme.s12, 0, ConnectiveTheme.s12, ConnectiveTheme.s12),
                decoration: BoxDecoration(
                  color: t.bg,
                  borderRadius: BorderRadius.circular(ConnectiveTheme.rSm),
                  border: Border.all(color: t.border),
                ),
                child: shown.isEmpty
                    ? Center(
                        child: Text('No lines yet.',
                            style: t.caption
                                .copyWith(color: t.textSecondary)),
                      )
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.all(ConnectiveTheme.s8),
                        itemCount: shown.length,
                        itemBuilder: (context, i) {
                          final e = shown[i];
                          return SelectableText(
                            '${_ts(e.at)} [${DebugEntry.levelName(e.level)}] [${e.comp}] ${e.msg}',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: ConnectiveTheme.fs11,
                              height: ConnectiveTheme.lineHeightTight,
                              color: _color(t, e.level),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _infoHeader(ConnectiveTheme t) {
    final m = _info;
    final eng = m?['engine'];
    final line = m == null
        ? 'loading build info…'
        : 'v${m['versionName']} ${m['flavor']} ${m['gitCommit']} · '
            'API ${m['androidApi']} ${m['abi']} · '
            'libbox ${m['libboxVersion']} · '
            'vpnPrepared=${m['vpnPrepared']}';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(ConnectiveTheme.s12, ConnectiveTheme.s8, ConnectiveTheme.s12, ConnectiveTheme.s4),
      child: Text(
        eng is Map
            ? '$line\nengine go=${eng['goVersion']} singbox=${eng['singBox']}'
            : line,
        style: t.caption.copyWith(fontSize: ConnectiveTheme.fs11, color: t.textSecondary),
      ),
    );
  }

  Future<void> _export() async {
    setState(() => _exportMsg = 'exporting…');
    try {
      final path = await widget.onExport();
      if (!mounted) return;
      setState(() => _exportMsg =
          path == null ? 'export failed (see log)' : 'exported: $path');
    } catch (e) {
      if (!mounted) return;
      setState(() => _exportMsg = 'export failed: $e');
    }
  }

  String _ts(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:'
      '${t.minute.toString().padLeft(2, '0')}:'
      '${t.second.toString().padLeft(2, '0')}.'
      '${t.millisecond.toString().padLeft(3, '0')}';

  Color _color(ConnectiveTheme t, int level) {
    switch (level) {
      case 0:
        return t.textTertiary;
      case 1:
        return t.textPrimary;
      case 2:
        return t.warning;
      default:
        return t.danger;
    }
  }
}
