part of 'main.dart';

Future<(String, Color)?> categoryNameDialog(
  BuildContext context,
  List<String> categories, {
  String? current,
  Color? currentColor,
}) {
  var name = current ?? '';
  var color = currentColor ?? defaultCounterColor;
  return showDialog<(String, Color)>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, refresh) {
        final clean = name.trim();
        final duplicate =
            clean == '未分类' || (clean != current && categories.contains(clean));
        return AlertDialog(
          title: Text(current == null ? '新建分类' : '编辑分类'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: current,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: '分类名称',
                  errorText: duplicate ? '这个分类已存在' : null,
                ),
                onChanged: (text) => refresh(() => name = text),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  CircleAvatar(radius: 14, backgroundColor: color),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    icon: const Icon(Icons.palette_outlined, size: 18),
                    label: const Text('选择颜色'),
                    onPressed: () async {
                      final choice = await chooseColor(context, color);
                      if (choice != null && context.mounted) {
                        refresh(() => color = choice);
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: clean.isEmpty || duplicate
                  ? null
                  : () => Navigator.pop(context, (clean, color)),
              child: const Text('保存'),
            ),
          ],
        );
      },
    ),
  );
}

class CounterEditor extends StatefulWidget {
  const CounterEditor(
    this.data,
    this.save, {
    this.counter,
    this.initialCategory,
    this.onCreated,
    super.key,
  });
  final CounterData data;
  final VoidCallback save;
  final Counter? counter;
  final String? initialCategory;
  final ValueChanged<String>? onCreated;

  @override
  State<CounterEditor> createState() => _CounterEditorState();
}

class _CounterEmojiDialog extends StatefulWidget {
  const _CounterEmojiDialog(this.initial);

  final String? initial;

  @override
  State<_CounterEmojiDialog> createState() => _CounterEmojiDialogState();
}

class _CounterEmojiDialogState extends State<_CounterEmojiDialog> {
  static const presets = <String, String>{
    '💧': '喝水',
    '📚': '阅读',
    '🏃': '跑步',
    '💪': '训练',
    '🧘': '冥想',
    '☕': '咖啡',
    '🎯': '目标',
    '⭐': '星星',
    '🎵': '音乐',
    '💊': '用药',
    '📝': '记录',
    '🌱': '成长',
  };

  final form = GlobalKey<FormState>();
  late final input = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void submit() {
    if (form.currentState!.validate()) {
      Navigator.pop(context, counterEmoji(input.text));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('选择 Emoji 图标'),
    scrollable: true,
    content: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final preset in presets.entries)
                IconButton(
                  tooltip: preset.value,
                  onPressed: () => Navigator.pop(context, preset.key),
                  icon: Text(preset.key, style: const TextStyle(fontSize: 23)),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: input,
            decoration: const InputDecoration(labelText: '输入或粘贴 Emoji'),
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => submit(),
            validator: (value) =>
                counterEmoji(value) == null ? '请输入一个 Emoji' : null,
          ),
        ],
      ),
    ),
    actions: [
      if (widget.initial != null)
        TextButton(
          onPressed: () => Navigator.pop(context, ''),
          child: const Text('移除图标'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(onPressed: submit, child: const Text('确定')),
    ],
  );
}

