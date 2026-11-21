part of 'main.dart';

class CounterSettings extends StatelessWidget {
  const CounterSettings(
    this.data,
    this.save, {
    required this.onCounter,
    super.key,
  });
  final CounterData data;
  final VoidCallback save;
  final ValueChanged<Counter> onCounter;

  Future<void> _addWidget(BuildContext context) async {
    var requested = false;
    try {
      requested = await counterWidgetChannel.invokeMethod<bool>('pin') == true;
    } on PlatformException {
      // The manual path is still available if the native request fails.
    }
    if (!context.mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 10),
          showCloseIcon: true,
          content: Text(
            '${requested ? '如果桌面没有弹出确认，' : '请'}'
            '长按桌面空白处，打开「卡片」（卡片中心）或「小组件」，'
            '搜索 1counter 后添加。',
          ),
        ),
      );
  }

  Future<void> export(BuildContext context) async {
    final now = DateTime.now();
    final date = dayKey(now).replaceAll('-', '');
    final time =
        '${twoDigits(now.hour)}${twoDigits(now.minute)}${twoDigits(now.second)}';
    final filename = 'local_counter_backup_${date}_$time.json';
    try {
      await data.refreshWidgetChanges();
      final path = await FilePicker.platform.saveFile(
        dialogTitle: '导出本地备份',
        fileName: filename,
        bytes: Uint8List.fromList(
          utf8.encode(
            const JsonEncoder.withIndent('  ').convert(data.backup()),
          ),
        ),
      );
      if (path != null && context.mounted) {
        showMessage(context, '备份已导出：$filename');
      }
    } catch (_) {
      if (context.mounted) showMessage(context, '备份导出失败');
    }
  }

  Future<void> restore(BuildContext context) async {
    try {
      final selection = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (selection == null || !context.mounted) return;
      final selectionFile = selection.files.single;
      final bytes =
          selectionFile.bytes ?? await File(selectionFile.path!).readAsBytes();
      final parsed = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      final imported = CounterData(data.file)..importData(parsed);
      if (!context.mounted) return;
      final proceed = await confirm(
        context,
        '从本地备份恢复',
        '将覆盖当前数据。备份包含 ${imported.counters.length} 个计数器、'
            '${imported.counters.fold(0, (n, c) => n + c.events.length)} 条日志。',
        label: '覆盖恢复',
      );
      if (!proceed || !context.mounted) return;
      data.replaceWith(imported);
      save();
      showMessage(context, '备份已恢复');
    } catch (_) {
      if (context.mounted) {
        showMessage(context, '无法读取备份，请选择有效的 1counter JSON 文件');
      }
    }
  }

  Future<void> clear(BuildContext context) async {
    final proceed = await confirm(
      context,
      '清空全部数据',
      '此操作会删除所有计数器、分类和日志。建议先导出备份。',
      label: '清空',
    );
    if (!proceed || !context.mounted) return;
    data.counters.clear();
    data.categories.clear();
    data.categoryInfo.clear();
    save();
    showMessage(context, '已清空全部数据');
  }

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        if (data.persistence != null) ...[
          SettingsHeading('桌面小组件'),
          ListTile(
            leading: const Icon(Icons.widgets_outlined),
            title: const Text('添加到桌面'),
            onTap: () => _addWidget(context),
          ),
        ],
        SettingsHeading('外观'),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('跟随系统')),
              ButtonSegment(value: 1, label: Text('浅色模式')),
              ButtonSegment(value: 2, label: Text('深色模式')),
            ],
            selected: {data.theme},
            onSelectionChanged: (values) {
              data.theme = values.single;
              save();
            },
          ),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.vibration),
          title: const Text('震动反馈'),
          subtitle: const Text('点击 +1 / -1 时轻微震动'),
          value: data.haptics,
          onChanged: (value) {
            data.haptics = value;
            save();
          },
        ),
        const Divider(),
        SettingsHeading('数据'),
        settingsLink(
          Icons.upload_file,
          '导出本地备份',
          '导出 JSON，通过系统文件选择器保存',
          () => export(context),
        ),
        settingsLink(
          Icons.download,
          '从本地备份恢复',
          '选择 JSON 覆盖恢复（需二次确认）',
          () => restore(context),
        ),
        settingsLink(
          Icons.delete_forever_outlined,
          '清空全部数据',
          '删除所有计数器和日志，建议先导出备份',
          () => clear(context),
          color: palette.error,
        ),
        const Divider(),
        SettingsHeading('管理'),
        settingsLink(Icons.category_outlined, '分类管理', '新建、编辑、合并、删除分类', () {
          Navigator.push<void>(
            context,
            MaterialPageRoute(builder: (_) => CategoryManager(data, save)),
          );
        }),
        settingsLink(Icons.inventory_2_outlined, '归档计数器', '查看或恢复已归档的计数器', () {
          Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => ArchivePage(data, save, onCounter),
            ),
          );
        }),
        const Divider(),
        SettingsHeading('隐私'),
        const ListTile(
          leading: Icon(Icons.lock_outline),
          title: Text('计数器和日志保存在本机'),
          subtitle: Text('可使用本地 JSON 备份迁移数据'),
        ),
        const Divider(),
        SettingsHeading('帮助与说明'),
        for (final (icon, title, text) in [
          (
            Icons.update,
            '更新说明',
            '1.0.2 · 7002\n\n'
            '点击计数器操作页的大数字，可在今日计数和总计数之间切换。'
            '每个计数器会独立记住选择，重启应用后仍会保留，直到再次手动切换。\n\n'
            '支持多个计数器、每日记录、分类管理及本地 JSON 备份。复刻版支持导入旧版 1.0.2 导出的 v2 备份。',
          ),
          (
            Icons.feedback_outlined,
            '测试与反馈',
            '开发者\n@leo的课桌\n\n个人网站\nleosdesk.cn',
          ),
          (
            Icons.privacy_tip_outlined,
            '隐私与权限',
            '计数器、日志和设置保存在本机。导入和导出通过系统文件选择器访问你选择的文件。',
          ),
        ])
          ListTile(
            leading: Icon(icon),
            title: Text(title),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => _InfoPage(title, text)),
            ),
          ),
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: const Text('关于 1counter'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push<void>(
            context,
            MaterialPageRoute(builder: (_) => const _InfoPage('关于 1counter')),
          ),
        ),
      ],
    );
  }
}

