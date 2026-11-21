import 'dart:convert';
import 'dart:io';
import 'dart:math';

String newId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

DateTime dayOf(DateTime date) => DateTime(date.year, date.month, date.day);

String dayKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class CountEvent {
  CountEvent(
    this.when,
    this.delta, {
    String? id,
    String? kind,
    String? date,
    this.counterName,
    this.note,
    this.created,
  }) : id = id ?? newId(),
       date = date ?? dayKey(when),
       kind = kind ?? (delta < 0 ? 'decrement' : 'increment');

  final String id;
  final DateTime when;
  final String date;
  final int delta;
  final String kind;
  final String? counterName;
  final String? note;
  final String? created;

  Map<String, Object?> toBackup(Counter counter) => {
    'id': id,
    'counter_id': counter.id,
    'counter_name_snapshot': counterName ?? counter.name,
    'delta': delta,
    'action_type': kind,
    'timestamp': when.toIso8601String(),
    'date_string': date,
    'note': note,
    'created_at': created ?? when.toIso8601String(),
  };

  factory CountEvent.fromBackup(Map<String, dynamic> json) => CountEvent(
    DateTime.parse(json['timestamp'] as String).toLocal(),
    json['delta'] as int,
    id: json['id'] as String?,
    kind: json['action_type'] as String?,
    date: json['date_string'] as String?,
    counterName: json['counter_name_snapshot'] as String?,
    note: json['note'] as String?,
    created: json['created_at'] as String?,
  );
}

class Counter {
  Counter({
    required this.id,
    required this.name,
    required this.created,
    DateTime? updated,
    this.category,
    this.goal,
    this.color = 0xff0b63f6,
    this.showTotal = true,
    this.totalAsPrimary = false,
    this.showHome = true,
    this.archived = false,
    this.dailyReset = true,
    List<CountEvent>? events,
  }) : updated = updated ?? created,
       events = events ?? [];

  final String id;
  final DateTime created;
  DateTime updated;
  String name;
  String? category;
  int? goal;
  int color;
  bool showTotal;
  bool totalAsPrimary;
  bool showHome;
  bool archived;
  final bool dailyReset;
  final List<CountEvent> events;

  int get total => events.fold(0, (value, event) => value + event.delta);

  int between(DateTime start, DateTime end) {
    if (start == dayOf(start) && end == dayOf(end)) {
      final first = dayKey(start);
      final last = dayKey(end);
      return events.fold(
        0,
        (value, event) =>
            event.date.compareTo(first) >= 0 && event.date.compareTo(last) < 0
            ? value + event.delta
            : value,
      );
    }
    return events.fold(
      0,
      (value, event) => !event.when.isBefore(start) && event.when.isBefore(end)
          ? value + event.delta
          : value,
    );
  }

  int on(DateTime day) =>
      between(dayOf(day), DateTime(day.year, day.month, day.day + 1));

  Map<String, int> get daily {
    final result = <String, int>{};
    for (final event in events) {
      result.update(
        event.date,
        (v) => v + event.delta,
        ifAbsent: () => event.delta,
      );
    }
    return result;
  }

  Map<String, Object?> toBackup(
    Map<String, CategoryInfo> categories,
    int index,
  ) => {
    'id': id,
    'name': name,
    'category_id': categories[category]?.id,
    'color': color,
    'target_value': goal,
    'created_at': created.toIso8601String(),
    'updated_at': updated.toIso8601String(),
    'archived': archived ? 1 : 0,
    'daily_reset_enabled': dailyReset ? 1 : 0,
    'show_total': showTotal ? 1 : 0,
    'total_as_primary': totalAsPrimary ? 1 : 0,
    'show_on_dashboard': showHome ? 1 : 0,
    'sort_order': index,
  };

  factory Counter.fromBackup(
    Map<String, dynamic> json,
    Map<String, String> categoryNames,
    List<CountEvent> events,
  ) {
    final target = json['target_value'] as int?;
    return Counter(
      id: json['id'] as String,
      name: json['name'] as String,
      created: DateTime.parse(json['created_at'] as String).toLocal(),
      updated: DateTime.tryParse(json['updated_at'] as String? ?? '')
          ?.toLocal(),
      category: categoryNames[json['category_id']],
      goal: target != null && target > 0 ? target : null,
      color: json['color'] as int? ?? 0xff0b63f6,
      showTotal: json['show_total'] != 0,
      totalAsPrimary: json['total_as_primary'] == 1,
      showHome: json['show_on_dashboard'] != 0,
      archived: json['archived'] == 1,
      dailyReset: json['daily_reset_enabled'] != 0,
      events: events,
    );
  }
}

