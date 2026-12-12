import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'android_bridge.dart';

/// A GitHub release that is newer than the running build.
class AndroidRelease {
  final String version; // tag without leading v, e.g. 6.0.4
  final String name;
  final String body;
  final String htmlUrl;
  final String? apkUrl;
  final String? apkName;

  const AndroidRelease({
    required this.version,
    required this.name,
    required this.body,
    required this.htmlUrl,
    this.apkUrl,
    this.apkName,
  });
}

/// Android self-update: anonymous GitHub Releases check + staged APK
/// download + system installer hand-off. Desktop updates stay with
/// the Go daemon's signed-manifest flow; Android has no updater
/// asset pipeline yet, so when a release carries no `.apk` asset the
/// Update action opens the release page instead of faking an install.
/// Channel + auto-check preferences persist locally (the mobile
/// engine has no updater settings of its own).
class AndroidUpdateService extends ChangeNotifier {
  AndroidUpdateService({required this.bridge, http.Client? client})
      : _client = client ?? http.Client(),
        _ownsClient = client == null;

  final AndroidBridge bridge;
  final http.Client _client;
  final bool _ownsClient;

  static const _owner = 'calledLifelss';
  static const _repo = 'Connective';
  static const _kChannel = 'android_update_channel';
  static const _kLastCheck = 'android_update_lastcheck_ms';
  static const _kAutoCheck = 'android_update_autocheck';
  static const _kAutoSync = 'android_update_autosync';
  static const _kAutoSyncAt = 'android_update_autosync_ms';

  bool checking = false;
  bool downloading = false;
  double? downloadProgress; // 0..1 when content-length is known
  AndroidRelease? available;
  String? error;
  DateTime? lastChecked;
  String channel = 'stable'; // 'stable' | 'beta'
  bool autoCheck = true;

  String? _currentVersion;
  bool _installSettingsOpened = false;

  bool get updateAvailable => available != null;
  bool get installSettingsOpened => _installSettingsOpened;

  Future<void> loadPrefs() async {
    try {
      final p = await SharedPreferences.getInstance();
      channel = p.getString(_kChannel) ?? 'stable';
      autoCheck = p.getBool(_kAutoCheck) ?? true;
      final ms = p.getInt(_kLastCheck);
      if (ms != null) lastChecked = DateTime.fromMillisecondsSinceEpoch(ms);
    } catch (_) {
      // Headless/test: defaults stand.
    }
    notifyListeners();
  }

