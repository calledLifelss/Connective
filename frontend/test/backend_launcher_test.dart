import 'package:connective/services/backend_launcher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('tasklistNamesConnectived', () {
    test('matches connectived.exe CSV row', () {
      const out = '"connectived.exe","1234","Console","1","8,000 K"\r\n';
      expect(BackendLauncher.tasklistNamesConnectived(out), isTrue);
    });

    test('case-insensitive image name', () {
      const out = '"ConnectiveD.EXE","42","Console","1","1,000 K"';
      expect(BackendLauncher.tasklistNamesConnectived(out), isTrue);
    });

    test('unrelated image does not match', () {
      const out = '"notepad.exe","1234","Console","1","8,000 K"\r\n';
      expect(BackendLauncher.tasklistNamesConnectived(out), isFalse);
    });

    test('localized no-tasks output does not match', () {
      // DE/FR-style info lines: no quoted connectived row.
      expect(
          BackendLauncher.tasklistNamesConnectived(
              'INFO: Aucune tâche ne correspond.\r\n'),
          isFalse);
      expect(BackendLauncher.tasklistNamesConnectived(''), isFalse);
    });
  });

  group('parseCurrentVersion', () {
    test('trims and takes first line', () {
      expect(BackendLauncher.parseCurrentVersion('6.0.0\r\n'), '6.0.0');
      expect(BackendLauncher.parseCurrentVersion(' 1.2.3 \n'), '1.2.3');
    });

    test('empty content is null', () {
      expect(BackendLauncher.parseCurrentVersion(''), isNull);
      expect(BackendLauncher.parseCurrentVersion('\r\n'), isNull);
    });
  });
}
