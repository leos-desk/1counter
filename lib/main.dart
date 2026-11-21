import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';

import 'counter_data.dart';
import 'counter_widget.dart';

part 'counter_editor.dart';
part 'counter_detail.dart';
part 'counter_settings.dart';
part 'counter_stats.dart';

const accent = Color(0xff6b8fac);
const background = Color(0xfff4f6f8);
const defaultCounterColor = Color(0xff0b63f6);
const sortModes = ['手动排序', '今日计数 ↓', '今日计数 ↑', '总计数 ↓', '最近更新', '创建时间'];

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final directory = await getApplicationDocumentsDirectory();
  final data = CounterData(
    File('${directory.path}/onecounter.json'),
    persistence: Platform.isAndroid ? const AndroidCounterPersistence() : null,
  );
  String? error;
  try {
    await data.load();
  } catch (_) {
    error = '本地数据读取失败';
  }
  runApp(OneCounter(data, error));
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final palette =
      ColorScheme.fromSeed(seedColor: accent, brightness: brightness).copyWith(
        primary: dark ? const Color(0xffacc9e5) : accent,
        surface: dark ? const Color(0xff181e25) : background,
        onSurface: dark ? const Color(0xffe1e8ef) : const Color(0xff192535),
        onSurfaceVariant: dark
            ? const Color(0xffbbc7d3)
            : const Color(0xff444d58),
        surfaceContainerLow: dark
            ? const Color(0xff202831)
            : const Color(0xffeef1f5),
        surfaceContainer: dark
            ? const Color(0xff27313b)
            : const Color(0xffe6ebf0),
        outline: dark ? const Color(0xff8696a4) : const Color(0xff747e88),
        outlineVariant: dark
            ? const Color(0xff424e5b)
            : const Color(0xffc9d4e0),
      );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: palette.outlineVariant),
  );
  final barColor = dark ? const Color(0xff131920) : Colors.white;
  return ThemeData(
    colorScheme: palette,
    scaffoldBackgroundColor: palette.surface,
    visualDensity: VisualDensity.standard,
    appBarTheme: AppBarTheme(
      scrolledUnderElevation: 0,
      backgroundColor: palette.surface,
      foregroundColor: palette.onSurface,
      titleTextStyle: TextStyle(fontSize: 22, color: palette.onSurface),
      systemOverlayStyle: dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.surfaceContainerLow,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: palette.primary, width: 1.5),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: barColor,
      indicatorColor: palette.surfaceContainer,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? palette.primary
              : palette.onSurfaceVariant,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          color: states.contains(WidgetState.selected)
              ? palette.primary
              : palette.onSurfaceVariant,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w400,
        ),
      ),
    ),
    dialogTheme: DialogThemeData(backgroundColor: barColor),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? palette.primary
              : palette.surfaceContainer,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? palette.onPrimary
              : palette.onSurface,
        ),
      ),
    ),
    dividerTheme: DividerThemeData(color: palette.outlineVariant, thickness: 1),
  );
}

class OneCounter extends StatefulWidget {
  const OneCounter(this.data, this.loadError, {super.key});
  final CounterData data;
  final String? loadError;

  @override
  State<OneCounter> createState() => _OneCounterState();
}

class _OneCounterState extends State<OneCounter> with WidgetsBindingObserver {
  final messages = GlobalKey<ScaffoldMessengerState>();
  final navigation = GlobalKey<NavigatorState>();
  final widgetChanges = ValueNotifier(0);
  bool get hasWidgets => widget.data.persistence != null;

  @override
  void initState() {
    super.initState();
    if (!hasWidgets) return;
    WidgetsBinding.instance.addObserver(this);
    counterWidgetChannel.setMethodCallHandler((call) async {
      if (call.method == 'routeAvailable') await openWidgetRoute();
      if (call.method == 'widgetChanged') await refreshWidgetChanges();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(openWidgetRoute());
    });
  }

