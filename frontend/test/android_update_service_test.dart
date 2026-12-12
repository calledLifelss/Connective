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

  @override
  Future<Map<String, dynamic>> debugInfo() async =>
      {'versionName': '6.0.4'};
  @override
  Future<String> appFilesDir() async => dir;
  @override
  Future<bool> installApk(String path) async {
    installedPath = path;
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
