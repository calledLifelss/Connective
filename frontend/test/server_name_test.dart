import 'dart:io';

import 'package:connective/models/server.dart';
import 'package:connective/theme/connective_theme.dart';
import 'package:connective/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// BUG 1 regression coverage: server names are rendered verbatim, never
/// truncated, and the ⭐/♾ markers survive the model layer.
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
        testWidgets('renders "$name" at ${width.toInt()}px', (tester) async {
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

    // Verbatim rule: nothing is ever stripped from a stored name. The
    // flag emoji in the name is the one flag shown (no drawn flag asset
    // is rendered beside it), and ⭐/♾ markers survive untouched —
    // except VS16 presentation selectors, which renderString drops
    // so the bare codepoints draw from the bundled emoji font on
    // Windows (see ServerNameText.renderString).
    test('flag emoji and markers are preserved verbatim', () {
      const usFlag = '\u{1F1FA}\u{1F1F8} United States-1';
      const turkeyStar = '\u2B50 Turkey-2';
      const unlimitedInfo = '\u267E\uFE0F 28 Days - 18.29GB';
      expect(ServerNameText.renderString(usFlag), usFlag);
      expect(ServerNameText.renderString(turkeyStar), turkeyStar);
      expect(ServerNameText.renderString(unlimitedInfo),
          '\u267E 28 Days - 18.29GB');
      expect(serverWith(usFlag).rawName, usFlag);
    });

    test('RTL runs are isolated without moving the parentheses', () {
      const name = 'Germany-2 (\u0627\u06CC\u0631\u0627\u0646\u0633\u0644 '
          '\u062C\u062F\u06CC\u062F)';
      final rendered = ServerNameText.renderString(name);
      // The Persian run (both words + inner space) sits inside one
      // isolate pair; the surrounding Latin text and '(' stay outside.
      expect(rendered, contains('\u2068'));
      expect(rendered, contains('\u2069'));
      expect(rendered, startsWith('Germany-2 ('));
      expect(rendered, endsWith(')'));
      // Removing the isolate controls yields the stored name exactly.
      final stripped =
          rendered.replaceAll('\u2068', '').replaceAll('\u2069', '');
      expect(stripped, name);
    });
  });

  group('Server.isInfoEntry', () {
    test('quota/expiry remarks are info entries', () {
      expect(serverWith('25 Days - 17.77GB').isInfoEntry, isTrue);
      expect(serverWith('\u267E\uFE0F 28 Days - 18.29GB').isInfoEntry, isTrue);
      expect(serverWith('10 hours - 500MB').isInfoEntry, isTrue);
    });

    test('real server names are not info entries', () {
      expect(serverWith(star).isInfoEntry, isFalse);
      expect(serverWith(infinity).isInfoEntry, isTrue,
          reason: 'the infinity marker prefixes a quota remark');
      expect(serverWith('\u{1F1FA}\u{1F1F8} United States-1').isInfoEntry,
          isFalse);
      expect(
          serverWith('Germany-2 (\u0627\u06CC\u0631\u0627\u0646\u0633\u0644 '
                  '\u062C\u062F\u06CC\u062F)')
              .isInfoEntry,
          isFalse);
      expect(serverWith(longName).isInfoEntry, isFalse);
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
