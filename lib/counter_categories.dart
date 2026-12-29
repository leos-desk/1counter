part of 'main.dart';

Future<({String? name})?> _showCounterCategories(
  BuildContext context, {
  required CounterData data,
  required String? selected,
  required void Function(String? from, String? to) onChanged,
}) => showGeneralDialog<({String? name})>(
  context: context,
  barrierDismissible: true,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  barrierColor: Colors.black26,
  // Keep the fade used by Time Line MVP's floating sidebar.
  transitionDuration: MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 200),
  pageBuilder: (routeContext, _, _) => SafeArea(
    minimum: const EdgeInsets.all(8),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: SizedBox(
        width: 264,
        height: double.infinity,
        child: _CategorySidebar(
          data: data,
          selected: selected,
          onChanged: onChanged,
          onSelect: (name) => Navigator.pop(routeContext, (name: name)),
        ),
      ),
    ),
  ),
);

enum _CategoryAction { toggleHome, edit, up, down, merge, delete }

class _CategorySidebar extends StatefulWidget {
  const _CategorySidebar({
    required this.data,
    required this.selected,
    required this.onChanged,
    required this.onSelect,
  });

  final CounterData data;
  final String? selected;
  final void Function(String? from, String? to) onChanged;
  final ValueChanged<String?> onSelect;

  @override
  State<_CategorySidebar> createState() => _CategorySidebarState();
}

class _CategorySidebarState extends State<_CategorySidebar> {
  late String? selected = widget.selected;
  CounterData get data => widget.data;

  void changed({String? from, String? to}) {
    setState(() {
      if (from != null && selected == from) selected = to;
    });
    widget.onChanged(from, to);
  }

  Future<void> edit([String? previous]) async {
    final info = data.categoryInfo[previous];
    final result = await categoryNameDialog(
      context,
      data.categories,
      current: previous,
      currentColor: info == null ? null : Color(info.color),
    );
    if (result == null || !mounted) return;
    final (name, color) = result;
    if (previous == null) {
      data.addCategory(name, color.toARGB32());
    } else {
      data.renameCategory(previous, name, color.toARGB32());
    }
    changed(from: previous, to: name);
  }

  void reorder(int from, int to) {
    if (from == to ||
        from < 0 ||
        to < 0 ||
        from >= data.categories.length ||
        to >= data.categories.length) {
      return;
    }
    data.categories.insert(to, data.categories.removeAt(from));
    changed();
  }

  Future<void> remove(String name) async {
    final accepted = await confirm(
      context,
      '删除分类',
      '删除「$name」？此分类下的计数器将移到未分类。',
      label: '删除',
    );
    if (!accepted || !mounted) return;
    data.removeCategory(name);
    changed(from: name, to: '');
  }

