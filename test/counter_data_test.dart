import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onecounter/counter_data.dart';

void main() {
  test('follows category colors without losing the custom color', () {
    final data = CounterData(File('unused.json'))
      ..addCategory('健康', 0xff174fad);
    final counter = Counter(
      id: 'a',
      name: '喝水',
      created: DateTime(2026),
      category: '健康',
      color: 0xff112233,
      followCategoryColor: true,
    );
    data.counters.add(counter);
    expect(data.effectiveColor(counter), 0xff174fad);
    data.renameCategory('健康', '健康', 0xff445566);
    expect(data.effectiveColor(counter), 0xff445566);
    final restored = CounterData(File('unused.json'))
      ..importData(data.backup());
    final copy = restored.counters.single;
    expect(copy.followCategoryColor, isTrue);
    expect(restored.effectiveColor(copy), 0xff445566);
    copy.followCategoryColor = false;
    expect(restored.effectiveColor(copy), 0xff112233);
    copy.followCategoryColor = true;
    restored.removeCategory('健康');
    expect(restored.effectiveColor(copy), 0xff112233);
    final legacy = data.backup();
    ((legacy['counters'] as List).single as Map).remove(
      'follow_category_color',
    );
    restored.importData(legacy);
    expect(restored.counters.single.followCategoryColor, isFalse);
  });

  test('reloads home preferences and follows category changes', () async {
    final directory = await Directory.systemTemp.createTemp('onecounter-test-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/counters.json');
    final data = CounterData(file)
      ..addCategory('健康', 0xff174fad)
      ..addCategory('学习', 0xff6b8fac)
      ..homeTotalAsPrimary = true
      ..homeCategory = '健康';
    data.renameCategory('健康', '日常', 0xff174fad);
    await data.save();
    final reopened = CounterData(file);
    await reopened.load();
    expect(reopened.homeTotalAsPrimary, isTrue);
    expect(reopened.homeCategory, '日常');

    reopened.removeCategory('日常', moveTo: '学习');
    expect(reopened.homeCategory, '学习');
    reopened.removeCategory('学习');
    expect(reopened.homeCategory, isNull);
  });

  test('preserves one complete emoji and keeps legacy names intact', () {
    for (final emoji in ['💧', '🏃🏽‍♀️', '🇨🇳', '1️⃣', '👨‍👩‍👧‍👦']) {
      expect(counterEmoji(emoji), emoji);
    }
    for (final invalid in ['', 'a', '1', '💧📚', '🏃 健身']) {
      expect(counterEmoji(invalid), isNull);
    }

    final file = File('unused.json');
    final counter = Counter(
      id: 'training',
      name: '训练',
      emoji: '🏃🏽‍♀️',
      created: DateTime(2026, 11, 21),
    );
    final seed = CounterData(file)..counters.add(counter);
    seed.counters.add(
      Counter(id: 'water', name: '💧 喝水', created: counter.created),
    );

    final restored = CounterData(file)..importData(seed.backup());
    expect(restored.counters.first.displayName, '🏃🏽‍♀️ 训练');
    expect(restored.counters.first.name, '训练');
    expect(restored.counters.last.displayName, '💧 喝水');
    expect(restored.counters.last.emoji, isNull);
    restored.counters.first.emoji = null;
    expect(
      restored.counters.first
          .toBackup(restored.categoryInfo, 0)
          .containsKey('emoji'),
      isFalse,
    );
  });

  test('reloads each counter with its own primary count preference', () async {
    final directory = await Directory.systemTemp.createTemp('onecounter-test-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/counters.json');
    final now = DateTime.now();
    final a = Counter(id: 'a', name: 'A', created: now);
    final b = Counter(id: 'b', name: 'B', created: now);
    final store = CounterData(file)..counters = [a, b];

    a.totalAsPrimary = true;
    await store.save();

    final reopened = CounterData(file);
    await reopened.load();
    expect(reopened.counters.map((counter) => counter.totalAsPrimary), [
      true,
      false,
    ]);

    reopened.counters.first.totalAsPrimary = false;
    await reopened.save();
    await store.load();
    expect(store.counters.first.totalAsPrimary, false);
  });

  test('restores a v2 backup and keeps the reset as a dated log', () async {
    final directory = await Directory.systemTemp.createTemp('onecounter-test-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/counters.json');
    final store = CounterData(file);
    store.importData({
      'version': 2,
      'appName': '1counter',
      'settings': {'theme_mode': 'dark', 'haptic_enabled': 0},
      'categories': [
        {'id': 'cat1', 'name': '日常', 'color': 0xff9848b2, 'sort_order': 0},
      ],
      'counters': [
        {
          'id': 'counter1',
          'name': '练习',
          'category_id': 'cat1',
          'created_at': '2026-11-20T10:00:00.000',
          'sort_order': 0,
          'show_total': 1,
          'show_on_dashboard': 0,
          'archived': 0,
        },
      ],
      'logs': [
        {
          'id': 'today-add',
          'counter_id': 'counter1',
          'counter_name_snapshot': '练习',
          'timestamp': '2026-11-21T10:15:00.000',
          'date_string': '2026-11-21',
          'delta': 6,
          'action_type': 'increment',
        },
        {
          'id': 'today-reset',
          'counter_id': 'counter1',
          'counter_name_snapshot': '练习',
          'timestamp': '2026-11-21T10:30:00.000',
          'date_string': '2026-11-21',
          'delta': -6,
          'action_type': 'reset',
        },
        {
          'id': 'prior-add',
          'counter_id': 'counter1',
          'counter_name_snapshot': '练习',
          'timestamp': '2026-11-20T11:00:00.000',
          'date_string': '2026-11-20',
          'delta': 3,
          'action_type': 'increment',
        },
      ],
    });
    final pending = store.save();
    store.counters.single.archived = true;
    await Future.wait([pending, store.save()]);

    final reopened = CounterData(file);
    await reopened.load();
    final counter = reopened.counters.single;
    expect(reopened.theme, 2);
    expect(reopened.haptics, false);
    expect(reopened.categoryInfo['日常']?.id, 'cat1');
    expect(reopened.categoryInfo['日常']?.color, 0xff9848b2);
    expect(counter.category, '日常');
    expect(counter.showHome, false);
    expect(counter.totalAsPrimary, false);
    expect(counter.archived, true);
    expect(counter.on(DateTime(2026, 11, 21)), 0);
    expect(counter.total, 3);
    expect(counter.events.map((event) => event.id), [
      'prior-add',
      'today-add',
      'today-reset',
    ]);
    expect(counter.events.last.kind, 'reset');
  });

  test(
    'merges a desktop count into the live counter during a queued app save',
    () async {
      final file = File('unused.json');
      final seed = CounterData(file);
      final day = DateTime(2026, 11, 21, 10);
      seed.counters.add(Counter(id: 'water', name: '喝水', created: day));
      final disk = TestCounterPersistence(jsonEncode(seed.backup()));
      final data = CounterData(file, persistence: disk);
      await data.load();
      final openCounter = data.counters.single;
      final event = CountEvent(
        day.add(const Duration(minutes: 1)),
        1,
        id: 'widget-add',
      );
      disk.widgetEvent = {...event.toBackup(openCounter), 'widget_revision': 1};

      openCounter.events.add(CountEvent(day, -1, id: 'app-subtract'));
      await Future.wait([data.save(), data.save()]);
      expect(identical(openCounter, data.counters.single), isTrue);
      expect(openCounter.events.map((event) => event.id), [
        'app-subtract',
        'widget-add',
      ]);
      expect(openCounter.on(day), 0);
      expect(await data.refreshWidgetChanges(), isFalse);

      data.replaceWith(seed);
      await data.save();
      expect(disk.didReplace, isTrue);
      expect(data.counters.single.events, isEmpty);
      expect((data.backup()['logs'] as List), isEmpty);
    },
  );
}

class TestCounterPersistence implements CounterPersistence {
  TestCounterPersistence(this.content);

  String content;
  bool didReplace = false;
  Map<String, Object?>? widgetEvent;

  @override
  Future<String?> read() async => content;

  @override
  Future<String> write(String content, int widgetRevision, bool replace) async {
    final next = jsonDecode(content) as Map<String, dynamic>;
    final event = widgetEvent;
    final events = next['logs'] as List;
    if (!replace &&
        event != null &&
        widgetRevision < 1 &&
        !events.any((e) => (e as Map)['id'] == event['id'])) {
      events.add(event);
    }
    next['widget_revision'] = 1;
    didReplace = replace;
    return this.content = jsonEncode(next);
  }
}
