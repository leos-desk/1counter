import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onecounter/counter_data.dart';

void main() {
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
}
