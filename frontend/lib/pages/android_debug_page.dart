import 'dart:async';

import 'package:flutter/material.dart';

import '../services/debug_log_store.dart';
import '../theme/connective_theme.dart';

/// Debug-prototype diagnostics screen (additional to the normal Logs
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
  bool _follow = true;
  bool _paused = false;
  Map<String, dynamic>? _info;
  String? _exportMsg;

  @override
  void initState() {
    super.initState();
    widget.debug.pullRecent(n: 500);
    _poll = Timer.periodic(
        const Duration(seconds: 1), (_) => widget.debug.pullRecent(n: 200));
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
    if (!_follow || _paused || !_scroll.hasClients) return;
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
        final shown = widget.debug.entries
            .where((e) => e.level >= _minLevel)
            .toList();
        _maybeFollow();
        return Column(
          children: [
            _infoHeader(),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  for (var i = 0; i < 4; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(DebugEntry.levelName(i)),
                        selected: _minLevel == i,
                        onSelected: (_) =>
                            setState(() => _minLevel = i),
                      ),
                    ),
                  const Spacer(),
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
                    const EdgeInsets.symmetric(horizontal: 12),
                child: Text(_exportMsg!,
                    style: const TextStyle(
                        fontSize: 12,
                        color: ConnectiveTheme.textSecondary)),
              ),
            Expanded(
              child: Container(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(8),
                  border:
                      Border.all(color: ConnectiveTheme.border),
                ),
                child: shown.isEmpty
                    ? const Center(
                        child: Text('No lines yet.',
                            style: TextStyle(
                                color: ConnectiveTheme
                                    .textSecondary)),
                      )
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.all(8),
                        itemCount: shown.length,
                        itemBuilder: (context, i) {
                          final e = shown[i];
                          return SelectableText(
                            '${_ts(e.at)} [${DebugEntry.levelName(e.level)}] [${e.comp}] ${e.msg}',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              height: 1.35,
                              color: _color(e.level),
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

  Widget _infoHeader() {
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
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Text(
        eng is Map
            ? '$line\nengine go=${eng['goVersion']} singbox=${eng['singBox']}'
            : line,
        style: const TextStyle(
            fontSize: 11, color: ConnectiveTheme.textSecondary),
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

  Color _color(int level) {
    switch (level) {
      case 0:
        return const Color(0xFF9AA0A6);
      case 1:
        return const Color(0xFFE8EAED);
      case 2:
        return const Color(0xFFF6C453);
      default:
        return const Color(0xFFFF6B6B);
    }
  }
}
