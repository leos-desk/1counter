import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onecounter/main.dart';

void main() {
  testWidgets('selects presets and validates custom hex colors', (
    tester,
  ) async {
    Color? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                selected = await chooseColor(context, Colors.blue);
              },
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(counterColorPresets, hasLength(12));
    expect(counterColorPresets.map((entry) => entry.$2).toSet(), hasLength(12));
    await tester.tap(find.byTooltip('紫 #9333EA'));
    await tester.pumpAndSettle();
    expect(find.text('当前颜色 #9333EA'), findsOneWidget);
    await tester.ensureVisible(find.text('输入色号'));
    await tester.tap(find.text('输入色号'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'xyz');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, '确定').hitTestable(),
          )
          .onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextFormField), '#12abEF');
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('当前颜色 #12ABEF'), findsOneWidget);
    await tester.ensureVisible(find.text('确定').hitTestable());
    await tester.tap(find.text('确定').hitTestable());
    await tester.pumpAndSettle();
    expect(selected?.toARGB32(), 0xff12abef);
  });
}
