import 'dart:async';

/// Transport-agnostic backend surface. The desktop [DaemonClient] speaks
/// the socket IPC; the Android [AndroidBridge] speaks MethodChannel /
/// EventChannel to the Kotlin VpnService layer. Both honor the same
/// method/event vocabulary (docs/IPC_CONTRACT.md), so [AppStore] keeps
/// working unchanged across transports.
abstract class BackendClient {
  /// Broadcast stream of backend event frames
  /// ({type: event.state|event.servers|..., payload}).
  Stream<Map<String, dynamic>> get events;

  bool get isConnected;

  /// Attach to the backend. [address] is the socket path on desktop;
  /// ignored on Android (the Kotlin service owns the engine).
  Future<void> connect(String address);

  /// One request/response round trip. Returns the decoded payload
  /// (Map or List) or null. Throws on backend-side errors.
  Future<dynamic> call(String method, [Map<String, dynamic>? payload]);

  /// Detach but keep reusable (see reconnect).
  Future<void> close();

  /// Permanently retire the client.
  Future<void> dispose();
}
