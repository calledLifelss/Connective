import 'dart:async';

import 'package:flutter/foundation.dart';

import 'android_bridge.dart';
import '../state/app_store.dart';

/// One diagnostics line for the debug viewer.
class DebugEntry {
  final DateTime at;
  final int level; // 0=TRACE 1=INFO 2=WARN 3=ERROR
  final String comp;
  final String msg;

  const DebugEntry(this.at, this.level, this.comp, this.msg);

  static String levelName(int l) =>
      const ['TRACE', 'INFO', 'WARN', 'ERROR'][l.clamp(0, 3)];

  factory DebugEntry.fromMap(Map<String, dynamic> m) => DebugEntry(
        DateTime.fromMillisecondsSinceEpoch(
            (m['ts'] as num?)?.toInt() ??
                DateTime.now().millisecondsSinceEpoch,
            isUtc: false),
        (m['level'] as num?)?.toInt() ?? 1,
        (m['comp'] as String?) ?? '?',
        (m['msg'] as String?) ?? '',
      );
}

/// In-memory diagnostics for the debug viewer page. Sources:
/// - Flutter-side observations logged here directly (startup,
///   lifecycle, button presses, channel calls, state/error receipts);
/// - Kotlin/Go session lines pulled via `debug.recent` while the page
///   is visible (the file on disk always holds the complete history).
///
/// Privacy: never log payload *values* here — method names, error
/// summaries and safe metadata only. Secrets live in user input and
/// engine configs, both of which stay out of these lines.
class DebugLogStore extends ChangeNotifier {
  static const cap = 2000;

  final AndroidBridge bridge;
  final AppStore store;

  final List<DebugEntry> entries = [];
  StreamSubscription<Map<String, dynamic>>? _events;
  String? _lastErrorSeen;
  DateTime _lastStatsLog = DateTime.fromMillisecondsSinceEpoch(0);
  bool _disposed = false;

  DebugLogStore({required this.bridge, required this.store});

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  void log(int level, String comp, String msg) {
    entries.add(DebugEntry(DateTime.now(), level, comp, msg));
    if (entries.length > cap) {
      entries.removeRange(0, entries.length - cap);
    }
    notifyListeners();
  }

  void info(String comp, String msg) => log(1, comp, msg);
  void warn(String comp, String msg) => log(2, comp, msg);
  void error(String comp, String msg) => log(3, comp, msg);

  /// Attaches channel-call observation + backend event observation.
  /// Call once from Android boot.
  void attach() {
    bridge.callObserver = (method, durationMs, callError) {
      if (callError != null) {
        error('Flutter',
            'channel $method FAILED in ${durationMs}ms err=$callError');
      } else {
        info('Flutter', 'channel $method ok in ${durationMs}ms');
      }
    };
    _events?.cancel();
    _events = bridge.events.listen(
      (frame) {
        final type = frame['type'] as String? ?? '';
        switch (type) {
          case 'event.state':
            final p = frame['payload'];
            if (p is Map) {
              info('Flutter',
                  'STATE received ${p['from']} -> ${p['to']} reason=${p['reason']}');
            }
          case 'event.stats':
            final now = DateTime.now();
            if (now.difference(_lastStatsLog).inSeconds >= 30) {
              _lastStatsLog = now;
              final p = frame['payload'];
              if (p is Map) {
                info('Flutter',
                    'stats up=${p['upRate']}B/s down=${p['downRate']}B/s total=${p['upTotal']}/${p['downTotal']}');
              }
            }
          case 'event.vpnConsent':
            info('Flutter', 'vpnConsent payload=${frame['payload']}');
          case 'event.network':
            info('Flutter', 'network payload=${frame['payload']}');
          case 'event.vpnRevoked':
            error('Flutter', 'VPN revoked by system (unexpected)');
        }
      },
      onError: (Object e) {
        error('Flutter', 'event channel error: $e');
      },
    );
    // Surface backend-reported errors without touching AppStore logic.
    store.addListener(_watchStoreError);
    info('Flutter', 'debug observer attached');
  }

  void _watchStoreError() {
    final e = store.lastError;
    if (e != null && e != _lastErrorSeen) {
      _lastErrorSeen = e;
      error('Flutter', 'store error: $e');
    }
  }

  DateTime _mergeFloor = DateTime.fromMillisecondsSinceEpoch(0);
  final Set<String> _mergeKeys = {};

  /// Pulls the latest Kotlin/Go session lines (backfill + live poll
  /// source for the viewer). Merges by (timestamp, message) so
  /// re-polls never duplicate lines; caps the buffer.
  Future<void> pullRecent({int n = 500}) async {
    try {
      final out = await bridge.debugRecent(n: n);
      var added = 0;
      for (final m in out) {
        final e = DebugEntry.fromMap(m);
        final key = '${e.at.millisecondsSinceEpoch}|${e.comp}|${e.msg}';
        if (e.at.isAfter(_mergeFloor)) {
          entries.add(e);
          added++;
          _mergeFloor = e.at;
          _mergeKeys
            ..clear()
            ..add(key);
        } else if (e.at == _mergeFloor && _mergeKeys.add(key)) {
          // Same millisecond as the high-water mark, unseen line.
          entries.add(e);
          added++;
        }
      }
      if (entries.length > cap) {
        entries.removeRange(0, entries.length - cap);
      }
      if (added > 0) notifyListeners();
    } catch (e) {
      error('Flutter', 'debug.recent pull failed: $e');
    }
  }

  void clearDisplay() {
    entries.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _events?.cancel();
    store.removeListener(_watchStoreError);
    super.dispose();
  }
}
