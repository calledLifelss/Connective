import 'package:connective/stitch/pages/logs_page.dart' as logs;
import 'package:connective/stitch/state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regression pin for the decorative-scrollbar bug: the inner log
/// list and its Scrollbar must share one explicit controller — a
/// bare Scrollbar binds to the page-level primary scroll position
/// (thumb drags the page, list never scrolls), which is exactly the
/// failure this test would have caught (controller == null).
class _ManyLogs extends ConnectiveState {
  @override
  List<StitchLogRow>? get liveLogs => [
        for (var i = 0; i < 120; i++)
          StitchLogRow('09:00:${(i % 60).toString().padLeft(2, '0')}',
              i % 3 == 0 ? 'ERROR' : 'INFO', 'line $i'),
      ];
}

void main() {
  testWidgets('logs list scrollbar drives the list, not the page',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 1024);
    addTearDown(tester.view.resetPhysicalSize);
    final state = _ManyLogs();
    await tester.pumpWidget(MaterialApp(
      home: logs.LogsPage(state: state, onNavigate: (_) {}),
    ));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }

    final scrollbar = tester.widget<Scrollbar>(find.byType(Scrollbar));
    final list = tester.widget<ListView>(find.byType(ListView));
    expect(scrollbar.controller, isNotNull,
        reason: 'Scrollbar must own the list controller');
    expect(identical(scrollbar.controller, list.controller), isTrue,
        reason: 'thumb, wheel and drag must all drive the same list');

    final before = list.controller!.offset;
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pump(const Duration(milliseconds: 300));
    expect(list.controller!.offset, greaterThan(before));
    state.dispose();
  });
}
