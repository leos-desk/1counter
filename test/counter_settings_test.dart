import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onecounter/counter_data.dart';
import 'package:onecounter/counter_widget.dart';
import 'package:onecounter/main.dart';

void main() {
  testWidgets('switches the home primary count to the running total', (
    tester,
  ) async {
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final data = CounterData(File('unused.json'))
      ..counters.add(
        Counter(
          id: 'a',
          name: '喝水',
          goal: 5,
          showTotal: false,
          created: yesterday,
        )..events.add(CountEvent(yesterday, 8)),
      );
    var saves = 0;
    await tester.pumpWidget(
      MaterialApp(home: CounterHome(data, () => saves++)),
    );
    expect(find.text('0/5'), findsOneWidget);
    expect(find.text('8'), findsNothing);

    Future<void> toggle() async {
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('首页优先显示总计数'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1counter'));
      await tester.pumpAndSettle();
    }

    await toggle();
    expect(find.text('8'), findsOneWidget);
    expect(find.text('今日 0/5'), findsOneWidget);
    await toggle();
    expect(find.text('0/5'), findsOneWidget);
    expect(find.text('8'), findsNothing);
    expect(saves, 2);
  });

  for (final (outcome, size, label) in const [
    ('accepted', 'compact', '2×2  紧凑'),
    ('unsupported', 'wide', '4×2  横向'),
    ('platform error', 'large', '4×4  大列表'),
  ]) {
    testWidgets('shows manual widget instructions when pin is $outcome', (
      tester,
    ) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(counterWidgetChannel, (call) async {
        calls.add(call);
        if (outcome == 'platform error') {
          throw PlatformException(code: 'pin_failed');
        }
        return outcome == 'accepted';
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(counterWidgetChannel, null),
      );
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(375, 667);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final data = CounterData(
        File('unused.json'),
        persistence: const AndroidCounterPersistence(),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CounterSettings(
              data,
              () {},
              onCounter: (_) {},
              onCategories: () {},
            ),
          ),
        ),
      );
      await tester.tap(find.text('添加到桌面'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();

      expect(calls.single.method, 'pin');
      expect(calls.single.arguments, size);
      expect(find.textContaining('长按桌面空白处'), findsOneWidget);
      expect(find.textContaining('「卡片」（卡片中心）'), findsOneWidget);
      expect(find.textContaining('搜索 1counter 后添加'), findsOneWidget);
      expect(
        find.textContaining('如果桌面没有弹出确认'),
        outcome == 'accepted' ? findsOneWidget : findsNothing,
      );
    });
  }
}