class _CounterEditorState extends State<CounterEditor> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.counter?.name);
  late final goal = TextEditingController(
    text: widget.counter?.goal?.toString(),
  );
  late String? emoji = widget.counter?.emoji;
  late String? category = widget.counter == null
      ? widget.initialCategory
      : widget.counter!.category;
  late Color color = Color(
    widget.counter?.color ?? defaultCounterColor.toARGB32(),
  );
  late bool followCategoryColor = widget.counter?.followCategoryColor ?? false;
  late bool showTotal = widget.counter?.showTotal ?? true;
  late bool showHome = widget.counter?.showHome ?? true;
  bool advanced = false;

  @override
  void dispose() {
    name.dispose();
    goal.dispose();
    super.dispose();
  }

  void submit() {
    if (!form.currentState!.validate()) return;
    final now = DateTime.now();
    final counter =
        widget.counter ?? Counter(id: newId(), name: '', created: now);
    counter
      ..name = name.text.trim()
      ..emoji = emoji
      ..goal = int.tryParse(goal.text.trim())
      ..category = category
      ..color = color.toARGB32()
      ..followCategoryColor = followCategoryColor
      ..showTotal = showTotal
      ..showHome = showHome
      ..updated = now;
    if (widget.counter == null) {
      widget.data.counters.add(counter);
      widget.onCreated?.call(counter.id);
    }
    widget.save();
    Navigator.pop(context);
  }

  Future<void> chooseEmoji() async {
    final selected = await showDialog<String>(
      context: context,
      builder: (_) => _CounterEmojiDialog(emoji),
    );
    if (!mounted || selected == null) return;
    setState(() => emoji = counterEmoji(selected));
  }

  Future<void> addCategory() async {
    final result = await categoryNameDialog(context, widget.data.categories);
    if (result == null || !mounted) return;
    widget.data.addCategory(result.$1, result.$2.toARGB32());
    setState(() => category = result.$1);
    widget.save();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: counterBar(
        context,
        widget.counter == null ? '新建计数器' : '编辑计数器',
        actions: [
          TextButton(onPressed: submit, child: const Text('保存')),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              TextFormField(
                controller: name,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: '名称'),
                validator: (value) => value!.trim().isEmpty ? '请输入名称' : null,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: emoji == null
                    ? const Icon(Icons.emoji_emotions_outlined)
                    : Text(emoji!, style: const TextStyle(fontSize: 24)),
                title: const Text('Emoji 图标'),
                subtitle: Text(emoji == null ? '可选' : '点按更改'),
                trailing: const Icon(Icons.chevron_right),
                onTap: chooseEmoji,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey(category),
                      initialValue: category ?? '',
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: '分类'),
                      items: [
                        const DropdownMenuItem(value: '', child: Text('未分类')),
                        for (final item in widget.data.categories)
                          DropdownMenuItem(
                            value: item,
                            child: Text(item, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (value) =>
                          setState(() => category = value == '' ? null : value),
                    ),
                  ),
                  IconButton(
                    onPressed: addCategory,
                    tooltip: '新建分类',
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: goal,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: '今日目标值（可选）'),
                validator: (value) =>
                    value!.isNotEmpty && (int.tryParse(value) ?? 0) <= 0
                    ? '请输入大于零的整数'
                    : null,
              ),
              const SizedBox(height: 16),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('跟随分类颜色'),
                subtitle: const Text('分类颜色变更时同步更新，未分类时使用自选颜色'),
                value: followCategoryColor,
                onChanged: (value) =>
                    setState(() => followCategoryColor = value),
              ),
              const Text('自选颜色', style: TextStyle(fontWeight: FontWeight.w500)),
              const SizedBox(height: 10),
              Row(
                children: [
                  CircleAvatar(radius: 18, backgroundColor: color),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.palette_outlined, size: 18),
                    label: const Text('选择颜色'),
                    onPressed: () async {
                      final selected = await chooseColor(context, color);
                      if (selected != null && mounted) {
                        setState(() => color = selected);
                      }
                    },
                  ),
                ],
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('高级', style: TextStyle(fontSize: 12)),
                trailing: Icon(
                  advanced ? Icons.expand_less : Icons.expand_more,
                ),
                onTap: () => setState(() => advanced = !advanced),
              ),
              if (advanced)
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.tag, size: 18),
                    label: const Text('输入自定义色号'),
                    onPressed: () async {
                      final selected = await enterHexColor(context, color);
                      if (selected != null && mounted) {
                        setState(() => color = selected);
                      }
                    },
                  ),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('显示总计数'),
                value: showTotal,
                onChanged: (value) => setState(() => showTotal = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('显示在首页'),
                value: showHome,
                onChanged: (value) => setState(() => showHome = value),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String hexColor(Color color) =>
    '#${(color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}';

const counterColorPresets = [
  ('蓝', Color(0xff0b63f6)),
  ('靛蓝', Color(0xff4f46e5)),
  ('紫', Color(0xff9333ea)),
  ('玫红', Color(0xffdb2777)),
  ('红', Color(0xffdc2626)),
  ('橙', Color(0xffea580c)),
  ('琥珀', Color(0xffca8a04)),
  ('黄绿', Color(0xff65a30d)),
  ('绿', Color(0xff16a34a)),
  ('青绿', Color(0xff0d9488)),
  ('青', Color(0xff0891b2)),
  ('灰蓝', Color(0xff64748b)),
];

Future<Color?> enterHexColor(BuildContext context, Color current) {
  var value = hexColor(current);
  return showDialog<Color>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, refresh) {
        final valid = RegExp(r'^#?[0-9a-fA-F]{6}$').hasMatch(value.trim());
        return AlertDialog(
          title: const Text('输入自定义色号'),
          content: TextFormField(
            initialValue: value,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: '色号',
              hintText: '#0B63F6',
            ),
            onChanged: (text) => refresh(() => value = text),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: valid
                  ? () => Navigator.pop(
                      context,
                      Color(
                        0xff000000 |
                            int.parse(
                              value.trim().replaceFirst('#', ''),
                              radix: 16,
                            ),
                      ),
                    )
                  : null,
              child: const Text('确定'),
            ),
          ],
        );
      },
    ),
  );
}

