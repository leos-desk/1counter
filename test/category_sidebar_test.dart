import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onecounter/counter_data.dart';
import 'package:onecounter/main.dart';

void main() {
  testWidgets('sets and clears the startup category from the folder menu', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 667);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final file = File('unused.json');
    final data = CounterData(file)
      ..addCategory('健康', 0xff174fad)
      ..addCategory('学习', 0xff6b8fac);
    final now = DateTime.now();
    data.counters.addAll([
      Counter(id: 'a', name: '喝水', category: '健康', created: now),
      Counter(id: 'b', name: '阅读', category: '学习', created: now),
    ]);
    var saved = data.backup();
    CounterData reopen() => CounterData(file)..importData(saved);
    Future<void> openApp(CounterData current) async {
      await tester.pumpWidget(
        MaterialApp(
          home: CounterHome(
            current,
            () => saved = current.backup(),
            key: ObjectKey(current),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> sidebar() async {
      await tester.tap(find.byTooltip('展开分类'));
      await tester.pumpAndSettle();
    }

    Future<void> menu(String label) async {
      await tester.tap(find.byTooltip('管理 健康'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await openApp(data);
    await sidebar();
    await menu('设为首页');
    expect(find.text('喝水'), findsOneWidget);
    expect(find.text('阅读'), findsNothing);

    await sidebar();
    await tester.tap(find.text('学习'));
    await tester.pumpAndSettle();
    expect(find.text('阅读'), findsOneWidget);
    await openApp(reopen());
    expect(find.text('喝水'), findsOneWidget);
    expect(find.text('阅读'), findsNothing);

    await sidebar();
    await menu('取消首页分类');
    expect(find.byTooltip('关闭分类'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭分类'));
    await tester.pumpAndSettle();
    await openApp(reopen());
    expect(find.text('喝水'), findsOneWidget);
    expect(find.text('阅读'), findsOneWidget);
  });

  testWidgets('sorts, renames and removes categories through the sidebar', (
    tester,
  ) async {
    final data = CounterData(File('unused.json'))
      ..addCategory('健康', 0xff174fad)
      ..addCategory('学习', 0xff6b8fac);
    final categoryId = data.categoryInfo['健康']!.id;
    final counter = Counter(
      id: 'water',
      name: '喝水',
      category: '健康',
      created: DateTime(2026, 11, 21),
    )..events.add(CountEvent(DateTime(2026, 11, 21), 3));
    data.counters.add(counter);
    var saves = 0;
    await tester.pumpWidget(
      MaterialApp(home: CounterHome(data, () => saves++)),
    );

    Future<void> sidebar() async {
      await tester.tap(find.byTooltip('展开分类'));
      await tester.pumpAndSettle();
    }

    Future<void> menu(String name, String label) async {
      await tester.tap(find.byTooltip('管理 $name'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await sidebar();
    final close = tester.element(find.byTooltip('关闭分类'));
    expect(
      ModalRoute.of(close)?.transitionDuration,
      const Duration(milliseconds: 200),
    );
    await menu('健康', '下移');
    expect(data.categories, ['学习', '健康']);
    final drag = await tester.startGesture(
      tester.getCenter(find.byIcon(Icons.drag_handle_rounded).last),
    );
    await tester.pump();
    await drag.moveBy(const Offset(0, -48));
    await tester.pump(const Duration(milliseconds: 250));
    await drag.moveBy(const Offset(0, -16));
    await tester.pump(const Duration(milliseconds: 250));
    await drag.up();
    await tester.pumpAndSettle();
    expect(data.categories, ['健康', '学习']);
    await menu('健康', '下移');
    await tester.tap(find.text('健康'));
    await tester.pumpAndSettle();
    expect(find.text('喝水'), findsOneWidget);

    await sidebar();
    await menu('健康', '编辑');
    await tester.enterText(find.byType(TextFormField), '日常');
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(counter.category, '日常');
    expect(data.categoryInfo['日常']!.id, categoryId);
    expect(data.categories, ['学习', '日常']);
    expect(
      tester
          .widget<ListTile>(
            find.ancestor(
              of: find.text('日常').last,
              matching: find.byType(ListTile),
            ),
          )
          .selected,
      isTrue,
    );

    await menu('日常', '删除');
    expect(find.textContaining('将移到未分类'), findsOneWidget);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(counter.category, isNull);
    expect(counter.total, 3);
    expect(data.categories, ['学习']);
    expect(saves, 5);

    final backup = CounterData(File('unused.json'))..importData(data.backup());
    expect(backup.categories, ['学习']);
    expect(backup.counters.single.total, 3);
    await tester.tap(find.byTooltip('关闭分类'));
    await tester.pumpAndSettle();
    expect(find.text('未分类'), findsOneWidget);
    expect(find.text('喝水'), findsOneWidget);
  });
}