  Future<void> merge(String name) async {
    String? target;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('合并分类'),
          content: DropdownButtonFormField<String>(
            isExpanded: true,
            decoration: const InputDecoration(labelText: '合并到'),
            items: [
              for (final category in data.categories)
                if (category != name)
                  DropdownMenuItem(
                    value: category,
                    child: Text(category, overflow: TextOverflow.ellipsis),
                  ),
            ],
            onChanged: (value) => refresh(() => target = value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: target == null
                  ? null
                  : () => Navigator.pop(context, target),
              child: const Text('合并'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    data.removeCategory(name, moveTo: result);
    changed(from: name, to: result);
  }

  void action(_CategoryAction action, String name) {
    final index = data.categories.indexOf(name);
    if (index < 0) return;
    switch (action) {
      case _CategoryAction.toggleHome:
        final useAsHome = data.homeCategory != name;
        data.homeCategory = useAsHome ? name : null;
        changed();
        if (useAsHome) widget.onSelect(name);
      case _CategoryAction.edit:
        edit(name);
      case _CategoryAction.up:
        reorder(index, index - 1);
      case _CategoryAction.down:
        reorder(index, index + 1);
      case _CategoryAction.merge:
        merge(name);
      case _CategoryAction.delete:
        remove(name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final radius = BorderRadius.circular(24);
    final surface = theme.brightness == Brightness.dark
        ? palette.surfaceContainer
        : palette.surfaceContainerLow;
    final fills = <String, int>{};
    var total = 0;
    for (final counter in data.counters) {
      if (!counter.showHome || counter.archived) continue;
      fills.update(
        counter.category ?? '',
        (value) => value + 1,
        ifAbsent: () => 1,
      );
      total++;
    }
    final content = DecoratedBox(
      decoration: BoxDecoration(
        color: surface.withValues(alpha: highContrast ? 1 : .88),
        borderRadius: radius,
        border: Border.all(color: palette.outlineVariant),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: '关闭分类',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                  Expanded(
                    child: Text('分类', style: theme.textTheme.titleMedium),
                  ),
                  IconButton(
                    tooltip: '新建分类',
                    onPressed: () => edit(),
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              Expanded(
                child: ReorderableListView.builder(
                  padding: EdgeInsets.zero,
                  buildDefaultDragHandles: false,
                  itemCount: data.categories.length,
                  onReorderItem: reorder,
                  header: Column(
                    children: [
                      tile(null, '全部计数器', Icons.list_alt_rounded, total),
                      tile(
                        '',
                        '未分类',
                        Icons.folder_off_outlined,
                        fills[''] ?? 0,
                      ),
                      const Divider(indent: 8, endIndent: 8, height: 18),
                      if (data.categories.isEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              '还没有分类',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ),
                    ],
                  ),
                  itemBuilder: (_, index) {
                    final name = data.categories[index];
                    final info = data.categoryInfo[name];
                    return Row(
                      key: ValueKey(info?.id ?? name),
                      children: [
                        Expanded(
                          child: tile(
                            name,
                            name,
                            selected == name
                                ? Icons.folder_open_outlined
                                : Icons.folder_outlined,
                            fills[name] ?? 0,
                            color: info == null ? null : Color(info.color),
                          ),
                        ),
                        if (data.categories.length > 1)
                          ReorderableDragStartListener(
                            index: index,
                            child: SizedBox(
                              height: 48,
                              width: 48,
                              child: Icon(
                                Icons.drag_handle_rounded,
                                size: 19,
                                color: palette.onSurfaceVariant,
                              ),
                            ),
                          ),
                        PopupMenuButton<_CategoryAction>(
                          tooltip: '管理 $name',
                          onSelected: (value) => action(value, name),
                          icon: const Icon(Icons.more_horiz, size: 20),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: _CategoryAction.toggleHome,
                              child: Text(
                                data.homeCategory == name ? '取消首页分类' : '设为首页',
                              ),
                            ),
                            const PopupMenuItem(
                              value: _CategoryAction.edit,
                              child: Text('编辑'),
                            ),
                            if (index > 0)
                              const PopupMenuItem(
                                value: _CategoryAction.up,
                                child: Text('上移'),
                              ),
                            if (index < data.categories.length - 1)
                              const PopupMenuItem(
                                value: _CategoryAction.down,
                                child: Text('下移'),
                              ),
                            if (data.categories.length > 1)
                              const PopupMenuItem(
                                value: _CategoryAction.merge,
                                child: Text('合并'),
                              ),
                            PopupMenuItem(
                              value: _CategoryAction.delete,
                              child: Text(
                                '删除',
                                style: TextStyle(color: palette.error),
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: highContrast
            ? content
            : BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: content,
              ),
      ),
    );
  }

  Widget tile(
    String? value,
    String title,
    IconData icon,
    int count, {
    Color? color,
  }) {
    final theme = Theme.of(context);
    final palette = theme.colorScheme;
    final active = value == selected;
    return ListTile(
      selected: active,
      selectedColor: palette.onSurface,
      selectedTileColor: palette.primary.withValues(alpha: .14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      minTileHeight: 48,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
      minLeadingWidth: 20,
      horizontalTitleGap: 8,
      leading: Icon(icon, size: 19, color: color),
      title: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: value == null || value.isEmpty ? 1 : 2,
              overflow: TextOverflow.ellipsis,
              style: active
                  ? const TextStyle(fontWeight: FontWeight.w600)
                  : null,
            ),
          ),
          const SizedBox(width: 8),
          Text('$count', style: theme.textTheme.bodySmall),
        ],
      ),
      onTap: () => widget.onSelect(value),
    );
  }
}
