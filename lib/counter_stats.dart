part of 'main.dart';

class CounterStats extends StatefulWidget {
  const CounterStats(this.data, {required this.onCounter, super.key});
  final CounterData data;
  final ValueChanged<Counter> onCounter;

  @override
  State<CounterStats> createState() => _CounterStatsState();
}

class _CounterStatsState extends State<CounterStats> {
  int period = 0;
  int mode = 0;
  DateTime anchor = dayOf(DateTime.now());
  String counterId = '';
  String category = '';
  static const uncategorized = '\u0000';
  bool pieByCounter = false;

  (DateTime, DateTime) get range => switch (period) {
    0 => (anchor, DateTime(anchor.year, anchor.month, anchor.day + 1)),
    1 => (
      DateTime(anchor.year, anchor.month, anchor.day - anchor.weekday + 1),
      DateTime(anchor.year, anchor.month, anchor.day - anchor.weekday + 8),
    ),
    _ => (
      DateTime(anchor.year, anchor.month),
      DateTime(anchor.year, anchor.month + 1),
    ),
  };

  void go(int step) {
    setState(() {
      anchor = period == 2
          ? DateTime(anchor.year, anchor.month + step)
          : DateTime(
              anchor.year,
              anchor.month,
              anchor.day + step * (period == 1 ? 7 : 1),
            );
    });
  }

