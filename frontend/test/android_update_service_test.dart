import 'dart:convert';
import 'dart:io';

import 'package:connective/services/android_bridge.dart';
import 'package:connective/services/android_update_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBridge extends AndroidBridge {
  _FakeBridge(this.dir);
  final String dir;
  String? installedPath;
  String? installedExpectedVersion;

  @override
  Future<Map<String, dynamic>> debugInfo() async =>
      {'versionName': '6.0.4'};
  @override
  Future<String> appFilesDir() async => dir;
  @override
  Future<bool> installApk(String path, [String? expectedVersion]) async {
    installedPath = path;
    installedExpectedVersion = expectedVersion;
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('compareVersions orders releases and prereleases', () {
    expect(AndroidUpdateService.compareVersions('6.0.4', '6.0.3'),
        greaterThan(0));
    expect(AndroidUpdateService.compareVersions('v6.0.4', '6.0.4'), 0);
    expect(AndroidUpdateService.compareVersions('6.1.0-beta.1', '6.1.0'),
        lessThan(0));
    expect(AndroidUpdateService.compareVersions('6.0.10', '6.0.9'),
        greaterThan(0));
    expect(AndroidUpdateService.compareVersions('6.0.4-beta.2', '6.0.4-beta.1'),
        greaterThan(0));
    // Segment-wise numeric suffixes (beta.10 > beta.2, not lexicographic).
    expect(AndroidUpdateService.compareVersions('6.0.4-beta.10', '6.0.4-beta.2'),
        greaterThan(0));
    // Android platform builds of the same core version outrank the
    // bare version an installed APK reports.
    expect(AndroidUpdateService.compareVersions('6.0.4-android.1', '6.0.4'),
        greaterThan(0));
    expect(AndroidUpdateService.compareVersions('6.0.4', '6.0.4-android.1'),
        lessThan(0));
    expect(
        AndroidUpdateService.compareVersions(
            '6.0.4-android.2', '6.0.4-android.1'),
        greaterThan(0));
  });

  test('beta check offers highest version, not first list entry', () async {
    final bridge = _FakeBridge('/tmp');
    http.Response listResp() => http.Response(
          jsonEncode([
            {
              'tag_name': 'v6.0.4',
              'name': 'Connective 6.0.4',
              'body': '',
              'html_url': 'https://example.test/r604',
              'draft': false,
              'assets': const [],
            },
            {
              'tag_name': 'v6.0.4-android.1',
              'name': 'Connective 6.0.4 android.1',
              'body': '',
              'html_url': 'https://example.test/r604a1',
              'draft': false,
              'prerelease': true,
              'assets': [
                {
                  'name': 'Connective-android.apk',
                  'browser_download_url': 'https://example.test/a.apk',
                },
              ],
            },
            {
              'tag_name': 'v6.0.5',
              'name': 'Connective 6.0.5',
              'body': '',
              'html_url': 'https://example.test/r605',
              'draft': false,
              'prerelease': true,
              'assets': [
                {
                  'name': 'Connective-android.apk',
                  'browser_download_url': 'https://example.test/b.apk',
                },
              ],
            },
          ]),
          200,
        );
    final client = MockClient((req) async {
      if (req.url.path.endsWith('/releases')) return listResp();
      return http.Response('{}', 404);
    });
    final svc = AndroidUpdateService(bridge: bridge, client: client);
    addTearDown(svc.dispose);
    // Current is 6.0.4 (fake bridge): the bare v6.0.4 entry must not
    // shadow the newer builds, and 6.0.5 beats 6.0.4-android.1.
    expect(await svc.check(channel: 'beta'), isTrue);
    expect(svc.available?.version, '6.0.5');
  });

  test('beta check offers android.1 build to a plain 6.0.4 install',
      () async {
    final bridge = _FakeBridge('/tmp');
    final client = MockClient((req) async {
      return http.Response(
        jsonEncode([
          {
            'tag_name': 'v6.0.4',
            'name': 'Connective 6.0.4',
            'body': '',
            'html_url': 'https://example.test/r604',
            'draft': false,
            'assets': const [],
          },
          {
            'tag_name': 'v6.0.4-android.1',
            'name': 'android.1',
            'body': '',
            'html_url': 'https://example.test/r604a1',
            'draft': false,
            'prerelease': true,
            'assets': [
              {
                'name': 'Connective-android.apk',
                'browser_download_url': 'https://example.test/a.apk',
              },
            ],
          },
        ]),
        200,
      );
    });
    final svc = AndroidUpdateService(bridge: bridge, client: client);
    addTearDown(svc.dispose);
    expect(await svc.check(channel: 'beta'), isTrue);
    expect(svc.available?.version, '6.0.4-android.1');
  });

  test('digest mismatch is refused, installer never invoked', () async {
    final tmp = await Directory.systemTemp.createTemp('updsvc-short');
    addTearDown(() => tmp.delete(recursive: true));
    final bridge = _FakeBridge(tmp.path);
    final client = MockClient((req) async {
      if (req.url.path.endsWith('/releases/latest')) {
        return http.Response(
          jsonEncode({
            'tag_name': 'v6.1.0',
            'name': 'x',
            'body': '',
            'html_url': 'https://example.test/r',
            'draft': false,
            'assets': [
              {
                'name': 'a.apk',
                'browser_download_url': 'https://example.test/a.apk',
                // Wrong digest for the body below: must be refused.
                'digest': 'sha256:${'0' * 64}',
              },
            ],
          }),
          200,
        );
      }
      return http.Response.fromStream(http.StreamedResponse(
        Stream.value(List.filled(100, 7)),
        200,
        contentLength: 100,
      ));
    });
    final svc = AndroidUpdateService(bridge: bridge, client: client);
    addTearDown(svc.dispose);
    expect(await svc.check(), isTrue);
    await svc.install();
    expect(svc.error, isNotNull);
    expect(bridge.installedPath, isNull);
  });

  test('check finds newer release and install downloads then hands off',
      () async {
    final tmp = await Directory.systemTemp.createTemp('updsvc');
    addTearDown(() => tmp.delete(recursive: true));
    final bridge = _FakeBridge(tmp.path);
    final client = MockClient((req) async {
      if (req.url.path.endsWith('/releases/latest')) {
        return http.Response(
          jsonEncode({
            'tag_name': 'v6.1.0',
            'name': 'Connective 6.1.0',
            'body': '- shiny\n- new',
            'html_url': 'https://example.test/release',
            'draft': false,
            'assets': [
              {
                'name': 'Connective-6.1.0-android.apk',
                'browser_download_url':
                    'https://example.test/Connective-6.1.0-android.apk',
              },
            ],
          }),
          200,
        );
      }
      return http.Response.fromStream(http.StreamedResponse(
        Stream.value(List.filled(2048, 7)),
        200,
        contentLength: 2048,
      ));
    });
    final svc = AndroidUpdateService(bridge: bridge, client: client);
    addTearDown(svc.dispose);

    expect(await svc.check(), isTrue);
    expect(svc.available?.version, '6.1.0');
    expect(svc.available?.apkUrl, contains('.apk'));

    await svc.install();
    expect(svc.downloading, isFalse);
    expect(svc.error, isNull);
    expect(bridge.installedPath, isNotNull);
    final f = File(bridge.installedPath!);
    expect(await f.exists(), isTrue);
    expect(await f.length(), 2048);
  });

  test('check reports up-to-date when nothing newer exists', () async {
    final bridge = _FakeBridge('/tmp');
    final client = MockClient((req) async => http.Response(
          jsonEncode({
            'tag_name': 'v6.0.4',
            'name': 'Connective 6.0.4',
            'body': '',
            'html_url': 'https://example.test/release',
            'assets': const [],
          }),
          200,
        ));
    final svc = AndroidUpdateService(bridge: bridge, client: client);
    addTearDown(svc.dispose);
    expect(await svc.check(), isFalse);
    expect(svc.available, isNull);
    expect(svc.error, isNull);
  });
}
