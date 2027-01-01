part of 'main.dart';

class CounterSettings extends StatelessWidget {
  const CounterSettings(
    this.data,
    this.save, {
    required this.onCounter,
    required this.onCategories,
    super.key,
  });
  final CounterData data;
  final VoidCallback save;
  final ValueChanged<Counter> onCounter;
  final VoidCallback onCategories;

  Future<void> _pinWidget(BuildContext context) async {
    final size = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('选择小组件尺寸'),
        children: [
          for (final (id, label) in const [
            ('compact', '2×2  紧凑'),
            ('wide', '4×2  横向'),
            ('large', '4×4  大列表'),
          ])
            SimpleDialogOption(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              onPressed: () => Navigator.pop(context, id),
              child: Text(label),
            ),
        ],
      ),
    );
    if (size == null || !context.mounted) return;

    var requested = false;
    try {
      requested =
          await counterWidgetChannel.invokeMethod<bool>('pin', size) == true;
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
    data.homeCategory = null;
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
            onTap: () => _pinWidget(context),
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
        SwitchListTile(
          secondary: const Icon(Icons.numbers),
          title: const Text('首页优先显示总计数'),
          subtitle: const Text('大数字显示累计计数，跨天继续累加'),
          value: data.homeTotalAsPrimary,
          onChanged: (value) {
            data.homeTotalAsPrimary = value;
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
        settingsLink(
          Icons.category_outlined,
          '分类管理',
          '新建、排序、编辑、合并或删除分类',
          onCategories,
        ),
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
            '$appVersion · $appBuild\n\n'
                '• 在设置中开启「首页优先显示总计数」，首页大数字会显示累计次数，下方仍可查看今日计数。\n'
                '• 在分类的三点菜单中选择「设为首页」，重启后会自动打开该分类。可在同一菜单取消。\n\n'
                '1.0.3 · 7003\n\n'
                '这是 1counter 在原始数据丢失后重建的版本。'
                '如果保留了旧版导出的 v2 JSON 备份，可在「设置 → 从本地备份恢复」迁移计数器和日志。\n\n'
                '桌面小组件\n'
                '• 支持 2×2、4×2 和 4×4，可在桌面直接加减计数。\n'
                '• 支持按分类筛选和左右翻页，数值与方形加减按钮使用各计数器的配色。\n'
                '• 从设置添加时可选择尺寸。若桌面未弹出确认，可按提示从「卡片」或「小组件」手动添加。\n\n'
                '应用内体验\n'
                '• 首页分类侧栏支持筛选、排序、编辑、合并和删除。手动排序模式下，按住计数器并移动即可排序。\n'
                '• 计数器可设置 Emoji，应用内和桌面小组件同步显示。\n'
                '• 点击计数器操作页的大数字可切换今日计数和总计数。每个计数器会记住选择，重启后仍保留。',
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
                const Center(child: Text('版本 $appVersion · 构建 $appBuild')),
                const SizedBox(height: 24),
                sectionTitle(context, '产品介绍'),
                const SizedBox(height: 8),
                const Text('1counter 在原始数据丢失后重建，用于记录多个项目的每日次数，并查看日志和统计。'),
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
                        color: Color(widget.data.effectiveColor(counter)),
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