  @override
  void dispose() {
    if (hasWidgets) {
      WidgetsBinding.instance.removeObserver(this);
      counterWidgetChannel.setMethodCallHandler(null);
    }
    widgetChanges.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(refreshWidgetChanges(rebuild: true));
    }
  }

  Future<void> refreshWidgetChanges({bool rebuild = false}) async {
    try {
      final changed = await widget.data.refreshWidgetChanges();
      if (mounted && (changed || rebuild)) widgetChanges.value++;
    } on PlatformException {
      // The widget retains its last successful count until the store recovers.
    }
  }

  Future<void> openWidgetRoute() async {
    final route = await counterWidgetChannel.invokeMapMethod<String, Object?>(
      'takeRoute',
    );
    if (route == null || !mounted || widget.loadError != null) return;
    await refreshWidgetChanges();
    final navigator = navigation.currentState;
    if (!mounted || navigator == null) return;
    final data = widget.data;
    switch (route['screen']) {
      case 'home':
        navigator.popUntil((route) => route.isFirst);
      case 'detail':
        final counter = data.counters
            .where(
              (counter) =>
                  counter.id == route['counterId'] && !counter.archived,
            )
            .firstOrNull;
        if (counter == null) return;
        unawaited(
          navigator.push<void>(
            MaterialPageRoute(
              builder: (_) => CounterDetail(data, counter, save),
            ),
          ),
        );
      case 'add':
        String? created;
        Future<void>? write;
        await navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => CounterEditor(
              data,
              () => write = save(),
              onCreated: (id) => created = id,
            ),
          ),
        );
        if (created == null || !mounted) return;
        await write;
        await counterWidgetChannel.invokeMethod<void>('includeCounter', {
          'widgetId': route['widgetId'],
          'counterId': created,
        });
    }
  }

  Future<void> save() async {
    setState(() {});
    try {
      await widget.data.save();
      if (mounted && hasWidgets) widgetChanges.value++;
    } catch (_) {
      messages.currentState?.showSnackBar(
        const SnackBar(content: Text('本地保存失败')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    scaffoldMessengerKey: messages,
    navigatorKey: navigation,
    builder: (context, child) =>
        WidgetCounterChanges(notifier: widgetChanges, child: child!),
    title: '1counter',
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: buildTheme(Brightness.light),
    darkTheme: buildTheme(Brightness.dark),
    themeMode: ThemeMode.values[widget.data.theme],
    home: widget.loadError == null
        ? CounterHome(widget.data, save)
        : Scaffold(body: Center(child: Text(widget.loadError!))),
  );
}

class WidgetCounterChanges extends InheritedNotifier<ValueNotifier<int>> {
  const WidgetCounterChanges({
    required super.notifier,
    required super.child,
    super.key,
  });

  static void watch(BuildContext context) {
    context.dependOnInheritedWidgetOfExactType<WidgetCounterChanges>();
  }
}

PreferredSizeWidget counterBar(
  BuildContext context,
  String title, {
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
}) {
  return PreferredSize(
    preferredSize: Size.fromHeight(
      kToolbarHeight + (bottom?.preferredSize.height ?? 0),
    ),
    child: ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        bottom: false,
        child: AppBar(
          primary: false,
          title: Text(title),
          actions: actions,
          bottom: bottom,
        ),
      ),
    ),
  );
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Widget sectionTitle(BuildContext context, String title) => Text(
  title,
  style: TextStyle(
    color: Theme.of(context).colorScheme.primary,
    fontSize: 14,
    fontWeight: FontWeight.w500,
  ),
);

Future<bool> confirm(
  BuildContext context,
  String title,
  String message, {
  String label = '确定',
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(label),
          ),
        ],
      ),
    ) ??
    false;

void recordChange(
  CounterData data,
  Counter counter,
  int delta, {
  String? kind,
}) {
  if (delta == 0) return;
  final now = DateTime.now();
  counter.updated = now;
  counter.events.add(
    CountEvent(now, delta, kind: kind, counterName: counter.name),
  );
  if (data.haptics) HapticFeedback.lightImpact();
}

class CounterHome extends StatefulWidget {
  const CounterHome(this.data, this.save, {super.key});
  final CounterData data;
  final VoidCallback save;