  @override
  Widget build(BuildContext context) {
    WidgetCounterChanges.watch(context);
    final data = widget.data;
    final palette = Theme.of(context).colorScheme;
    final active = data.counters.where((c) => !c.archived).toList();
    if (counterId.isNotEmpty && !active.any((c) => c.id == counterId)) {
      counterId = '';
    }
    if (category.isNotEmpty &&
        category != uncategorized &&
        !data.categories.contains(category)) {
      category = '';
    }
    final selected = active
        .where(
          (c) =>
              (counterId.isEmpty || c.id == counterId) &&
              (category.isEmpty || category == (c.category ?? uncategorized)),
        )
        .toList();
    final (start, end) = range;
    final totals = <Counter, int>{
      for (final c in selected) c: c.between(start, end),
    };
    final net = totals.values.fold(0, (a, b) => a + b);
    final grouped = <String, int>{};
    for (final item in totals.entries) {
      final group = item.key.category ?? '未分类';
      grouped.update(
        group,
        (value) => value + item.value,
        ifAbsent: () => item.value,
      );
    }
    final title = switch (period) {
      0 => dayKey(start),
      1 =>
        '${dayKey(start)} 至 ${dayKey(DateTime(end.year, end.month, end.day - 1))}',
      _ => '${start.year}-${twoDigits(start.month)}',
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      children: [
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('日')),
            ButtonSegment(value: 1, label: Text('周')),
            ButtonSegment(value: 2, label: Text('月')),
          ],
          selected: {period},
          onSelectionChanged: (values) =>
              setState(() => period = values.single),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: filter('计数器', counterId, [
                ('', '全部计数器'),
                for (final c in active) (c.id, c.displayName),
              ], (value) => setState(() => counterId = value)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: filter('分类', category, [
                ('', '全部分类'),
                if (active.any((c) => c.category == null))
                  (uncategorized, '未分类'),
                for (final c in data.categories) (c, c),
              ], (value) => setState(() => category = value)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 2,
          children: [
            for (final (index, label) in ['对比', '趋势', '占比', '热力', '关系'].indexed)
              FilterChip(
                label: Text(label),
                backgroundColor: palette.surfaceContainer,
                selectedColor: palette.surfaceContainer,
                side: BorderSide(color: palette.outlineVariant),
                visualDensity: VisualDensity.compact,
                selected: mode == index,
                onSelected: (_) => setState(() => mode = index),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            IconButton(
              tooltip: '上一段时间',
              onPressed: () => go(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: TextButton(
                onPressed: () => setState(() => anchor = dayOf(DateTime.now())),
                child: Text(
                  title,
                  style: TextStyle(
                    color: palette.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: '下一段时间',
              onPressed: () => go(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('合计', style: TextStyle(fontWeight: FontWeight.w600)),
            Text(
              '$net',
              style: TextStyle(
                fontSize: 24,
                color: palette.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        chart(context, selected, totals, grouped, start, end),
        const SizedBox(height: 16),
        const Divider(),
        const SizedBox(height: 8),
        const Text('明细列表', style: TextStyle(fontWeight: FontWeight.w700)),
        const Text('各计数器', style: TextStyle(fontWeight: FontWeight.w700)),
        for (final item in totals.entries)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(item.key.displayName),
            trailing: Text('${item.value}'),
            onTap: () => widget.onCounter(item.key),
          ),
      ],
    );
  }

  Widget filter(
    String label,
    String value,
    List<(String, String)> items,
    ValueChanged<String> onChange,
  ) {
    return DropdownButtonFormField<String>(
      key: ValueKey('$label/$value'),
      initialValue: value,
      isExpanded: true,
      isDense: true,
      decoration: InputDecoration(
        labelText: label,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      items: [
        for (final (id, title) in items)
          DropdownMenuItem(
            value: id,
            child: Text(title, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (id) => onChange(id!),
    );
  }

  Widget chart(
    BuildContext context,
    List<Counter> counters,
    Map<Counter, int> totals,
    Map<String, int> grouped,
    DateTime start,
    DateTime end,
  ) {
    final palette = Theme.of(context).colorScheme;
    final color = palette.primary;
    final hasData = totals.values.any((value) => value != 0);
    final dates = [
      for (
        var date = start;
        date.isBefore(end);
        date = DateTime(date.year, date.month, date.day + 1)
      )
        date,
    ];
    final map = <Counter, Map<String, int>>{
      for (final c in counters) c: c.daily,
    };
    List<int> combined(List<DateTime> dates) => [
      for (final day in dates)
        map.values.fold(0, (value, daily) => value + (daily[dayKey(day)] ?? 0)),
    ];
    final labels = dates.map(shortDay).toList();
    switch (mode) {
      case 0:
        if (!hasData) return empty();
        return HorizontalBarGrid(totals: totals);
      case 1:
        if (period == 0) {
          final hours = List.generate(24, (hour) {
            final hourStart = DateTime(
              start.year,
              start.month,
              start.day,
              hour,
            );
            final hourEnd = DateTime(
              start.year,
              start.month,
              start.day,
              hour + 1,
            );
            return counters.fold(
              0,
              (value, c) => value + c.between(hourStart, hourEnd),
            );
          });
          if (hours.every((value) => value == 0)) return empty();
          return LinePlot(
            series: [(color, hours)],
            labels: List.generate(24, (i) => '${twoDigits(i)}:00'),
            height: 210,
          );
        }
        final series = [(color, combined(dates))];
        if (series.first.$2.every((value) => value == 0)) return empty();
        return LinePlot(series: series, labels: labels, height: 210);
      case 2:
        final slices = pieByCounter
            ? [
                for (final e in totals.entries)
                  (
                    e.key.displayName,
                    e.value,
                    Color(widget.data.effectiveColor(e.key)),
                  ),
              ]
            : [
                for (final (i, e) in grouped.entries.indexed)
                  (
                    e.key,
                    e.value,
                    Colors.primaries[(i + 5) % Colors.primaries.length],
                  ),
              ];
        final positive = slices.where((item) => item.$2 > 0).toList();
        final sum = positive.fold(0, (value, e) => value + e.$2);
        return Column(
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('分类')),
                ButtonSegment(value: true, label: Text('计数器')),
              ],
              selected: {pieByCounter},
              onSelectionChanged: (values) =>
                  setState(() => pieByCounter = values.single),
            ),
            if (sum == 0)
              empty()
            else ...[
              Padding(
                padding: const EdgeInsets.all(12),
                child: CustomPaint(
                  painter: _Donut([
                    for (final e in positive) (e.$3, e.$2 / sum),
                  ]),
                  size: const Size.square(132),
                ),
              ),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  for (final (name, value, hue) in positive)
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '● ',
                            style: TextStyle(color: hue),
                          ),
                          TextSpan(
                            text:
                                '$name ${(value / sum * 100).toStringAsFixed(0)}%',
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ],
        );
      case 3:
        final month = DateTime(anchor.year, anchor.month);
        final next = DateTime(month.year, month.month + 1);
        final monthDates = List.generate(
          DateTime(next.year, next.month, 0).day,
          (i) => DateTime(month.year, month.month, i + 1),
        );
        final values = combined(monthDates);
        return values.every((value) => value == 0)
            ? empty('本月暂无计数', 155)
            : MonthGrid(
                month: month,
                values: {
                  for (var i = 0; i < values.length; i++)
                    dayKey(monthDates[i]): values[i],
                },
                color: color,
                onChange: (n) => setState(
                  () => anchor = DateTime(month.year, month.month + n),
                ),
              );
      default:
        final points = [
          for (final date in dates)
            (
              map.values.fold(
                0,
                (total, values) => total + (values[dayKey(date)] ?? 0),
              ),
              map.values
                  .where((values) => (values[dayKey(date)] ?? 0) != 0)
                  .length,
            ),
        ];
        var running = 0;
        final cumulative = combined(dates)
            .map((value) => running += value)
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('X: 日总计数  Y: 活跃计数器数', style: TextStyle(fontSize: 11)),
            SizedBox(
              height: 190,
              width: double.infinity,
              child: CustomPaint(
                painter: _Scatter(points, color, palette.outlineVariant),
              ),
            ),
            const SizedBox(height: 16),
            const Text('累计趋势', style: TextStyle(fontWeight: FontWeight.w600)),
            if (cumulative.every((value) => value == 0))
              empty('暂无数据', 150)
            else
              LinePlot(
                series: [(color, cumulative)],
                labels: labels,
                height: 160,
              ),
          ],
        );
    }
  }

  Widget empty([String text = '暂无数据', double height = 210]) => SizedBox(
    height: height,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.insert_chart_outlined, size: 36, color: Colors.grey),
          const SizedBox(height: 8),
          Text(text),
        ],
      ),
    ),
  );
}

class HorizontalBarGrid extends StatelessWidget {
  const HorizontalBarGrid({required this.totals, super.key});
  final Map<Counter, int> totals;

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).colorScheme;
    final max = totals.values.fold(1, (a, b) => math.max(a, b.abs()));
    final negative = totals.values.any((value) => value < 0);
    const chartHeight = 166.0;
    final bars = totals.entries.toList();
    return LayoutBuilder(
      builder: (context, bounds) {
        final itemWidth =
            (bounds.maxWidth - 24) / math.max(1, math.min(bars.length, 6));
        return Row(
          children: [
            SizedBox(
              width: 24,
              height: chartHeight + 24,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('$max', style: const TextStyle(fontSize: 10)),
                  Text(
                    '${negative ? -max : 0}',
                    style: const TextStyle(fontSize: 10),
                  ),
                  const SizedBox(height: 4),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final entry in bars)
                      Semantics(
                        label: '${entry.key.displayName} ${entry.value}',
                        child: SizedBox(
                          width: itemWidth,
                          child: Column(
                            children: [
                              SizedBox(
                                height: chartHeight,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    for (final align in [
                                      Alignment.topCenter,
                                      Alignment.center,
                                      Alignment.bottomCenter,
                                    ])
                                      Align(
                                        alignment: align,
                                        child: Divider(
                                          height: 1,
                                          color: palette.outlineVariant,
                                        ),
                                      ),
                                    if (entry.value != 0)
                                      Positioned(
                                        bottom: negative
                                            ? chartHeight / 2 -
                                                  (entry.value < 0
                                                      ? chartHeight /
                                                            2 *
                                                            entry.value.abs() /
                                                            max
                                                      : 0)
                                            : 0,
                                        child: Tooltip(
                                          message:
                                              '${entry.key.displayName} · ${entry.value}',
                                          child: Container(
                                            width: math.min(itemWidth - 4, 16),
                                            height:
                                                chartHeight *
                                                entry.value.abs() /
                                                max /
                                                (negative ? 2 : 1),
                                            decoration: BoxDecoration(
                                              color: palette.primary,
                                              borderRadius:
                                                  const BorderRadius.vertical(
                                                    top: Radius.circular(4),
                                                  ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(4),
                                child: Text(
                                  entry.key.displayName,
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Donut extends CustomPainter {
  _Donut(this.parts);
  final List<(Color, double)> parts;

  @override
  void paint(Canvas canvas, Size size) {
    var angle = -math.pi / 2;
    final rect = (Offset.zero & size).deflate(11);
    for (final (color, fraction) in parts) {
      final sweep = fraction * math.pi * 2;
      canvas.drawArc(
        rect,
        angle,
        sweep,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 22,
      );
      angle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _Donut oldDelegate) => true;
}

class _Scatter extends CustomPainter {
  _Scatter(this.points, this.color, this.grid);
  final List<(int, int)> points;
  final Color color;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    final minX = points.fold(0, (value, p) => math.min(value, p.$1));
    final maxX = points.fold(0, (value, p) => math.max(value, p.$1));
    final maxY = points.fold(1, (value, p) => math.max(value, p.$2));
    final area = Rect.fromLTRB(18, 8, size.width - 10, size.height - 14);
    for (var i = 0; i <= 4; i++) {
      final x = area.left + area.width * i / 4;
      final y = area.top + area.height * i / 4;
      canvas.drawLine(
        Offset(x, area.top),
        Offset(x, area.bottom),
        Paint()..color = grid,
      );
      canvas.drawLine(
        Offset(area.left, y),
        Offset(area.right, y),
        Paint()..color = grid,
      );
    }
    for (final (x, y) in points) {
      final dx = area.left + (x - minX) * area.width / math.max(1, maxX - minX);
      final dy = area.bottom - y * area.height / maxY;
      canvas.drawCircle(
        Offset(dx, dy),
        5,
        Paint()..color = color.withValues(alpha: .75),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Scatter oldDelegate) => true;
}
