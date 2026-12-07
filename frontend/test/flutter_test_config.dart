import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads the bundled colour-emoji face for every widget test.
///
/// `flutter test` only exposes the test fonts, so without this the ⭐/♾️
/// markers in server names render as tofu in goldens. Noto Color Emoji has
/// no Latin coverage, so loading it does not alter ordinary text metrics.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await _load('Noto Color Emoji', 'assets/fonts/NotoColorEmoji.ttf');
  await testMain();
}

Future<void> _load(String family, String path) async {
  final bytes = await File(path).readAsBytes();
  final loader = FontLoader(family)
    ..addFont(Future.value(bytes.buffer.asByteData()));
  await loader.load();
}