class _InfoPage extends StatelessWidget {
  const _InfoPage(this.title, [this.description]);
  final String title;
  final String? description;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: counterBar(context, title),
    body: SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: description == null
            ? [
                Center(
                  child: Image.asset('assets/icon.png', width: 96, height: 96),
                ),
                const Center(
                  child: Text(
                    '1counter',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
                  ),
                ),
                const Center(child: Text('版本 1.0.2 复刻版')),
                const SizedBox(height: 24),
                sectionTitle(context, '产品介绍'),
                const SizedBox(height: 8),
                const Text('一个本地计数器工具，用于记录多个项目的每日次数，并查看日志和统计。'),
                const SizedBox(height: 24),
                sectionTitle(context, '特点'),
                const SizedBox(height: 8),
                const Text(
                  '• 免费使用\n• 无广告\n• 无内购\n• 无账号系统\n• 数据保存在本机\n• 支持本地 JSON 备份和恢复',
                ),
                const SizedBox(height: 24),
                sectionTitle(context, '开发者信息'),
                const SizedBox(height: 8),
                const SelectableText('@leo的课桌\nleosdesk.cn'),
              ]
            : [SelectableText(description!)],
      ),
    ),
  );
}

class SettingsHeading extends StatelessWidget {
  const SettingsHeading(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
    child: sectionTitle(context, title),
  );
}

ListTile settingsLink(
  IconData icon,
  String label,
  String hint,
  VoidCallback onTap, {
  Color? color,
}) => ListTile(
  visualDensity: const VisualDensity(vertical: -2),
  leading: Icon(icon, color: color),
  title: Text(label, style: TextStyle(color: color)),
  subtitle: Text(hint),
  trailing: const Icon(Icons.chevron_right),
  onTap: onTap,
);

class CategoryManager extends StatefulWidget {
  const CategoryManager(this.data, this.save, {super.key});
  final CounterData data;
  final VoidCallback save;

  @override
  State<CategoryManager> createState() => _CategoryManagerState();
}

class _CategoryManagerState extends State<CategoryManager> {
  CounterData get data => widget.data;

  void update() {
    setState(() {});
    widget.save();
  }

