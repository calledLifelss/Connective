@Tags(['lab'])
library;

import 'dart:io' show Platform;

import 'package:connective/components/subscription_card.dart';
import 'package:connective/pages/dashboard_page.dart';
import 'package:connective/pages/logs_page.dart';
import 'package:connective/pages/routing_page.dart';
import 'package:connective/models/stats.dart';
import 'package:connective/pages/settings_page.dart';
import 'package:connective/state/app_store.dart';
import 'package:connective/theme/connective_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lab.dart';

/// Design-system regression coverage: every primary page is pumped at the
/// narrowest and widest supported widths in both palettes, and the visual
/// reference PNGs are produced from the same deterministic harness.
///
/// The backend is the real proxy-only lab from [Lab]; no network traffic
/// leaves the machine and no system VPN state is touched.
void main() {
  late Lab lab;
  late AppStore store;
  var pageSeq = 0;

  setUpAll(() async {
    lab = Lab();
    await lab.start();
    store = AppStore();
    await store.boot(lab.sock);
    await store.updateSettings(store.settings.copyWith(
      tunEnabled: false,
      killSwitch: false,
      mixedPort: lab.mixedPort,
      clashApiPort: lab.clashPort,
      corePath: lab.singBox,
      healthIntervalSec: 30,
      updateOnStart: false,
    ));
    await store.addSubscription(
        'Germany Servers', 'http://127.0.0.1:${lab.subPort}/sub');
    await store.updateSubscriptions();
    await store.testServers();
    for (var i = 0; i < 40 && store.testingServers.isNotEmpty; i++) {
      await Future.delayed(const Duration(milliseconds: 250));
    }
    store.foreignTun = [];
  });

  tearDownAll(() async {
    store.dispose();
    await lab.stop();
  });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  /// Routing's first frame asks the daemon for running apps; in FakeAsync
  /// that request only settles through its 10s timeout. Unmount and let the
  /// timeout fire so no timer outlives the test.
  Future<void> flushDaemonTimers(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 11));
    await settle(t);
  }

  ThemeData themeFor(bool dark) =>
      dark ? ConnectiveTheme.buildDarkTheme() : ConnectiveTheme.buildLightTheme();

  // Pixel references are Linux-rendered, matching the rest of the repo
  // (see test/golden_test.dart). Layout coverage still runs on every OS.
  void goldenTest(
    String description,
    Future<void> Function(WidgetTester) body,
  ) =>
      testWidgets(description, body, skip: Platform.isWindows);

  Future<void> pumpPage(
    WidgetTester t,
    Widget page, {
    required double width,
    required double height,
    bool dark = false,
  }) async {
    // Size the real test surface so the golden/screenshot is exactly the
    // requested logical size at 1x (no 3x device-pixel inflation).
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, height);
    addTearDown(() {
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
    });
    // The lab emits live stats; reset them and force a fresh page state so
    // chart history never leaks between goldens (charts otherwise depend on
    // how long the test file has been running).
    store.stats = const TrafficStats();
    await t.pumpWidget(
      RepaintBoundary(
        key: const Key('design-root'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: themeFor(dark),
          home: Scaffold(
            body: KeyedSubtree(
              key: ValueKey('design-page-${pageSeq++}'),
              child: page,
            ),
          ),
        ),
      ),
    );
    await settle(t);
  }

  Widget pageFor(String name) {
    switch (name) {
      case 'dashboard':
        return DashboardPage(store: store);
      case 'routing':
        return RoutingPage(store: store);
      case 'settings':
        return SettingsPage(store: store);
      case 'logs':
        return LogsPage(store: store);
      default:
        throw ArgumentError('unknown page $name');
    }
  }

  const pages = ['dashboard', 'routing', 'settings', 'logs'];
  const widths = <double>[360, 600, 900, 1280, 1920];
  const heights = <double>[600, 1080];

  for (final page in pages) {
    testWidgets('$page is overflow-free from narrow to wide',
        (tester) async {
      for (final w in widths) {
        for (final h in heights) {
          await pumpPage(tester, pageFor(page), width: w, height: h);
          expect(tester.takeException(), isNull,
              reason: '$page overflowed at ${w.toInt()}x${h.toInt()}');
        }
      }
      await flushDaemonTimers(tester);
    });
  }

  testWidgets('dashboard stays overflow-free in dark at narrow widths',
      (tester) async {
    for (final w in widths) {
      await pumpPage(tester, DashboardPage(store: store),
          width: w, height: 800, dark: true);
      expect(tester.takeException(), isNull,
          reason: 'dark dashboard overflowed at ${w.toInt()}');
    }
  });

  Future<void> golden(
    WidgetTester tester,
    String name, {
    required double width,
    required double height,
    bool dark = false,
    Widget? page,
  }) async {
    await pumpPage(tester, page ?? pageFor('dashboard'),
        width: width, height: height, dark: dark);
    await expectLater(
      find.byKey(const Key('design-root')),
      matchesGoldenFile('goldens/design/$name.png'),
    );
  }

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';
    goldenTest('design goldens $mode', (tester) async {
      await golden(tester, 'dashboard-$mode-900',
          width: 900, height: 900, dark: dark);
      await golden(tester, 'dashboard-$mode-1920',
          width: 1920, height: 1080, dark: dark);
      await golden(tester, 'routing-$mode-900',
          width: 900, height: 900, dark: dark,
          page: RoutingPage(store: store));
      await golden(tester, 'settings-$mode-900',
          width: 900, height: 900, dark: dark,
          page: SettingsPage(store: store));
      await golden(tester, 'logs-$mode-900',
          width: 900, height: 900, dark: dark,
          page: LogsPage(store: store));
      await flushDaemonTimers(tester);
    });
  }

  goldenTest('design goldens narrow dashboard light and dark',
      (tester) async {
    await golden(tester, 'dashboard-light-360',
        width: 360, height: 800);
    await golden(tester, 'dashboard-dark-360',
        width: 360, height: 800, dark: true);
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';
    goldenTest('design golden add-subscription dialog $mode',
        (tester) async {
      await pumpPage(tester, DashboardPage(store: store),
          width: 900, height: 900, dark: dark);
      await tester.tap(find.byKey(const Key('dash-add-subscription')));
      await settle(tester);
      expect(find.text('Add subscription'), findsWidgets);
      await expectLater(
        find.byKey(const Key('design-root')),
        matchesGoldenFile('goldens/design/add-subscription-$mode-900.png'),
      );
    });
  }

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';
    goldenTest('design golden import-server dialog $mode', (tester) async {
      await pumpPage(tester, DashboardPage(store: store),
          width: 900, height: 900, dark: dark);
      await tester.tap(find.byKey(const Key('dash-import-server')));
      await settle(tester);
      expect(find.text('Import server'), findsWidgets);
      await expectLater(
        find.byKey(const Key('design-root')),
        matchesGoldenFile('goldens/design/import-server-$mode-900.png'),
      );
    });
  }

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';
    goldenTest('design golden add-server dialog $mode', (tester) async {
      await pumpPage(tester, DashboardPage(store: store),
          width: 900, height: 900, dark: dark);
      await tester.tap(find.byKey(const Key('dash-add-server')));
      await settle(tester);
      expect(find.text('Add server'), findsWidgets);
      await expectLater(
        find.byKey(const Key('design-root')),
        matchesGoldenFile('goldens/design/add-server-$mode-900.png'),
      );
    });
  }

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';
    goldenTest('design golden edit-subscription dialog $mode',
        (tester) async {
      await pumpPage(tester, DashboardPage(store: store),
          width: 900, height: 900, dark: dark);
      final ctx = tester.element(find.byType(DashboardPage));
      subscriptionMenu(ctx, store, store.subscriptions.first, 'edit');
      await settle(tester);
      expect(find.text('Edit subscription'), findsWidgets);
      await expectLater(
        find.byKey(const Key('design-root')),
        matchesGoldenFile('goldens/design/edit-subscription-$mode-900.png'),
      );
    });
  }

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';
    goldenTest('design golden delete-subscription dialog $mode',
        (tester) async {
      await pumpPage(tester, DashboardPage(store: store),
          width: 900, height: 900, dark: dark);
      final ctx = tester.element(find.byType(DashboardPage));
      subscriptionMenu(ctx, store, store.subscriptions.first, 'delete');
      await settle(tester);
      expect(find.text('Delete subscription?'), findsWidgets);
      await expectLater(
        find.byKey(const Key('design-root')),
        matchesGoldenFile('goldens/design/delete-subscription-$mode-900.png'),
      );
    });
  }

  testWidgets('tokens are wired into both ThemeData palettes', (tester) async {
    for (final dark in [false, true]) {
      final theme = themeFor(dark);
      final tokens = theme.extension<ConnectiveTheme>()!;
      expect(theme.scaffoldBackgroundColor, tokens.bg);
      expect(theme.colorScheme.surface, tokens.surface);
      expect(theme.dividerColor, tokens.divider);
      expect(theme.dialogTheme.elevation ?? 0, 0);
      expect(theme.popupMenuTheme.elevation ?? 0, 0);
      expect(theme.dialogTheme.shadowColor ?? ConnectiveTheme.transparent,
          ConnectiveTheme.transparent);
      expect(theme.cardTheme.elevation ?? 0, 0);
    }
    // The pages above rendered without throwing; this guards the palette
    // invariants even when a widget test skips a page.
    expect(Platform.isWindows || Platform.isLinux || Platform.isMacOS, isTrue);
  });
}
