import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onecounter/counter_data.dart';
import 'package:onecounter/main.dart';

const preview = ValueKey('counter-reorder-preview');
const insertionLine = ValueKey('counter-reorder-insertion-line');

Counter counter(String name, {bool showHome = true}) =>
    Counter(id: name, name: name, created: DateTime(2026), showHome: showHome);

void main() {
  testWidgets('a held row lifts, opens a gap, and saves the filtered order', (
    tester,
  ) async {
    final store = CounterData(File('unused.json'))
      ..counters = [
        counter('A'),
        counter('Hidden', showHome: false),
        counter('B'),
        counter('C'),
        counter('D'),
        counter('E'),
      ];
    var saves = 0;
    await tester.pumpWidget(
      MaterialApp(home: CounterHome(store, () => saves++)),
    );

    expect(find.byIcon(Icons.drag_indicator), findsNothing);
    final start = tester.getCenter(find.text('A'));
    final beforeC = tester.getCenter(find.text('C'));
    final beforeD = tester.getCenter(find.text('D'));
    final drag = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 180));
    expect(find.byKey(preview), findsNothing);
    await drag.moveTo(beforeC - const Offset(0, 20));
    for (var frame = 0; frame < 28; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }

    expect(find.byKey(preview), findsOneWidget);
    final line = find.byKey(insertionLine);
    expect(tester.getSize(line).height, 1);
    expect(tester.widget<ColoredBox>(line).color.a, closeTo(.15, .001));
    expect(tester.getCenter(find.text('C')).dy, closeTo(beforeC.dy - 73, 1));
    expect(tester.getCenter(find.text('D')).dy, closeTo(beforeD.dy - 57, 1));

    await drag.up();
    await tester.pumpAndSettle();
    expect(store.counters.map((row) => row.id), [
      'B',
      'Hidden',
      'C',
      'A',
      'D',
      'E',
    ]);
    expect(saves, 1);
    expect(find.byKey(preview), findsNothing);
    expect(find.byKey(insertionLine), findsNothing);
  });

  testWidgets(
    'stationary holds retain actions and automatic sort disables drag',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(480, 850);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final store = CounterData(File('unused.json'))
        ..counters = [counter('A'), counter('B')];
      var saves = 0;
      await tester.pumpWidget(
        MaterialApp(home: CounterHome(store, () => saves++)),
      );
      await tester.longPress(find.text('A'));
      await tester.pumpAndSettle();
      expect(find.text('编辑'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('排序'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('创建时间'));
      await tester.pumpAndSettle();
      final drag = await tester.startGesture(tester.getCenter(find.text('A')));
      await tester.pump(const Duration(milliseconds: 200));
      await drag.moveBy(const Offset(0, 65));
      await tester.pump();
      expect(find.byKey(preview), findsNothing);
      expect(find.byKey(insertionLine), findsNothing);
      await drag.up();
      expect(store.counters.map((row) => row.id), ['A', 'B']);
      expect(saves, 1);
    },
  );

  testWidgets(
    'reduced-motion drag scrolls past its source and cancels outside',
    (tester) async {
      final store = CounterData(File('unused.json'))
        ..counters = [for (var i = 0; i < 30; i++) counter('Counter $i')];
      var saves = 0;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: CounterHome(store, () => saves++),
        ),
      );
      final list = find.ancestor(
        of: find.text('Counter 0'),
        matching: find.byType(Scrollable),
      );
      final viewport = tester.getRect(list);
      final scroll = tester.state<ScrollableState>(list);
      final source = tester.getCenter(find.text('Counter 0'));
      final drag = await tester.startGesture(source);
      await tester.pump(const Duration(milliseconds: 180));
      await drag.moveTo(Offset(source.dx, viewport.bottom - 6));
      for (var frame = 0; frame < 100; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(scroll.position.pixels, greaterThan(300));
      expect(find.byKey(preview), findsNothing);
      expect(find.byKey(insertionLine), findsOneWidget);

      await drag.moveTo(Offset(source.dx, viewport.top - 20));
      await drag.up();
      await tester.pumpAndSettle();
      expect(find.byKey(insertionLine), findsNothing);
      expect(store.counters.first.id, 'Counter 0');
      expect(saves, 0);
    },
  );

  testWidgets('keyboard can change the drop gap and confirm or cancel', (
    tester,
  ) async {
    final store = CounterData(File('unused.json'))
      ..counters = [counter('A'), counter('B'), counter('C')];
    var saves = 0;
    await tester.pumpWidget(
      MaterialApp(home: CounterHome(store, () => saves++)),
    );
    final row = find.ancestor(
      of: find.text('A'),
      matching: find.byType(InkWell),
    );
    final focus = Focus.of(
      tester.element(find.descendant(of: row, matching: find.text('A'))),
    );
    focus.requestFocus();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(find.byKey(insertionLine), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byKey(insertionLine), findsNothing);
    expect(saves, 0);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(store.counters.map((row) => row.id), ['B', 'A', 'C']);
    expect(saves, 1);
  });
}
