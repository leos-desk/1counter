import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onecounter/counter_data.dart';
import 'package:onecounter/main.dart';

void main() {
  testWidgets('taps the primary count and requests a save per switch', (
    tester,
  ) async {
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final store = CounterData(File('unused.json'))
      ..counters = [
        Counter(
          id: 'a',
          name: '计数器 A',
          created: yesterday,
          goal: 10,
          events: [CountEvent(yesterday, 566), CountEvent(now, 6)],
        ),
        Counter(id: 'b', name: '计数器 B', created: now),
      ];

    var saves = 0;
    Future<void> openCounter(String name) async {
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
    }

    Finder primaryCount(String label, String number) => find.descendant(
      of: find.widgetWithText(TextButton, label),
      matching: find.text(number),
    );

    await tester.pumpWidget(
      MaterialApp(home: CounterHome(store, () => saves++)),
    );
    await openCounter('计数器 A');
    final today = primaryCount('今日计数', '6');
    final total = primaryCount('总计数', '572');
    expect(today, findsOneWidget);
    await tester.tap(today);
    await tester.pumpAndSettle();
    expect(total, findsOneWidget);
    expect(find.text('今日目标 6 / 10'), findsOneWidget);
    expect(saves, 1);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await openCounter('计数器 B');
    expect(primaryCount('今日计数', '0'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await openCounter('计数器 A');
    expect(total, findsOneWidget);

    await tester.tap(total);
    await tester.pumpAndSettle();
    expect(today, findsOneWidget);
    expect(saves, 2);
  });
}
