import 'dart:async';
import 'dart:io';

import 'package:connective/services/backend_client.dart';
import 'package:connective/state/app_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// Scripted transport for self-heal tests: the "daemon" can die and be
/// respawned by flipping [daemonUp]; ensureBackend (the launcher
/// respawn hook the desktop shell wires) is what flips it back.
class _FakeClient implements BackendClient {
  final StreamController<Map<String, dynamic>> _events =
      StreamController<Map<String, dynamic>>.broadcast();
  bool daemonUp = true;
  bool _connected = false;

  void killDaemon() {
    daemonUp = false;
    _connected = false;
    _events.addError(StateError('daemon gone'));
  }

  @override
  Stream<Map<String, dynamic>> get events => _events.stream;

  @override
  bool get isConnected => _connected;

  @override
  Future<void> connect(String address) async {
    if (!daemonUp) throw const SocketException('refused');
    _connected = true;
  }

  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? payload]) async {
    if (!_connected) throw StateError('not connected to daemon');
    return null;
  }

  @override
  Future<void> close() async {
    _connected = false;
  }

  @override
  Future<void> dispose() async {
    await _events.close();
  }
}

void main() {
  test('autoRetryDelay backoff shape', () {
    expect(AppStore.autoRetryDelay(0), const Duration(seconds: 1));
    expect(AppStore.autoRetryDelay(1), const Duration(seconds: 2));
    expect(AppStore.autoRetryDelay(2), const Duration(seconds: 4));
    expect(AppStore.autoRetryDelay(3), const Duration(seconds: 8));
    expect(AppStore.autoRetryDelay(4), const Duration(seconds: 15));
    expect(AppStore.autoRetryDelay(99), const Duration(seconds: 15));
  });

  testWidgets('dead backend respawns itself without user action',
      (tester) async {
    final fake = _FakeClient();
    final store = AppStore();
    store.client = fake;
    var ensureCalls = 0;
    store.ensureBackend = () async {
      ensureCalls++;
      fake.daemonUp = true; // launcher respawned connectived
      return true;
    };
    addTearDown(store.dispose);

    await store.boot('fake.sock');
    expect(store.backendAlive, isTrue);

    // Daemon dies (crash/kill): NEVER touch anything user-like again —
    // the store must heal by itself: death noticed -> backoff timer ->
    // reconnect -> ensureBackend respawns -> redial -> alive.
    fake.killDaemon();
    await tester.pump(); // deliver the stream error
    expect(store.backendAlive, isFalse);

    await tester.pump(const Duration(seconds: 2));
    // Let the async reconnect chain (timers + microtasks) settle.
    for (var i = 0; i < 20 && !store.backendAlive; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(ensureCalls, greaterThanOrEqualTo(1),
        reason: 'auto-reconnect must respawn via ensureBackend');
    expect(store.backendAlive, isTrue,
        reason: 'backend must self-heal without Restart-the-app');
    expect(fake.isConnected, isTrue);
  });

  testWidgets('no auto-reconnect while quitting', (tester) async {
    final fake = _FakeClient();
    final store = AppStore();
    store.client = fake;
    var ensureCalls = 0;
    store.ensureBackend = () async {
      ensureCalls++;
      return true;
    };
    addTearDown(store.dispose);

    await store.boot('fake.sock');
    store.quitInProgress = true; // _quit() sets this before closing
    fake.killDaemon();
    await tester.pump(const Duration(seconds: 30));
    expect(ensureCalls, 0,
        reason: 'intentional quit must not be fought by auto-retry');
  });
}
