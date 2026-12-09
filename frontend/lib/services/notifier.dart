import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Desktop notifications (§23): connected, unexpected disconnect,
/// failover, subscription update success/failure. Best-effort and
/// silent on failure (tests, headless, missing daemons); never spam —
/// only state transitions and update completions notify.
class Notifier {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static final String _exePath = Platform.resolvedExecutable;

  /// Initialize once at startup. Never throws.
  static Future<void> init() async {
    try {
      final settings = InitializationSettings(
        linux: const LinuxInitializationSettings(
            defaultActionName: 'Open Connective'),
        // Android: status transitions (connect/failover). The VPN
        // foreground notification itself is owned by the VpnService.
        android: const AndroidInitializationSettings(
            '@mipmap/ic_launcher'),
        // Windows: REQUIRED — without windows settings the plugin
        // throws ArgumentError on initialize and notifications were
        // silently dead (the failure was swallowed into _ready=false).
        // guid is a fixed activation GUID for this app; the plugin
        // registers the AUMID (appUserModelId) for toast display.
        windows: WindowsInitializationSettings(
          appName: 'Connective',
          appUserModelId: 'calledLifelss.Connective.Desktop',
          guid: '0CA625BD-A143-4F59-8C06-ADEC3D96B62D',
          iconPath: _exePath,
        ),
      );
      await _plugin.initialize(settings: settings);
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  static Future<void> show(String title, String body) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          linux: LinuxNotificationDetails(),
          android: AndroidNotificationDetails(
            'connective-status',
            'Status',
            importance: Importance.low,
          ),
          windows: WindowsNotificationDetails(),
        ),
      );
    } catch (_) {}
  }

  /// Test hook: whether the backend accepted initialization.
  static bool get ready => _ready;
}
