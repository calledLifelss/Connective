import 'package:connective/services/android_bridge.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Android transport tests: framing, timeouts, error mapping.
/// The native side is mocked at the channel level; no device needed.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methods = MethodChannel('connective/backend');

  final calls = <MethodCall>[];
  var failNext = false;

  setUp(() {
    calls.clear();
    failNext = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'backend.ping':
          return {'version': '1'};
        case 'backend.call':
          final args = Map<String, dynamic>.from(call.arguments as Map);
          final method = args['method'] as String;
          if (failNext) return {'error': 'boom'};
          if (method == 'state.get') {
            return {
              'payload': {'state': 'disconnected', 'auto': true}
            };
          }
          return {'payload': null};
        case 'vpn.prepare':
          return {'granted': true, 'consentRequired': false};
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methods, null);
  });

  test('connect attaches, call forwards method vocabulary', () async {
    final bridge = AndroidBridge();
    expect(bridge.isConnected, isFalse);
    await bridge.connect('android');
    expect(bridge.isConnected, isTrue);
    final out = await bridge.call('state.get');
    expect((out as Map)['state'], 'disconnected');
    final last = calls.last;
    expect(last.method, 'backend.call');
    final args = Map<String, dynamic>.from(last.arguments as Map);
    expect(args['method'], 'state.get');
    await bridge.dispose();
  });

  test('backend errors surface as exceptions, never fake success',
      () async {
    final bridge = AndroidBridge();
    await bridge.connect('android');
    failNext = true;
    expect(() => bridge.call('state.get'), throwsException);
    await bridge.dispose();
  });

  test('call before connect fails loudly', () async {
    final bridge = AndroidBridge();
    expect(() => bridge.call('state.get'), throwsStateError);
  });

  test('vpn.prepare returns consent state', () async {
    final bridge = AndroidBridge();
    final prep = await bridge.vpnPrepare();
    expect(prep['granted'], isTrue);
  });
}
