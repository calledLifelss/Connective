import 'dart:io';

import 'package:connective/models/server.dart';
import 'package:connective/theme/connective_theme.dart';
import 'package:connective/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// BUG 1 regression coverage: server names are rendered verbatim, never
/// truncated, and the ⭐/♾️ markers survive the model layer.
void main() {
  const star = '\u2B50 Turkey-2';
  const infinity = '\u267E\uFE0F 28 Days - 18.29GB';
  const persian = 'Germany (\u0627\u0636\u0637\u0631\u0627\u0631\u06CC)';
  const longName =
      'A very long subscription server name that keeps going for one hundred '
      'characters so the layout must wrap instead of clipping - 0123456789';

  Server serverWith(String name) => Server(
        id: 'id',
        name: name,
        address: '127.0.0.1',
        port: 443,
        protocol: 'vless',
      );

  group('Server.rawName', () {
    test('keeps markers and emoji verbatim', () {
      expect(serverWith(star).rawName, star);
      expect(serverWith(infinity).rawName, infinity);
      expect(serverWith(star).displayName, star);
      expect(serverWith(star).displayName, serverWith(star).rawName);
    });

    test('custom name wins but is not sanitized', () {
      final s = serverWith('ignored').copyWith(customName: star);
      expect(s.rawName, star);
    });

    test('100-character name is preserved exactly', () {
      expect(longName.length, greaterThanOrEqualTo(80));
      expect(serverWith(longName).rawName, longName);
    });
  });

  group('ServerNameText', () {
    for (final width in <double>[900, 1280]) {
      for (final name in <String>[star, infinity, longName, persian]) {
        testWidgets('renders "$name" at ${width.toInt()}px',
            (tester) async {
          tester.view.physicalSize = Size(width, 700);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(_host(
            width: width,
            child: Row(
              children: [
                const SizedBox(width: 40),
                Expanded(child: ServerNameText(name)),
                const SizedBox(width: 64),
              ],
            ),
          ));
          await tester.pumpAndSettle();

          // The full string is present. RTL names carry bidi isolates, so
          // match on the rendered (possibly isolated) string as well.
          final rendered = ServerNameText.renderString(name);
          expect(
            find.byWidgetPredicate(
              (w) => w is Text && w.data == rendered,
            ),
            findsOneWidget,
          );

          final text = tester.widget<Text>(
            find.byWidgetPredicate((w) => w is Text && w.data == rendered),
          );
          expect(text.maxLines, isNull);
          expect(text.softWrap, isTrue);
          expect(text.overflow, isNot(TextOverflow.ellipsis));
          expect(text.overflow, isNot(TextOverflow.fade));
          expect(text.overflow, isNot(TextOverflow.clip));

          // No RenderFlex overflow at either width.
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('row grows to fit a wrapping name', (tester) async {
      tester.view.physicalSize = const Size(900, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_host(
        width: 900,
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(width: 32),
            Expanded(child: ServerNameText(longName)),
            SizedBox(width: 64),
          ],
        ),
      ));
      await tester.pumpAndSettle();

      final paragraph = tester.renderObject<RenderParagraph>(
        find.byWidgetPredicate(
          (w) => w is Text && w.data == longName,
        ),
      );
      expect(paragraph.size.height, greaterThan(26),
          reason: 'a 100-character name must wrap onto multiple lines');
      expect(tester.takeException(), isNull);
    });

    testWidgets('mixed Persian/Latin name gets bidi isolates', (tester) async {
      expect(ServerNameText.renderString(persian), contains('\u2068'));
      expect(ServerNameText.renderString(persian), contains('\u2069'));
      // Latin/emoji names stay byte-for-byte so find.text(rawName) works.
      expect(ServerNameText.renderString(star), star);
    });
  });

  test('name widget source contains no TextOverflow.ellipsis', () {
    final source = File('lib/widgets/common.dart').readAsStringSync();
    final start = source.indexOf('class ServerNameText');
    expect(start, greaterThanOrEqualTo(0));
    final end = source.indexOf('\nclass ', start + 1);
    final block = source.substring(start, end == -1 ? source.length : end);
    expect(block.contains('TextOverflow.ellipsis'), isFalse,
        reason: 'ServerNameText must never truncate a server name');
    expect(block.contains('TextOverflow.fade'), isFalse);
  });
}

Widget _host({required double width, required Widget child}) {
  return MaterialApp(
    theme: ConnectiveTheme.buildLightTheme(),
    home: Scaffold(
      body: Center(
        child: SizedBox(width: width, child: child),
      ),
    ),
  );
}