  @override
  State<CounterHome> createState() => _CounterHomeState();
}

class _CounterHomeState extends State<CounterHome> {
  final search = TextEditingController();
  int tab = 0;
  String? category;
  CounterData get data => widget.data;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void update() {
    setState(() {});
    widget.save();
  }

  Future<void> edit([Counter? counter]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CounterEditor(data, update, counter: counter),
      ),
    );
  }

  Future<void> detail(Counter counter) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CounterDetail(data, counter, update),
      ),
    );
  }

  Future<void> sort() async {
    final choice = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < sortModes.length; i++)
              ListTile(
                title: Text(sortModes[i]),
                trailing: i == data.sort ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(context, i),
              ),
          ],
        ),
      ),
    );
    if (choice != null && mounted) {
      data.sort = choice;
      update();
    }
  }

  Future<void> rowMenu(Counter counter) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (key, icon, text) in [
              ('edit', Icons.edit_outlined, '编辑'),
              ('archive', Icons.archive_outlined, '归档'),
              ('delete', Icons.delete_outline, '删除'),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(text),
                onTap: () => Navigator.pop(context, key),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'edit':
        await edit(counter);
      case 'archive':
        counter.archived = true;
        update();
      case 'delete':
        if (await confirm(
          context,
          '删除计数器',
          '删除「${counter.displayName}」及其日志？',
          label: '删除',
        )) {
          data.counters.remove(counter);
          if (mounted) update();
        }
    }
  }

  List<Counter> shown(DateTime today) {
    final query = search.text.trim().toLowerCase();
    final result = data.counters.where((counter) {
      final label = counter.category ?? '未分类';
      return counter.showHome &&
          !counter.archived &&
          (category == null || (counter.category ?? '') == category) &&
          (counter.displayName.toLowerCase().contains(query) ||
              label.toLowerCase().contains(query));
    }).toList();
    if (data.sort != 0) {
      result.sort(
        (a, b) => switch (data.sort) {
          1 => b.on(today).compareTo(a.on(today)),
          2 => a.on(today).compareTo(b.on(today)),
          3 => b.total.compareTo(a.total),
          4 => b.updated.compareTo(a.updated),
          _ => a.created.compareTo(b.created),
        },
      );
    }
    return result;
  }

  void adjust(Counter counter, int delta) {
    recordChange(data, counter, delta);
    update();
  }

  @override
  Widget build(BuildContext context) {
    WidgetCounterChanges.watch(context);
    final palette = Theme.of(context).colorScheme;
    final today = DateTime.now();
    if (category != null &&
        category!.isNotEmpty &&
        !data.categories.contains(category)) {
      category = null;
    }
    return Scaffold(
      appBar: counterBar(
        context,
        ['1counter', '统计', '设置'][tab],
        actions: tab == 0
            ? [
                IconButton(
                  onPressed: sort,
                  tooltip: '排序',
                  icon: const Icon(Icons.sort),
                ),
                IconButton(
                  onPressed: () => edit(),
                  tooltip: '新建计数器',
                  icon: const Icon(Icons.add),
                ),
              ]
            : null,
      ),
      body: IndexedStack(
        index: tab,
        children: [
          homeList(context, today),
          CounterStats(data, onCounter: detail),
          CounterSettings(data, update, onCounter: detail),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (index) {
          FocusManager.instance.primaryFocus?.unfocus();
          setState(() => tab = index);
        },
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.list, color: tab == 0 ? palette.primary : null),
            label: '1counter',
          ),
          const NavigationDestination(icon: Icon(Icons.bar_chart), label: '统计'),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: '设置',
          ),
        ],
      ),
    );
  }

  Widget homeList(BuildContext context, DateTime today) {
    final palette = Theme.of(context).colorScheme;
    final rows = shown(today);
    final hasUncategorized = data.counters.any(
      (c) => c.category == null && !c.archived && c.showHome,
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
          child: TextField(
            controller: search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 48,
                minHeight: 36,
              ),
              prefixIcon: const Icon(Icons.search, size: 20),
              hintText: '搜索名称或分类',
              hintStyle: const TextStyle(fontSize: 14),
              suffixIcon: search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: '清除搜索',
                      onPressed: () => setState(search.clear),
                      icon: const Icon(Icons.close, size: 18),
                    ),
            ),
          ),
        ),
        SizedBox(
          height: 36,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            children: [
              for (final (value, label) in <(String?, String)>[
                (null, '全部'),
                if (hasUncategorized) ('', '未分类'),
                for (final name in data.categories) (name, name),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    label: Text(label),
                    labelStyle: const TextStyle(fontSize: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    selected: category == value,
                    backgroundColor: palette.surfaceContainer,
                    selectedColor: palette.surfaceContainer,
                    side: BorderSide(color: palette.outlineVariant),
                    onSelected: (_) => setState(() => category = value),
                  ),
                ),
            ],
          ),
        ),
        if (rows.isEmpty)
          Expanded(
            child: Center(
              child:
                  data.counters.every((c) => c.archived || !c.showHome) &&
                      search.text.isEmpty
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '+1',
                          style: TextStyle(
                            color: palette.onSurfaceVariant.withValues(
                              alpha: .48,
                            ),
                            fontSize: 36,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text('还没有计数器', style: TextStyle(fontSize: 20)),
                        const SizedBox(height: 8),
                        const Text('新建一个计数器开始记录'),
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: () => edit(),
                          style: FilledButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text('新建计数器'),
                        ),
                      ],
                    )
                  : const Text('没有匹配的计数器'),
            ),
          )
        else
          Expanded(
            child: ReorderableListView.builder(
              buildDefaultDragHandles: false,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              itemCount: rows.length,
              onReorderItem: (from, to) {
                if (data.sort != 0) return;
                if (from == to) return;
                final slots = rows.map(data.counters.indexOf).toList();
                rows.insert(to, rows.removeAt(from));
                for (var index = 0; index < rows.length; index++) {
                  data.counters[slots[index]] = rows[index];
                }
                update();
              },
              itemBuilder: (context, index) {
                final counter = rows[index];
                final color = Color(counter.color);
                final count = counter.on(today);
                return Column(
                  key: ValueKey(counter.id),
                  children: [
                    SizedBox(
                      height: 64,
                      child: Row(
                        children: [
                          if (data.sort == 0)
                            ReorderableDragStartListener(
                              index: index,
                              child: SizedBox(
                                width: 34,
                                child: Icon(
                                  Icons.drag_indicator,
                                  color: palette.onSurfaceVariant,
                                ),
                              ),
                            )
                          else
                            const SizedBox(width: 16),
                          Container(
                            width: 3,
                            height: 44,
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          Expanded(
                            child: InkWell(
                              onTap: () => detail(counter),
                              onLongPress: () => rowMenu(counter),
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  left: 10,
                                  right: 4,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        counter.displayName,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          counter.goal == null
                                              ? '$count'
                                              : '$count/${counter.goal}',
                                          style: TextStyle(
                                            color: color,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 23,
                                            height: 1.05,
                                          ),
                                        ),
                                        if (counter.showTotal)
                                          Text(
                                            '总计 ${counter.total}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: palette.onSurfaceVariant,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          squareButton(
                            color,
                            Icons.remove,
                            '减少 1',
                            () => adjust(counter, -1),
                          ),
                          const SizedBox(width: 6),
                          squareButton(
                            color,
                            Icons.add,
                            '增加 1',
                            () => adjust(counter, 1),
                          ),
                          const SizedBox(width: 16),
                        ],
                      ),
                    ),
                    const Divider(indent: 16, height: 1),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }

  Widget squareButton(
    Color color,
    IconData icon,
    String label,
    VoidCallback tap,
  ) {
    return Tooltip(
      message: label,
      child: Material(
        color: icon == Icons.add
            ? color.withValues(alpha: .18)
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: icon == Icons.remove
              ? BorderSide(color: color.withValues(alpha: .4))
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(icon, color: color, size: 20),
          ),
        ),
      ),
    );
  }
}