Future<Color?> chooseColor(BuildContext context, Color current) {
  var hsv = HSVColor.fromColor(current);
  return showDialog<Color>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, refresh) => AlertDialog(
        scrollable: true,
        title: const Text('选择颜色'),
        content: SizedBox(
          width: 280,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final (name, preset) in counterColorPresets)
                      Semantics(
                        selected: hsv.toColor().toARGB32() == preset.toARGB32(),
                        child: IconButton(
                          tooltip: '$name ${hexColor(preset)}',
                          onPressed: () =>
                              refresh(() => hsv = HSVColor.fromColor(preset)),
                          icon: CircleAvatar(
                            radius: 15,
                            backgroundColor: preset,
                            child: hsv.toColor().toARGB32() == preset.toARGB32()
                                ? const Icon(
                                    Icons.check,
                                    size: 18,
                                    color: Colors.white,
                                  )
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 190,
                child: LayoutBuilder(
                  builder: (context, box) {
                    const height = 190.0;
                    void update(Offset point) {
                      refresh(() {
                        hsv = hsv
                            .withSaturation(
                              (point.dx / box.maxWidth).clamp(0.0, 1.0),
                            )
                            .withValue((1 - point.dy / height).clamp(0.0, 1.0));
                      });
                    }

                    return GestureDetector(
                      onTapDown: (event) => update(event.localPosition),
                      onPanUpdate: (event) => update(event.localPosition),
                      child: SizedBox(
                        height: height,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.white,
                                    hsv
                                        .withSaturation(1)
                                        .withValue(1)
                                        .toColor(),
                                  ],
                                ),
                              ),
                            ),
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [Colors.transparent, Colors.black],
                                ),
                              ),
                            ),
                            Align(
                              alignment: Alignment(
                                hsv.saturation * 2 - 1,
                                1 - hsv.value * 2,
                              ),
                              child: Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              Slider(
                value: hsv.hue,
                max: 360,
                label: '色相',
                activeColor: hsv.withSaturation(1).withValue(1).toColor(),
                onChanged: (hue) => refresh(() => hsv = hsv.withHue(hue)),
              ),
              Text('当前颜色 ${hexColor(hsv.toColor())}'),
              TextButton.icon(
                icon: const Icon(Icons.tag, size: 18),
                label: const Text('输入色号'),
                onPressed: () async {
                  final selected = await enterHexColor(context, hsv.toColor());
                  if (selected != null && context.mounted) {
                    refresh(() => hsv = HSVColor.fromColor(selected));
                  }
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, hsv.toColor()),
            child: const Text('确定'),
          ),
        ],
      ),
    ),
  );
}