class CategoryInfo {
  CategoryInfo({String? id, this.color = 0xff0b63f6, String? created})
    : id = id ?? newId(),
      created = created ?? DateTime.now().toIso8601String();

  final String id;
  int color;
  final String created;
}

class CounterData {
  CounterData(this.file);

  final File file;
  List<Counter> counters = [];
  List<String> categories = [];
  Map<String, CategoryInfo> categoryInfo = {};
  int theme = 0;
  int sort = 0;
  bool haptics = true;
  Future<void> _pendingWrite = Future.value();

  Future<void> load() async {
    if (await file.exists()) {
      final body =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      importData(body);
      sort = (body['sort'] as int? ?? 0).clamp(0, 5);
    }
  }

  Map<String, Object?> backup() {
    final now = DateTime.now().toIso8601String();
    for (final name in categories) {
      categoryInfo.putIfAbsent(name, CategoryInfo.new);
    }
    final logs = [
      for (final counter in counters)
        for (final event in counter.events) (counter, event),
    ]..sort((a, b) => a.$2.when.compareTo(b.$2.when));
    return {
      'version': 2,
      'appName': '1counter',
      'exportedAt': now,
      'counters': [
        for (final (index, counter) in counters.indexed)
          counter.toBackup(categoryInfo, index),
      ],
      'logs': [for (final (counter, event) in logs) event.toBackup(counter)],
      'categories': [
        for (final (index, name) in categories.indexed)
          {
            'id': categoryInfo[name]!.id,
            'name': name,
            'color': categoryInfo[name]!.color,
            'sort_order': index,
            'created_at': categoryInfo[name]!.created,
          },
      ],
      'settings': {
        'id': 1,
        'theme_mode': ['system', 'light', 'dark'][theme],
        'theme_seed_color': 0xff0b63f6,
        'default_counter_color': 0xff0b63f6,
        'haptic_enabled': haptics ? 1 : 0,
        'backup_version': 1,
        'first_day_of_week': 1,
        'beta_notice_acknowledged': 1,
        'created_at': now,
        'updated_at': now,
      },
      'appVersion': '1.0.2',
      'buildNumber': '7002',
      'developer': '@leo的课桌',
      'appWebsite': 'leosdesk.cn',
    };
  }

  void importData(Map<String, dynamic> json) {
    if (json['appName'] != '1counter' || json['version'] != 2) {
      throw const FormatException('无法识别此备份格式');
    }
    List<Map<String, dynamic>> table(String key) =>
        (json[key] as List<dynamic>).cast<Map<String, dynamic>>();
    int order(Map<String, dynamic> a, Map<String, dynamic> b) =>
        (a['sort_order'] as int? ?? 0).compareTo(b['sort_order'] as int? ?? 0);
    final categoryRows = table('categories').toList()..sort(order);
    final categoryNames = {
      for (final row in categoryRows)
        row['id'] as String: row['name'] as String,
    };
    final logs = <String, List<CountEvent>>{};
    for (final row in table('logs')) {
      (logs[row['counter_id'] as String] ??= []).add(
        CountEvent.fromBackup(row),
      );
    }
    for (final events in logs.values) {
      events.sort((a, b) => a.when.compareTo(b.when));
    }
    final readCounters = [
      for (final row in table('counters').toList()..sort(order))
        Counter.fromBackup(row, categoryNames, logs[row['id']] ?? []),
    ];
    if (readCounters.any((counter) => counter.name.trim().isEmpty) ||
        readCounters.map((counter) => counter.id).toSet().length !=
            readCounters.length) {
      throw const FormatException('备份中的计数器无效');
    }
    final settings = json['settings'] as Map<String, dynamic>? ?? {};
    theme = switch (settings['theme_mode']) {
      'light' => 1,
      'dark' => 2,
      _ => 0,
    };
    haptics = settings['haptic_enabled'] != 0;
    categories = categoryNames.values.toSet().toList();
    categoryInfo = {
      for (final row in categoryRows)
        row['name'] as String: CategoryInfo(
          id: row['id'] as String,
          color: row['color'] as int? ?? 0xff0b63f6,
          created: row['created_at'] as String?,
        ),
    };
    counters = readCounters;
  }

  Future<void> save() {
    final content = jsonEncode({...backup(), 'sort': sort});
    final write = _pendingWrite.then((_) async {
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(content, flush: true);
      await temp.rename(file.path);
    });
    _pendingWrite = write.then<void>((_) {}, onError: (Object _) {});
    return write;
  }
}