  Future<void> edit([String? original]) async {
    final originalInfo = data.categoryInfo[original];
    final result = await categoryNameDialog(
      context,
      data.categories,
      current: original,
      currentColor: originalInfo == null ? null : Color(originalInfo.color),
    );
    if (result == null || !mounted) return;
    final (name, color) = result;
    if (original == null) {
      data.categories.add(name);
      data.categoryInfo[name] = CategoryInfo(color: color.toARGB32());
    } else {
      data.categories[data.categories.indexOf(original)] = name;
      final info = data.categoryInfo.remove(original) ?? CategoryInfo();
      info.color = color.toARGB32();
      data.categoryInfo[name] = info;
      moveCounters(original, name);
    }
    update();
  }

  void moveCounters(String from, String? to) {
    for (final counter in data.counters.where((c) => c.category == from)) {
      counter.category = to;
    }
  }

  Future<void> remove(String name) async {
    if (await confirm(
          context,
          '删除分类',
          '删除「$name」？此分类下的计数器将移到未分类。',
          label: '删除',
        ) &&
        mounted) {
      moveCounters(name, null);
      data.categories.remove(name);
      data.categoryInfo.remove(name);
      update();
    }
  }

  Future<void> merge(String from) async {
    var target = '';
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('合并分类'),
          content: DropdownButtonFormField<String>(
            initialValue: target,
            isExpanded: true,
            decoration: const InputDecoration(labelText: '合并到'),
            items: [
              const DropdownMenuItem(value: '', child: Text('请选择分类')),
              for (final name in data.categories.where(
                (category) => category != from,
              ))
                DropdownMenuItem(
                  value: name,
                  child: Text(name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (value) => refresh(() => target = value!),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: target.isEmpty
                  ? null
                  : () => Navigator.pop(context, target),
              child: const Text('合并'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    moveCounters(from, result);
    data.categories.remove(from);
    data.categoryInfo.remove(from);
    update();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: counterBar(
      context,
      '分类管理',
      actions: [
        IconButton(
          onPressed: () => edit(),
          tooltip: '新建分类',
          icon: const Icon(Icons.add),
        ),
      ],
    ),
    body: SafeArea(
      child: data.categories.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('还没有分类'),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => edit(),
                    child: const Text('新建分类'),
                  ),
                ],
              ),
            )
          : ListView(
              children: [
                for (final name in data.categories)
                  ListTile(
                    leading: Icon(
                      Icons.folder_outlined,
                      color: Color(
                        data.categoryInfo[name]?.color ?? 0xff0b63f6,
                      ),
                    ),
                    title: Text(name),
                    subtitle: Text(
                      '${data.counters.where((c) => c.category == name).length} 个计数器',
                    ),
                    onTap: () => edit(name),
                    trailing: PopupMenuButton<String>(
                      onSelected: (action) {
                        switch (action) {
                          case 'edit':
                            edit(name);
                          case 'merge':
                            merge(name);
                          case 'delete':
                            remove(name);
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: 'edit', child: Text('编辑')),
                        if (data.categories.length > 1)
                          const PopupMenuItem(
                            value: 'merge',
                            child: Text('合并'),
                          ),
                        const PopupMenuItem(value: 'delete', child: Text('删除')),
                      ],
                    ),
                  ),
              ],
            ),
    ),
  );
}

class ArchivePage extends StatefulWidget {
  const ArchivePage(this.data, this.save, this.onCounter, {super.key});
  final CounterData data;
  final VoidCallback save;
  final ValueChanged<Counter> onCounter;

  @override
  State<ArchivePage> createState() => _ArchivePageState();
}

class _ArchivePageState extends State<ArchivePage> {
  @override
  Widget build(BuildContext context) {
    final archived = widget.data.counters.where((c) => c.archived).toList();
    return Scaffold(
      appBar: counterBar(context, '归档计数器'),
      body: SafeArea(
        child: archived.isEmpty
            ? const Center(child: Text('没有已归档的计数器'))
            : ListView(
                children: [
                  for (final counter in archived)
                    ListTile(
                      leading: Icon(
                        Icons.archive_outlined,
                        color: Color(counter.color),
                      ),
                      title: Text(counter.displayName),
                      subtitle: Text('总计 ${counter.total}'),
                      onTap: () => widget.onCounter(counter),
                      trailing: TextButton(
                        child: const Text('恢复'),
                        onPressed: () {
                          setState(() => counter.archived = false);
                          widget.save();
                        },
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
