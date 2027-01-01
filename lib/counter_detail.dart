part of 'main.dart';

class CounterDetail extends StatefulWidget {
  const CounterDetail(this.data, this.counter, this.save, {super.key});
  final CounterData data;
  final Counter counter;
  final VoidCallback save;

  @override
  State<CounterDetail> createState() => _CounterDetailState();
}

class _CounterDetailState extends State<CounterDetail> {
  Counter get counter => widget.counter;
  Color get color => Color(widget.data.effectiveColor(counter));

  void adjust(int delta, {String? kind}) {
    recordChange(widget.data, counter, delta, kind: kind);
    setState(() {});
    widget.save();
  }

  Future<void> edit() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CounterEditor(widget.data, widget.save, counter: counter),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> customAmount() async {
    var sign = 1;
    var text = '';
    final delta = await showDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('自定义数量'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: '数量',
                  hintText: '正整数',
                ),
                onChanged: (value) => refresh(() => text = value),
              ),
              const SizedBox(height: 16),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 1, label: Text('增加')),
                  ButtonSegment(value: -1, label: Text('减少')),
                ],
                selected: {sign},
                onSelectionChanged: (values) =>
                    refresh(() => sign = values.single),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: (int.tryParse(text) ?? 0) > 0
                  ? () => Navigator.pop(context, int.parse(text) * sign)
                  : null,
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    );
    if (delta != null && mounted) adjust(delta);
  }

  Future<void> reset() async {
    final count = counter.on(DateTime.now());
    if (await confirm(
          context,
          '清零今日计数',
          '当前今日计数为 $count。\n\n不会删除历史日志，将新增一条 reset 修正日志，仅影响今日计数。',
          label: '清零',
        ) &&
        mounted) {
      adjust(-counter.on(DateTime.now()), kind: 'reset');
    }
  }

  @override
  Widget build(BuildContext context) {
    WidgetCounterChanges.watch(context);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: counterBar(
          context,
          counter.displayName,
          actions: [
            IconButton(
              onPressed: edit,
              tooltip: '编辑',
              icon: const Icon(Icons.edit_outlined),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: '操作'),
              Tab(text: '数据'),
              Tab(text: '日志'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            operations(context),
            CounterHistory(counter, widget.data),
            logs(context),
          ],
        ),
      ),
    );
  }

  Widget operations(BuildContext context) {
    final now = DateTime.now();
    final today = dayOf(now);
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final week = DateTime(
      today.year,
      today.month,
      today.day - today.weekday + 1,
    );
    final month = DateTime(today.year, today.month);
    final count = counter.on(today);
    final goal = counter.goal;
    final totalAsPrimary = counter.totalAsPrimary;
    final primaryCount = totalAsPrimary ? counter.total : count;
    final primaryLabel = totalAsPrimary ? '总计数' : '今日计数';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Center(
          child: Semantics(
            hint: totalAsPrimary ? '切换为今日计数' : '切换为总计数',
            child: TextButton(
              onPressed: () {
                setState(
                  () => counter.totalAsPrimary = !counter.totalAsPrimary,
                );
                widget.save();
              },
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onSurface,
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$primaryCount',
                      style: TextStyle(
                        fontSize: 44,
                        height: 1.04,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(child: Text(primaryLabel)),
                      const SizedBox(width: 4),
                      const Icon(Icons.swap_horiz, size: 16),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (counter.showTotal)
          Text(
            totalAsPrimary ? '今日 $count' : '总计 ${counter.total}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12),
          ),
        if (goal != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: Column(
              children: [
                Text('今日目标 $count / $goal'),
                const SizedBox(height: 4),
                LinearProgressIndicator(
                  value: (count / goal).clamp(0.0, 1.0),
                  color: color,
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              for (final (label, start) in [('本周', week), ('本月', month)])
                Expanded(
                  child: Column(
                    children: [
                      Text(label, style: const TextStyle(fontSize: 11)),
                      Text(
                        '${counter.between(start, tomorrow)}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(child: stepButton(-1)),
            const SizedBox(width: 16),
            Expanded(child: stepButton(1)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final value in [5, 10, 20])
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: value == 20 ? 0 : 8),
                  child: FilledButton(
                    onPressed: () => adjust(value),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      foregroundColor: color,
                      backgroundColor: color.withValues(alpha: .13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      '+$value',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: const Icon(Icons.tune, size: 18),
          onPressed: customAmount,
          label: const Text('自定义数量'),
        ),
        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: count == 0 ? null : reset,
          icon: const Icon(Icons.restart_alt, size: 18),
          label: const Text('清零今日计数'),
        ),
      ],
    );
  }

  Widget stepButton(int delta) {
    const red = Color(0xffca1515);
    final positive = delta > 0;
    final label = positive ? '+1' : '-1';
    return Material(
      color: positive ? color : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: positive
            ? BorderSide.none
            : BorderSide(color: red.withValues(alpha: .5)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => adjust(delta),
        child: SizedBox(
          height: 88,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                positive ? Icons.add : Icons.remove,
                size: 32,
                color: positive ? Colors.white : red,
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: positive ? Colors.white : red,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget logs(BuildContext context) {
    final groups = <String, List<CountEvent>>{};
    for (final event in counter.events.reversed) {
      groups.putIfAbsent(event.date, () => []).add(event);
    }
    if (groups.isEmpty) return const Center(child: Text('还没有日志'));
    final now = DateTime.now();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 24),
      children: [
        for (final entry in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: sectionTitle(
              context,
              entry.key == dayKey(now) ? '今天' : entry.key,
            ),
          ),
          for (final event in entry.value)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.kind == 'reset'
                        ? '清零 ${signed(event.delta)}'
                        : event.delta > 0
                        ? '增加 ${signed(event.delta)}'
                        : '减少 ${event.delta}',
                  ),
                  Text(
                    '${twoDigits(event.when.hour)}:${twoDigits(event.when.minute)}',
                    style: const TextStyle(fontSize: 11),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

String twoDigits(int value) => value.toString().padLeft(2, '0');
String signed(int value) => value > 0 ? '+$value' : '$value';
String shortDay(DateTime date) =>
    '${date.month}/${date.day}(${'一二三四五六日'[date.weekday - 1]})';

class CounterHistory extends StatefulWidget {
  const CounterHistory(this.counter, this.data, {super.key});
  final Counter counter;
  final CounterData data;

  @override
  State<CounterHistory> createState() => _CounterHistoryState();
}

class _CounterHistoryState extends State<CounterHistory> {
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final counter = widget.counter;
    final daily = counter.daily;
    final color = Color(widget.data.effectiveColor(counter));
    final dates = List.generate(
      30,
      (i) => DateTime(now.year, now.month, now.day - 29 + i),
    );
    final values = dates.map((date) => daily[dayKey(date)] ?? 0).toList();
    final labels = dates.map(shortDay).toList();
    var running = counter.events
        .where((e) => e.when.isBefore(dates.first))
        .fold(0, (value, e) => value + e.delta);
    final cumulative = values.map((value) => running += value).toList();
    final recorded = dates
        .where((date) => daily.containsKey(dayKey(date)))
        .toList();
    final peak = recorded.isEmpty
        ? '—'
        : recorded.reduce(
            (a, b) => daily[dayKey(a)]! > daily[dayKey(b)]! ? a : b,
          );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        const Text('最近 30 天趋势', style: TextStyle(fontWeight: FontWeight.w700)),
        LinePlot(series: [(color, values)], labels: labels, height: 160),
        const SizedBox(height: 12),
        Text(
          '最近 30 天合计 ${values.fold(0, (a, b) => a + b)} · 最高 ${peak is DateTime ? '${shortDay(peak)}（${daily[dayKey(peak)]}）' : peak} · 有记录 ${recorded.length} 天',
          style: const TextStyle(fontSize: 11),
        ),
        const SizedBox(height: 18),
        const Text('累计趋势', style: TextStyle(fontWeight: FontWeight.w700)),
        LinePlot(series: [(color, cumulative)], labels: labels, height: 145),
        const SizedBox(height: 22),
        const Text('日历视图', style: TextStyle(fontWeight: FontWeight.w700)),
        MonthGrid(
          month: month,
          values: daily,
          color: color,
          onChange: (direction) => setState(
            () => month = DateTime(month.year, month.month + direction),
          ),
        ),
      ],
    );
  }
}

class LinePlot extends StatelessWidget {
  const LinePlot({
    required this.series,
    required this.labels,
    this.height = 154,
    super.key,
  });
  final List<(Color, List<int>)> series;
  final List<String> labels;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final values = series.expand((item) => item.$2);
    final min = values.fold(0, math.min);
    final max = values.fold(0, math.max);
    final step = math.max(1, ((labels.length - 1) / 5).ceil());
    final ticks = <int>[
      for (var i = 0; i < labels.length; i += step) i,
      if (labels.length > 1 && (labels.length - 1) % step != 0)
        labels.length - 1,
    ];
    return Semantics(
      label: '趋势图，最小值 $min，最大值 $max',
      child: GestureDetector(
        onTapUp: (event) {
          if (labels.isEmpty) return;
          final width = context.size!.width;
          final index =
              ((event.localPosition.dx - 27) /
                      (width - 35) *
                      (labels.length - 1))
                  .round()
                  .clamp(0, labels.length - 1);
          showMessage(
            context,
            '${labels[index]} · ${series.map((s) => s.$2[index]).join(' / ')}',
          );
        },
        child: SizedBox(
          height: height,
          child: Column(
            children: [
              Expanded(
                child: Row(
                  children: [
                    SizedBox(
                      width: 27,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${max == min ? min + 1 : max}',
                            style: const TextStyle(fontSize: 10),
                          ),
                          Text('$min', style: const TextStyle(fontSize: 10)),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 9, 4, 7),
                        child: CustomPaint(
                          painter: _Lines(
                            series,
                            min,
                            max,
                            scheme.outlineVariant,
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (ticks.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final i in ticks)
                        Text(labels[i], style: const TextStyle(fontSize: 10)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Lines extends CustomPainter {
  _Lines(this.series, this.min, this.max, this.grid);
  final List<(Color, List<int>)> series;
  final int min;
  final int max;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    final span = math.max(1, max - min);
    final axis = size.height * (1 - (0 - min) / span);
    canvas.drawLine(
      Offset(0, axis),
      Offset(size.width, axis),
      Paint()..color = grid,
    );
    for (final (color, values) in series) {
      if (values.isEmpty) continue;
      final path = Path();
      for (var i = 0; i < values.length; i++) {
        final x = size.width * i / math.max(1, values.length - 1);
        final y = size.height * (1 - (values[i] - min) / span);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      if (values.length == 1) {
        canvas.drawCircle(
          Offset(0, size.height * (1 - (values.single - min) / span)),
          3,
          Paint()..color = color,
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Lines oldDelegate) => true;
}

class MonthGrid extends StatelessWidget {
  const MonthGrid({
    required this.month,
    required this.values,
    required this.color,
    required this.onChange,
    super.key,
  });
  final DateTime month;
  final Map<String, int> values;
  final Color color;
  final ValueChanged<int> onChange;

  @override
  Widget build(BuildContext context) {
    final start = DateTime(month.year, month.month);
    final empty = start.weekday - 1;
    final days = DateTime(month.year, month.month + 1, 0).day;
    final limit = values.values.fold(
      1,
      (largest, value) => math.max(largest, value.abs()),
    );
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              tooltip: '上个月',
              onPressed: () => onChange(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Text(
              '${month.year}年 ${month.month}月',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            IconButton(
              tooltip: '下个月',
              onPressed: () => onChange(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Row(
          children: [
            for (final label in '一二三四五六日'.split(''))
              Expanded(
                child: Center(
                  child: Text(label, style: const TextStyle(fontSize: 11)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (var row = 0; row < (empty + days + 6) ~/ 7; row++)
          Row(
            children: [
              for (var column = 0; column < 7; column++)
                Expanded(
                  child: cell(
                    context,
                    row * 7 + column + 1 - empty,
                    days,
                    limit,
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget cell(BuildContext context, int day, int days, int limit) {
    if (day < 1 || day > days) return const SizedBox(height: 49);
    final value = values[dayKey(DateTime(month.year, month.month, day))];
    final palette = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(2),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: value == null
            ? null
            : () => showMessage(context, '${month.month}月$day日 · $value'),
        child: Container(
          height: 45,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            color: value == null || value == 0
                ? null
                : color.withValues(alpha: .16 + .25 * value.abs() / limit),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '$day',
                style: TextStyle(
                  fontSize: 11,
                  color: value == null
                      ? palette.onSurfaceVariant
                      : palette.onSurface,
                ),
              ),
              if (value != null && value != 0)
                Text(
                  '$value',
                  style: TextStyle(fontSize: 10, color: palette.onSurface),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
