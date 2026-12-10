@Tags(['lab'])
library;

import 'package:connective/main.dart';
import 'package:connective/state/app_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lab.dart';

/// Dashboard redesign coverage: the Dashboard is the primary connection
/// experience (connect + subscriptions + servers on ONE page), against
/// the REAL backend. Same harness rules as app_test.dart: boot in
/// setUp, every backend/store call in tester.runAsync, bounded pump().
void main() {
  late Lab lab;
  late AppStore store;

  setUp(() async {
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
  });

  tearDown(() async {
    store.dispose();
    await lab.stop();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  /// The connection section grew (circular power button): server rows
  /// sit below the fold in the 600px test viewport, so the lazy
  /// SliverList only builds them once scrolled into view — like a
  /// real user would. Drags until the target's center is actually
  /// inside the viewport (built ≠ tappable: the cache extent builds
  /// rows a few px offscreen).
  /// `.first` finders throw instead of going empty — normalize.
  bool wasFound(WidgetTester tester, Finder f) {
    try {
      return f.evaluate().isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  double? centerYOf(WidgetTester tester, Finder f) {
    try {
      return tester.getCenter(f).dy;
    } catch (_) {
      return null;
    }
  }

  Future<void> see(WidgetTester tester, Finder f) async {
    final view = find.byKey(const Key('dash-scroll'));
    for (var i = 0; i < 8; i++) {
      final y = wasFound(tester, f) ? centerYOf(tester, f) : null;
      if (y == null) {
        await tester.drag(view, const Offset(0, -500));
        await settle(tester);
        continue;
      }
      if (y > 60 && y < 540) break;
      await tester.drag(view, Offset(0, y <= 60 ? 250 : -250));
      await settle(tester);
    }
    await settle(tester);
  }

  Future<void> flushTimers(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 30));
  }

  Future<void> seedLab(WidgetTester tester) async {
    await tester.runAsync(() =>
        store.addSubscription('Lab', 'http://127.0.0.1:${lab.subPort}/sub'));
    await tester.runAsync(() => store.updateSubscriptions());
  }

  testWidgets('dashboard loads connection, subs and servers on one page',
      (tester) async {
    await tester.pumpWidget(ConnectiveApp(store: store));
    await settle(tester);

    // Connection section: state + connect control. The AUTO/mode text
    // is deliberately NOT on the connection card anymore — it lives in
    // the Server selection segment below (built in the scroll cache,
    // hence skipOffstage: false at the initial viewport).
    expect(find.text('Disconnected'), findsWidgets);
    expect(find.textContaining('AUTO', skipOffstage: false), findsWidgets);
    expect(find.byKey(const Key('dash-connection-expanded')), findsOneWidget);
    // Add Subscription entry point lives under the connection section.
    expect(find.byKey(const Key('dash-add-subscription')), findsOneWidget);
    // Empty state guides the user (below the fold: scroll first).
    await see(tester, find.textContaining('No servers'));
    expect(find.textContaining('No servers'), findsOneWidget);

    await seedLab(tester);
    await settle(tester);

    // Subscription + servers appear inline, no navigation needed.
    await see(tester, find.text('T1'));
    expect(find.text('Lab'), findsOneWidget);
    expect(find.text('T1'), findsOneWidget);
    expect(find.text('T2'), findsOneWidget);

    // Collapse hides servers, keeps the subscription visible.
    await see(tester, find.text('Lab'));
    await tester.tap(find.text('Lab'));
    await settle(tester);
    expect(find.text('T1'), findsNothing);
    expect(find.text('Lab'), findsOneWidget);
    await tester.tap(find.text('Lab'));
    await settle(tester);
    await see(tester, find.text('T1'));
    expect(find.text('T1'), findsOneWidget);

    // Server row expands inline to technical details and collapses.
    await tester.tap(find.text('T1'));
    await settle(tester);
    expect(find.text('Address'), findsWidgets);
    await tester.tap(find.text('T1'));
    await settle(tester);
    await flushTimers(tester);
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('add subscription flow from the dashboard', (tester) async {
    await tester.pumpWidget(ConnectiveApp(store: store));
    await settle(tester);

    // The entry point opens the existing add dialog in place.
    // Scroll it into view first: font metrics differ per platform and
    // the toolbar can sit just below the fold.
    await see(tester, find.byKey(const Key('dash-add-subscription')));
    await tester.tap(find.byKey(const Key('dash-add-subscription')));
    await settle(tester);
    expect(find.text('Add subscription'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Lab');
    await tester.enterText(
        find.widgetWithText(TextField, 'Subscription URL (https://…)'),
        'http://127.0.0.1:${lab.subPort}/sub');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
    await settle(tester);

    // Still on the dashboard: fetch servers, sub appears with T1/T2.
    await tester.runAsync(() => store.updateSubscriptions());
    await settle(tester);
    await see(tester, find.text('T1'));
    expect(find.text('Lab'), findsOneWidget);
    expect(find.text('T1'), findsOneWidget);
    expect(find.text('T2'), findsOneWidget);
    await flushTimers(tester);
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('server selection reflects in connection section',
      (tester) async {
    await tester.pumpWidget(ConnectiveApp(store: store));
    await settle(tester);
    await seedLab(tester);
    await settle(tester);

    // Select T2 (selection only — must NOT connect by itself).
    await see(tester, find.byTooltip('Select for connection').first);
    await tester.tap(find.byTooltip('Select for connection').first);
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
    await settle(tester);

    expect(store.autoMode, isFalse);
    expect(store.selectedServerId, isNotEmpty);
    final selected = store.selectedServer;
    expect(selected, isNotNull);
    // No SELECTED chip anywhere: the manual/auto state lives only in
    // the Server selection segment below the connection card (the card
    // itself deliberately carries no mode chip). The selected server's
    // name is shown by the segment help and the connection card.
    expect(find.text('SELECTED', skipOffstage: false), findsNothing);
    expect(find.textContaining(selected!.displayName), findsWidgets);
    // AUTO is gone as the mode, but the way back is obvious.
    expect(find.text('Use Auto'), findsOneWidget);
    expect(store.connectionState, 'disconnected');

    // Back to AUTO.
    await see(tester, find.text('Use Auto'));
    await tester.tap(find.text('Use Auto'));
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
    await settle(tester);
    expect(store.autoMode, isTrue);
    expect(find.text('SELECTED', skipOffstage: false), findsNothing);
    expect(find.textContaining('AUTO'), findsWidgets);
    await flushTimers(tester);
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('sticky control stays available and connect returns to top',
      (tester) async {
    if (skipIfHostTunPolluted(lab)) return;
    await tester.pumpWidget(ConnectiveApp(store: store));
    await settle(tester);
    await seedLab(tester);
    // A long list so the page actually scrolls (compact bar only
    // matters once the expanded section can scroll away). 500 nodes:
    // the dashboard must stay as usable as the management pages.
    final sw = Stopwatch()..start();
    await tester.runAsync(() => store.addSubscription(
        'Big', 'http://127.0.0.1:${lab.subPort}/sub?n=500'));
    await tester.runAsync(() => store.updateSubscriptions());
    expect(store.servers.length, 502);
    await settle(tester);
    sw.stop();
    // ignore: avoid_print
    print('DASHBOARD 500-node render+settle: ${sw.elapsedMilliseconds}ms');

    // Scroll deep: the compact bar appears with the same action.
    await tester.drag(
        find.byKey(const Key('dash-scroll')), const Offset(0, -1500));
    await settle(tester);
    expect(find.byKey(const Key('dash-compact-bar')), findsOneWidget);
    expect(
        tester
            .widget<Align>(find
                .ancestor(
                  of: find.byKey(const Key('dash-compact-bar')),
                  matching: find.byType(Align),
                )
                .first)
            .heightFactor,
        1);

    // Select T2 first so Connect has a manual target.
    final t2 = store.servers.firstWhere((s) => s.name == 'T2');
    await tester.runAsync(() => store.selectServer(t2.id));
    await settle(tester);

    // Connect from the persistent control.
    await tester.tap(find.byKey(const Key('dash-compact-connect')));
    var connected = false;
    for (var i = 0; i < 8 && !connected; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(seconds: 2)));
      await settle(tester);
      connected = find.text('Connected').evaluate().isNotEmpty;
    }
    expect(connected, isTrue);
    // The real backend connected to the SELECTED server, not AUTO.
    expect(store.activeServerId, t2.id);
    // Attention returned to the connection section: the scroll is back at
    // the top and the compact bar has collapsed (it stays mounted).
    final scrollView =
        tester.widget<CustomScrollView>(find.byKey(const Key('dash-scroll')));
    expect(scrollView.controller!.offset, 0);
    expect(
        tester
            .widget<Align>(find
                .ancestor(
                  of: find.byKey(const Key('dash-compact-bar')),
                  matching: find.byType(Align),
                )
                .first)
            .heightFactor,
        0);
    expect(find.byKey(const Key('dash-connection-expanded')), findsOneWidget);

    // Disconnect from the connection section.
    await tester.tap(find.byKey(const Key('connect-button')));
    var gone = false;
    for (var i = 0; i < 6 && !gone; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(seconds: 2)));
      await settle(tester);
      gone = find.text('Connected').evaluate().isEmpty;
    }
    expect(gone, isTrue);
    await flushTimers(tester);
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('dashboard search filters, management consolidated',
      (tester) async {
    await tester.pumpWidget(ConnectiveApp(store: store));
    await settle(tester);
    await seedLab(tester);
    await settle(tester);

    // Dashboard search narrows to matches.
    await tester.enterText(find.byKey(const Key('dash-search')), 'T1');
    await settle(tester);
    expect(find.text('T1'), findsWidgets);
    expect(find.text('T2'), findsNothing);
    await tester.enterText(find.byKey(const Key('dash-search')), '');
    await settle(tester);
    await see(tester, find.text('T2'));
    expect(find.text('T2'), findsOneWidget);

    // Everything the old tabs had lives on the dashboard now:
    // Update all, Add subscription/server/import, AUTO + TUN.
    expect(find.text('Lab'), findsOneWidget);
    // Back to the top first: deep scrolls unbuild off-screen slivers.
    await tester.drag(
        find.byKey(const Key('dash-scroll')), const Offset(0, 3000));
    await settle(tester);
    expect(find.byKey(const Key('dash-update-all')), findsOneWidget);
    expect(find.byKey(const Key('dash-add-subscription')), findsOneWidget);
    expect(find.byKey(const Key('dash-add-server')), findsOneWidget);
    expect(find.byKey(const Key('dash-import-server')), findsOneWidget);
    expect(find.byKey(const Key('dash-tun-toggle')), findsOneWidget);
    // AUTO lives in the Server selection segment (see above), which is
    // in the scroll cache but below the fold here.
    expect(find.textContaining('AUTO', skipOffstage: false), findsWidgets);

    // The TUN switch on the dashboard drives the real backend setting.
    final tun = store.settings.tunEnabled;
    await see(tester, find.byKey(const Key('dash-tun-toggle')));
    await tester.tap(find.byKey(const Key('dash-tun-toggle')));
    for (var i = 0; i < 10 && store.settings.tunEnabled == tun; i++) {
      await tester
          .runAsync(() => Future.delayed(const Duration(milliseconds: 500)));
      await settle(tester);
    }
    expect(store.settings.tunEnabled, isNot(tun));
    await flushTimers(tester);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
