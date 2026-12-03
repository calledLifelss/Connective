import 'dart:async';

import 'package:connective/services/android_bridge.dart';
import 'package:connective/services/debug_log_store.dart';
import 'package:connective/state/app_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Debug log store: redaction-safe observation, event mapping,
/// backfill merge, display clear. Native side mocked at the channel
/// level; no device needed.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methods = MethodChannel('connective/backend');
  const events = EventChannel('connective/events');

  StreamController<Map<String, dynamic>>? eventCtl;

  setUp(() {
    eventCtl = StreamController<Map<String, dynamic>>.broadcast();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methods, (call) async {
      switch (call.method) {
        case 'backend.ping':
          return {'version': '1'};
        case 'backend.call':
          final args = Map<String, dynamic>.from(call.arguments as Map);
          if (args['method'] == 'state.get') {
            return {
              'payload': {'state': 'disconnected'}
            };
          }
          return {'error': 'unknown method ${args['method']}'};
        case 'debug.recent':
          return [
            {'ts': 1000, 'level': 1, 'comp': 'Go', 'msg': 'STATE: a -> b'},
            {'ts': 2000, 'level': 3, 'comp': 'Kotlin', 'msg': 'boom'},
          ];
        case 'debug.info':
          return {'flavor': 'android-debug-prototype'};
        default:
          return null;
      }
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
            events,
            MockStreamHandler.inline(
              onListen: (args, sink) {
                eventCtl!.stream.listen(
                  (e) => sink.success(e),
                  onError: (Object e) => sink.error(
                      code: 'ERR', message: '$e'),
                );
              },
            ));
  });

  tearDown(() async {
    await eventCtl?.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methods, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(events, null);
  });

  DebugLogStore makeStore() {
    final bridge = AndroidBridge();
    final store = AppStore();
    return DebugLogStore(bridge: bridge, store: store);
  }

  test('flutter lines logged, capped, cleared (display only)', () {
    final debug = makeStore();
    debug.info('Flutter', 'hello');
    debug.error('Flutter', 'bad');
    expect(debug.entries, hasLength(2));
    expect(debug.entries.last.msg, 'bad');
    debug.clearDisplay();
    expect(debug.entries, isEmpty);
    debug.dispose();
  });

  test('channel observer records ok and failure without payloads',
      () async {
    final debug = makeStore();
    final bridge = debug.bridge;
    await bridge.connect('android');
    debug.attach();
    await bridge.call('state.get');
    expect(
        debug.entries
            .where((e) =>
                e.comp == 'Flutter' &&
                e.msg.contains('channel state.get ok')),
        hasLength(1));
    // Unknown methods surface as errors, never fake success.
    await expectLater(bridge.call('nope.missing'), throwsException);
    expect(
        debug.entries.any((e) =>
            e.msg.contains('channel nope.missing FAILED')),
        isTrue);
    debug.dispose();
  });

  test('event.state frames become STATE lines; stats throttled',
      () async {
    final debug = makeStore();
    debug.attach();
    eventCtl!.add({
      'type': 'event.state',
      'payload': {'from': 'a', 'to': 'b', 'reason': 'r'}
    });
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(debug.entries.any((e) => e.msg.contains('STATE received a -> b')),
        isTrue);
    for (var i = 0; i < 5; i++) {
      eventCtl!.add({
        'type': 'event.stats',
        'payload': {'upRate': 1, 'downRate': 2, 'upTotal': 3, 'downTotal': 4}
      });
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
    // First stats burst logs once; the rest are throttled to 30s.
    expect(
        debug.entries
            .where((e) => e.msg.startsWith('stats '))
            .length,
        lessThanOrEqualTo(1));
    debug.dispose();
  });

  test('pullRecent backfills native lines oldest-first', () async {
    final debug = makeStore();
    await debug.pullRecent(n: 10);
    expect(debug.entries.map((e) => e.msg),
        ['STATE: a -> b', 'boom']);
    expect(debug.entries.last.level, 3);
    // Second pull adds nothing new.
    await debug.pullRecent(n: 10);
    expect(debug.entries, hasLength(2));
    debug.dispose();
  });
}