  Future<void> setChannel(String c) async {
    if (c != channel) available = null;
    channel = c;
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kChannel, c);
    } catch (_) {}
  }

  Future<void> setAutoCheck(bool v) async {
    autoCheck = v;
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_kAutoCheck, v);
    } catch (_) {}
  }

  /// Auto-sync-subscriptions preference (Updates screen switch). The
  /// shell stamps the last run via [stampAutoSync] after a launch sync.
  Future<bool> autoSyncEnabled() async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getBool(_kAutoSync) ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> setAutoSync(bool v) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_kAutoSync, v);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> stampAutoSync() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_kAutoSyncAt, DateTime.now().millisecondsSinceEpoch);
    } catch (_) {}
  }

  Future<bool> autoSyncDue() async {
    if (!await autoSyncEnabled()) return false;
    try {
      final p = await SharedPreferences.getInstance();
      final ms = p.getInt(_kAutoSyncAt);
      if (ms == null) return true;
      return DateTime.now().difference(
                DateTime.fromMillisecondsSinceEpoch(ms),
              ) >=
          const Duration(hours: 12);
    } catch (_) {
      return false;
    }
  }

  /// Running app version (`versionName` via debug.info), cached.
  Future<String> currentVersion() async {
    if (_currentVersion != null) return _currentVersion!;
    try {
      final info = await bridge.debugInfo();
      final v = info['versionName']?.toString();
      if (v != null && v.isNotEmpty) _currentVersion = v;
    } catch (_) {}
    return _currentVersion ?? '0.0.0';
  }

  /// Compare dotted versions with an optional `-pre.release` suffix:
  /// numeric core first, then a bare release outranks its prereleases
  /// (`6.1.0-beta.1 < 6.1.0`), suffixes compare segment-wise.
  static int compareVersions(String a, String b) {
    List<Object> parse(String v) {
      final s = v.trim().replaceFirst(RegExp(r'^v'), '');
      final dash = s.indexOf('-');
      final core = dash < 0 ? s : s.substring(0, dash);
      final pre = dash < 0 ? null : s.substring(dash + 1);
      return [
        for (final part in core.split('.'))
          int.tryParse(part) ?? 0,
        if (pre == null) '\u{10FFFF}' else pre,
      ];
    }

    final pa = parse(a);
    final pb = parse(b);
    final n = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < n; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x is int && y is int) {
        if (x != y) return x.compareTo(y);
      } else {
        final c = x.toString().compareTo(y.toString());
        if (c != 0) return c;
      }
    }
    return 0;
  }

  AndroidRelease? _parseRelease(Map<String, dynamic> j) {
    final tag = (j['tag_name'] as String?)?.trim();
    if (tag == null || tag.isEmpty || j['draft'] == true) return null;
    String? apkUrl;
    String? apkName;
    final assets = j['assets'];
    if (assets is List) {
      for (final a in assets) {
        if (a is Map) {
          final name = a['name']?.toString() ?? '';
          if (name.toLowerCase().endsWith('.apk')) {
            apkName = name;
            apkUrl = a['browser_download_url']?.toString();
            break;
          }
        }
      }
    }
    return AndroidRelease(
      version: tag.startsWith('v') ? tag.substring(1) : tag,
      name: (j['name'] as String?)?.trim().isNotEmpty == true
          ? j['name'] as String
          : tag,
      body: (j['body'] as String?) ?? '',
      htmlUrl: (j['html_url'] as String?) ?? '',
      apkUrl: apkUrl,
      apkName: apkName,
    );
  }

  /// Check for a newer release on [channel] (defaults to the stored
  /// channel). Returns true when an update is available.
  Future<bool> check({String? channel}) async {
    if (checking) return available != null;
    checking = true;
    error = null;
    notifyListeners();
    try {
      final current = await currentVersion();
      final ch = channel ?? this.channel;
      final uri = ch == 'beta'
          ? Uri.parse(
              'https://api.github.com/repos/$_owner/$_repo/releases?per_page=20')
          : Uri.parse(
              'https://api.github.com/repos/$_owner/$_repo/releases/latest');
      final resp = await _client.get(
        uri,
        headers: const {'Accept': 'application/vnd.github+json'},
      ).timeout(const Duration(seconds: 20));
      lastChecked = DateTime.now();
      try {
        final p = await SharedPreferences.getInstance();
        await p.setInt(
            _kLastCheck, lastChecked!.millisecondsSinceEpoch);
      } catch (_) {}
      if (resp.statusCode == 403 || resp.statusCode == 429) {
        error = 'GitHub rate limit reached — try again later.';
        return false;
      }
      if (resp.statusCode != 200) {
        error = 'Update check failed (HTTP ${resp.statusCode}).';
        return false;
      }
      final decoded = jsonDecode(resp.body);
      AndroidRelease? rel;
      if (decoded is Map<String, dynamic>) {
        rel = _parseRelease(decoded);
      } else if (decoded is List) {
        for (final e in decoded) {
          if (e is Map<String, dynamic>) {
            rel = _parseRelease(e);
            if (rel != null) break;
          }
        }
      }
      if (rel == null) {
        error = 'No releases found.';
        return false;
      }
      if (compareVersions(rel.version, current) > 0) {
        available = rel;
        return true;
      }
      available = null;
      return false;
    } catch (e) {
      error = 'Could not check for updates. Check your connection.';
      return false;
    } finally {
      checking = false;
      notifyListeners();
    }
  }

  /// Install the available release: download its APK asset when the
  /// release carries one and hand it to the system installer;
  /// otherwise open the release page in the browser.
  Future<void> install() async {
    final rel = available;
    if (rel == null || downloading) return;
    _installSettingsOpened = false;
    if (rel.apkUrl == null) {
      if (rel.htmlUrl.isNotEmpty) await bridge.openUrl(rel.htmlUrl);
      return;
    }
    downloading = true;
    downloadProgress = null;
    notifyListeners();
    try {
      final dir = await bridge.appFilesDir();
      if (dir.isEmpty) {
        error = 'Update storage is unavailable on this device.';
        return;
      }
      final updateDir = Directory('$dir/updates')..createSync(recursive: true);
      final file = File('${updateDir.path}/update.apk');
      final req = http.Request('GET', Uri.parse(rel.apkUrl!));
      final streamed = await _client.send(req).timeout(
            const Duration(minutes: 10),
            onTimeout: () => throw TimeoutException('download timed out'),
          );
      if (streamed.statusCode != 200) {
        error = 'Download failed (HTTP ${streamed.statusCode}).';
        return;
      }
      final total = streamed.contentLength;
      var received = 0;
      final sink = file.openWrite();
      try {
        await for (final chunk in streamed.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (total != null && total > 0) {
            downloadProgress = received / total;
            notifyListeners();
          }
        }
      } finally {
        await sink.close();
      }
      final opened = await bridge.installApk(file.path);
      _installSettingsOpened = !opened;
      if (!opened) {
        error =
            'Allow installs for Connective in system settings, then tap Update again.';
      }
    } catch (e) {
      error = 'The update could not be downloaded.';
    } finally {
      downloading = false;
      downloadProgress = null;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    if (_ownsClient) _client.close();
    super.dispose();
  }
}
