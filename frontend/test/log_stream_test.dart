import 'dart:async';

import 'package:connective/android_new/screens/settings_screen.dart';
import 'package:connective/services/android_bridge.dart';
import 'package:connective/services/backend_client.dart';
import 'package:connective/state/app_store.dart';
import 'package:connective/theme/connective_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fake transport for the log pipeline: records logs.get calls and
/// serves a scripted ring. The point under test is the wiring that was
/// missing — live event.log appends and a refresh when the Logs page
/// opens — not the transport itself (covered against the real daemon
/// by the lab-tagged suites).
class _FakeLogClient implements BackendClient {
  final StreamController<Map<String, dynamic>> _events =
      StreamController<Map<String, dynamic>>.broadcast();
  List<Map<String, dynamic>> serverLogs = [];
  int logsGetCalls = 0;
  Map<String, dynamic>? lastLogsPayload;

  @override
  Stream<Map<String, dynamic>> get events => _events.stream;

  @override
  bool get isConnected => true;

  @override
  Future<void> connect(String address) async {}

  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? payload]) async {
    if (method == 'logs.get') {
      logsGetCalls++;
      lastLogsPayload = payload;
      return serverLogs;
    }
    if (method == 'logs.clear') {
      serverLogs = [];
      return {'cleared': true};
    }
    return null;
  }

  @override
  Future<void> close() async {}

  @override
  Future<void> dispose() async {
    await _events.close();
  }
}

Map<String, dynamic> _entry(String message, int level) => {
      'at': '2026-12-10T00:00:00.000',
      'level': level,
      'message': message,
    };

void main() {
  test('live event.log appends to the store', () async {
    final store = AppStore();
    store.client = _FakeLogClient();
    addTearDown(store.dispose);

    store.applyEvent({
      'type': 'event.log',
      'payload': _entry('live warn line', 2),
    });
    expect(store.logs, hasLength(1));
    expect(store.logs.single.message, 'live warn line');
    expect(store.logs.single.level, 2);
  });

  test('refreshLogs pulls the full ring, not the 200 default', () async {
    final fake = _FakeLogClient()
      ..serverLogs = [
        _entry('connectived listening on /sock', 1),
        _entry('connected via X', 1)
      ];
    final store = AppStore();
    store.client = fake;
    addTearDown(store.dispose);

    await store.refreshLogs();
    expect(fake.lastLogsPayload, {'n': 2000, 'level': 0});
    expect(store.logs.map((e) => e.message), [
      'connectived listening on /sock',
      'connected via X',
    ]);
  });

  testWidgets('Settings logs refresh on open and show backend entries',
      (tester) async {
    final fake = _FakeLogClient()
      ..serverLogs = [_entry('backend-history-line', 1)];
    final store = AppStore();
    store.client = fake;
    addTearDown(store.dispose);

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 2400);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        theme: ConnectiveTheme.buildLightTheme(),
        darkTheme: ConnectiveTheme.buildDarkTheme(),
        home: SettingsScreen(store: store, bridge: AndroidBridge()),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(fake.logsGetCalls, greaterThanOrEqualTo(1),
        reason: 'opening Settings must re-pull logs instead of showing '
            'the stale boot snapshot');
    expect(find.textContaining('backend-history-line'), findsOneWidget);
  });
}
