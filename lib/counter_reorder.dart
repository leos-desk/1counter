part of 'main.dart';

class _CounterReorderList extends StatefulWidget {
  const _CounterReorderList({
    required this.rows,
    required this.enabled,
    required this.haptics,
    required this.onReorder,
    required this.rowBuilder,
    required this.onOpen,
    required this.onMenu,
  });

  static const rowHeight = 65.0;
  final List<Counter> rows;
  final bool enabled;
  final bool haptics;
  final void Function(int from, int to) onReorder;
  final Widget Function(Counter, Widget Function(Widget)) rowBuilder;
  final ValueChanged<Counter> onOpen;
  final ValueChanged<Counter> onMenu;

  @override
  State<_CounterReorderList> createState() => _CounterReorderListState();
}

class _CounterDrag {
  _CounterDrag({
    required this.id,
    required this.from,
    required this.position,
    required this.anchor,
    required this.pointer,
    required this.reduced,
    required this.preview,
  }) : to = from;

  final String id;
  final int from;
  final Offset anchor;
  final bool pointer;
  final bool reduced;
  final Widget preview;
  Offset position;
  int to;
  Offset? landingFrom;
  double? line;
  double? previousLine;
  Duration lineStart = Duration.zero;
  Duration? landingStart;
  Duration landingDuration = Duration.zero;

  bool get lifted => pointer && !reduced;
  bool get landing => landingStart != null;
}

typedef _CounterRowMotion = ({
  double from,
  double to,
  Duration start,
  Duration duration,
});

class _CounterReorderListState extends State<_CounterReorderList>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _extent = _CounterReorderList.rowHeight;
  static const _inset = 16.0;
  static const _rippleCurve = Cubic(.18, .85, .3, 1.035);
  static const _landingCurve = Cubic(.18, .8, .26, 1.025);
  final _scroll = ScrollController();
  final _paint = ValueNotifier(0);
  final _motions = <String, _CounterRowMotion>{};
  late final _ticker = createTicker(_tick);
  _CounterDrag? _drag;
  LocalHistoryEntry? _history;
  Duration _elapsed = Duration.zero;
  Map<String, int> _indices = {};

  RenderBox get _viewport => context.findRenderObject()! as RenderBox;
  double get _pixels => _scroll.hasClients ? _scroll.offset : 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_handleEscape);
  }

  @override
  void didUpdateWidget(covariant _CounterReorderList oldWidget) {
    super.didUpdateWidget(oldWidget);
    final drag = _drag;
    if (drag != null &&
        (!widget.enabled ||
            (!drag.landing &&
                !listEquals(
                  oldWidget.rows.map((row) => row.id).toList(),
                  widget.rows.map((row) => row.id).toList(),
                )))) {
      _clear();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _finish(commit: false);
  }

  @override
  void didChangeMetrics() => _finish(commit: false);

  bool _handleEscape(KeyEvent event) =>
      event is KeyDownEvent &&
      event.logicalKey == LogicalKeyboardKey.escape &&
      _finish(commit: false);

  static double _fraction(Duration elapsed, int milliseconds) =>
      (elapsed.inMicroseconds / (milliseconds * 1000)).clamp(0.0, 1.0);

  double get _closingDistance =>
      _extent * Curves.easeOutCubic.transform(_fraction(_elapsed, 180));

  double _rowMotion(String id) {
    final motion = _motions[id];
    if (motion == null) return 0;
    final progress = _rippleCurve.transform(
      _fraction(_elapsed - motion.start, motion.duration.inMilliseconds),
    );
    return motion.from + (motion.to - motion.from) * progress;
  }

  double _rowOffset(_CounterDrag? drag, String id, int index) =>
      _rowMotion(id) -
      (drag != null && drag.lifted && !drag.landing && index > drag.from
          ? _closingDistance
          : 0);

  bool _start(String id, Offset globalPosition, {required bool pointer}) {
    final index = _indices[id];
    if (_drag != null || !widget.enabled || index == null) return false;
    final position = _viewport.globalToLocal(globalPosition);
    _drag = _CounterDrag(
      id: id,
      from: index,
      position: position,
      anchor: position - Offset(_inset, index * _extent - _pixels),
      pointer: pointer,
      reduced: MediaQuery.disableAnimationsOf(context),
      preview: widget.rowBuilder(widget.rows[index], (child) => child),
    );
    _elapsed = Duration.zero;
    final route = ModalRoute.of(context);
    if (route != null) {
      _history = LocalHistoryEntry(
        impliesAppBarDismissal: false,
        onRemove: () {
          if (_history == null) return;
          _history = null;
          _finish(commit: false);
        },
      );
      route.addLocalHistoryEntry(_history!);
    }
    if (pointer) {
      if (widget.haptics) unawaited(HapticFeedback.lightImpact());
      _ticker.start();
    }
    _paint.value++;
    return true;
  }

  void _move(String id, Offset position) {
    final drag = _drag;
    if (drag == null || !drag.pointer || drag.id != id || drag.landing) return;
    drag.position = _viewport.globalToLocal(position);
    _updateTarget(drag);
    _paint.value++;
  }

  void _updateTarget(_CounterDrag drag) {
    final position = drag.position;
    final y = position.dy + _pixels;
    final closing = drag.lifted ? _closingDistance : 0.0;
    final double? line;
    final int target;
    if (!(Offset.zero & _viewport.size).contains(position) ||
        position.dx < _inset ||
        position.dx >= _viewport.size.width - _inset ||
        y < 0 ||
        y > widget.rows.length * _extent + 5) {
      target = drag.from;
      line = null;
    } else {
      // Pick the gap between the rows after the source slot has closed.
      final sourceTop = drag.from * _extent;
      final nextTop = sourceTop + _extent - closing;
      if (y < sourceTop) {
        target = (y / _extent + .5).floor().clamp(0, drag.from);
      } else if (y >= nextTop) {
        target =
            ((y + closing) / _extent + .5).floor().clamp(
              drag.from + 1,
              widget.rows.length,
            ) -
            1;
      } else {
        target = drag.from;
      }
      line = target == drag.from
          ? null
          : (target < drag.from
                    ? target * _extent
                    : (target + 1) * _extent - closing) -
                _pixels;
    }
    if (target != drag.to) {
      if (line != null && widget.haptics) {
        unawaited(HapticFeedback.selectionClick());
      }
      if (drag.lifted) _ripple(drag, target);
    }
    _setLine(drag, target, line);
  }

  double? _linePosition(_CounterDrag drag) {
    final line = drag.line;
    final previous = drag.previousLine;
    if (line == null || previous == null || drag.reduced || !drag.pointer) {
      return line;
    }
    final t = Curves.easeOutCubic.transform(
      _fraction(_elapsed - drag.lineStart, 120),
    );
    return previous + (line - previous) * t;
  }

  void _setLine(_CounterDrag drag, int target, double? line) {
    final current = drag.line;
    if (target != drag.to) {
      drag.previousLine = _linePosition(drag);
      drag.lineStart = _elapsed;
    } else if (line != null && current != null && drag.previousLine != null) {
      drag.previousLine = drag.previousLine! + line - current;
    }
    drag.to = target;
    drag.line = line;
  }

  void _ripple(_CounterDrag drag, int target) {
    final offsets = <String, (double, int)>{};
    if (target != drag.from) {
      for (final direction in [-1, 1]) {
        var amount = direction * 8.0;
        for (var distance = 0; distance < 3; distance++) {
          final slot = direction < 0
              ? target - 1 - distance
              : target + distance;
          if (slot < 0 || slot >= widget.rows.length - 1) break;
          final index = slot < drag.from ? slot : slot + 1;
          offsets[widget.rows[index].id] = (amount, distance * 24);
          amount *= .7;
        }
      }
    }
    for (final id in {..._motions.keys, ...offsets.keys}) {
      final (to, delay) = offsets[id] ?? (0.0, 0);
      if ((_motions[id]?.to ?? 0) == to) continue;
      _motions[id] = (
        from: _rowMotion(id),
        to: to,
        start: _elapsed + Duration(milliseconds: delay),
        duration: const Duration(milliseconds: 245),
      );
    }
  }

  Offset _proxyPosition(_CounterDrag drag) {
    final from = drag.landingFrom;
    if (from != null) {
      final end = Offset(_inset, drag.to * _extent - _pixels);
      final t = _fraction(
        _elapsed - drag.landingStart!,
        drag.landingDuration.inMilliseconds,
      );
      return Offset.lerp(from, end, _landingCurve.transform(t))!;
    }
    final lift = Curves.easeOutBack.transform(_fraction(_elapsed, 100));
    final side = drag.position.dx < _viewport.size.width - 16 ? 12.0 : -12.0;
    final position = drag.position - drag.anchor;
    return Offset(
      (position.dx + side * lift).clamp(4.0, 2 * _inset - 4),
      position.dy - 5 * lift,
    );
  }

  void _tick(Duration elapsed) {
    final drag = _drag!;
    final dt = math.min(33.0, (elapsed - _elapsed).inMicroseconds / 1000);
    _elapsed = elapsed;
    if (drag.landing) {
      if (elapsed >= drag.landingStart! + drag.landingDuration) {
        _clear();
      }
    } else {
      _autoScroll(drag, dt);
      _updateTarget(drag);
    }
    _motions.removeWhere(
      (_, motion) =>
          motion.to == 0 && elapsed >= motion.start + motion.duration,
    );
    _paint.value++;
  }

  void _autoScroll(_CounterDrag drag, double dt) {
    final size = _viewport.size;
    if (!_scroll.hasClients || !(Offset.zero & size).contains(drag.position)) {
      return;
    }
    final edge = math.min(40.0, size.height / 4);
    final top = drag.position.dy;
    final bottom = size.height - top;
    final distance = math.min(top, bottom);
    if (distance >= edge) return;
    final direction = top < bottom ? -1 : 1;
    final scroll = _scroll.position;
    final next = (scroll.pixels + direction * .48 * dt * (1 - distance / edge))
        .clamp(scroll.minScrollExtent, scroll.maxScrollExtent);
    if (next != scroll.pixels) scroll.jumpTo(next);
  }

  bool _finish({required bool commit, String? source}) {
    final drag = _drag;
    if (drag == null || drag.landing || (source != null && drag.id != source)) {
      return false;
    }
    final saved = commit && drag.to != drag.from;
    final target = saved ? drag.to : drag.from;
    final sourceIndex = drag.from;
    if (drag.lifted) {
      drag.landingFrom = _proxyPosition(drag);
      final duration = Duration(milliseconds: saved ? 220 : 195);
      final motions = <String, _CounterRowMotion>{};
      // Translate from the painted positions to the new layout after saving.
      for (final (index, row) in widget.rows.indexed) {
        if (index == sourceIndex) continue;
        final compacted = index < sourceIndex ? index : index - 1;
        final next = compacted < target ? compacted : compacted + 1;
        final from = (index - next) * _extent + _rowOffset(drag, row.id, index);
        if (from.abs() < .1) continue;
        motions[row.id] = (
          from: from,
          to: 0,
          start: _elapsed,
          duration: duration,
        );
      }
      _motions
        ..clear()
        ..addAll(motions);
      drag.to = target;
      drag.line = null;
      drag.landingStart = _elapsed;
      drag.landingDuration = duration;
      _removeHistory();
    } else {
      _clear();
    }
    if (saved) {
      if (drag.pointer && widget.haptics) {
        unawaited(HapticFeedback.mediumImpact());
      }
      widget.onReorder(sourceIndex, target);
    }
    _paint.value++;
    return true;
  }

  KeyEventResult _keyboard(String id, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final drag = _drag;
    if (drag == null &&
        key == LogicalKeyboardKey.space &&
        event is KeyDownEvent) {
      final local = Offset(_inset, _indices[id]! * _extent - _pixels);
      if (_start(id, _viewport.localToGlobal(local), pointer: false)) {
        return KeyEventResult.handled;
      }
    }
    if (drag == null || drag.id != id || drag.pointer) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.enter) {
      if (event is KeyDownEvent) _finish(commit: true);
      return KeyEventResult.handled;
    }
    if (key != LogicalKeyboardKey.arrowUp &&
        key != LogicalKeyboardKey.arrowDown) {
      return KeyEventResult.ignored;
    }
    final direction = key == LogicalKeyboardKey.arrowUp ? -1 : 1;
    final target = (drag.to + direction).clamp(0, widget.rows.length - 1);
    final edge = (target < drag.from ? target : target + 1) * _extent;
    final height = _viewport.size.height;
    if (edge < _pixels || edge > _pixels + height) {
      _scroll.jumpTo(
        (edge - height / 2).clamp(0.0, _scroll.position.maxScrollExtent),
      );
    }
    _setLine(drag, target, target == drag.from ? null : edge - _pixels);
    _paint.value++;
    return KeyEventResult.handled;
  }

  void _removeHistory() {
    final history = _history;
    _history = null;
    history?.remove();
  }

  void _clear() {
    _drag = null;
    _ticker.stop();
    _motions.clear();
    _removeHistory();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleEscape);
    WidgetsBinding.instance.removeObserver(this);
    _clear();
    _ticker.dispose();
    _scroll.dispose();
    _paint.dispose();
    super.dispose();
  }

  Widget _row(BuildContext context, int index) {
    final counter = widget.rows[index];
    final id = counter.id;
    final row = widget.rowBuilder(
      counter,
      (child) => widget.enabled
          ? _CounterDragRegion(
              list: this,
              id: id,
              onOpen: () => widget.onOpen(counter),
              onMenu: () => widget.onMenu(counter),
              actions: {
                if (index > 0)
                  const CustomSemanticsAction(label: '上移'): () {
                    if (_drag == null) widget.onReorder(index, index - 1);
                  },
                if (index + 1 < widget.rows.length)
                  const CustomSemanticsAction(label: '下移'): () {
                    if (_drag == null) widget.onReorder(index, index + 1);
                  },
              },
              child: child,
            )
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: () => widget.onMenu(counter),
              child: child,
            ),
    );
    return Padding(
      key: ValueKey(id),
      padding: const EdgeInsets.symmetric(horizontal: _inset),
      child: AnimatedBuilder(
        animation: _paint,
        child: row,
        builder: (context, child) {
          final drag = _drag;
          return Transform.translate(
            offset: Offset(0, _rowOffset(drag, id, index)),
            transformHitTests: false,
            child: Visibility(
              visible: drag?.lifted != true || drag?.id != id,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: child!,
            ),
          );
        },
      ),
    );
  }

  Widget _feedback(BuildContext context, BoxConstraints constraints) {
    final drag = _drag;
    if (drag == null) return const SizedBox.shrink();
    final line = _linePosition(drag);
    final scheme = Theme.of(context).colorScheme;
    final previewWidth = math.max(0.0, constraints.maxWidth - 2 * _inset);
    final lineWidth = math.max(0.0, previewWidth - 12);
    final growth = drag.reduced || !drag.pointer || drag.previousLine != null
        ? 1.0
        : Curves.easeOutCubic.transform(
            _fraction(_elapsed - drag.lineStart, 90),
          );
    final proxy = drag.lifted ? _proxyPosition(drag) : null;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (proxy != null)
          Positioned(
            left: proxy.dx,
            top: proxy.dy,
            width: previewWidth,
            height: _extent,
            child: Material(
              key: const ValueKey('counter-reorder-preview'),
              color: scheme.surfaceContainer,
              elevation: 4,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: drag.preview,
            ),
          ),
        if (line != null)
          Positioned.fill(
            child: ClipRect(
              child: Stack(
                children: [
                  Positioned(
                    left: (constraints.maxWidth - lineWidth * growth) / 2,
                    top: line - .5,
                    width: lineWidth * growth,
                    height: 1,
                    child: ColoredBox(
                      key: const ValueKey('counter-reorder-insertion-line'),
                      color: scheme.onSurface.withValues(alpha: .15),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    _indices = {
      for (final (index, counter) in widget.rows.indexed) counter.id: index,
    };
    return LayoutBuilder(
      builder: (context, constraints) => AnimatedBuilder(
        animation: _paint,
        child: ListView.builder(
          controller: _scroll,
          padding: EdgeInsets.zero,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          itemExtent: _extent,
          itemCount: widget.rows.length,
          findChildIndexCallback: (key) =>
              _indices[(key as ValueKey<String>).value],
          itemBuilder: _row,
        ),
        builder: (context, list) => MouseRegion(
          cursor: _drag?.pointer == true && _drag?.landing == false
              ? SystemMouseCursors.grabbing
              : MouseCursor.defer,
          child: Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              IgnorePointer(ignoring: _drag?.pointer == true, child: list!),
              IgnorePointer(
                child: ExcludeSemantics(child: _feedback(context, constraints)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CounterDragRegion extends StatefulWidget {
  const _CounterDragRegion({
    required this.list,
    required this.id,
    required this.onOpen,
    required this.onMenu,
    required this.actions,
    required this.child,
  });

  final _CounterReorderListState list;
  final String id;
  final VoidCallback onOpen;
  final VoidCallback onMenu;
  final Map<CustomSemanticsAction, VoidCallback> actions;
  final Widget child;

  @override
  State<_CounterDragRegion> createState() => _CounterDragRegionState();
}

class _CounterDragRegionState extends State<_CounterDragRegion>
    with AutomaticKeepAliveClientMixin {
  Timer? _menuDelay;
  Offset? _press;
  bool _dragged = false;
  bool _menuReady = false;
  bool _hasFocus = false;

  @override
  bool get wantKeepAlive => _press != null || _hasFocus;

  void _reset() {
    _menuDelay?.cancel();
    _menuReady = false;
    _press = null;
    _dragged = false;
    updateKeepAlive();
  }

  void _cancel() {
    if (_dragged) widget.list._finish(commit: false, source: widget.id);
    _reset();
  }

  @override
  void dispose() {
    _menuDelay?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Semantics(
      onLongPress: widget.onMenu,
      customSemanticsActions: widget.actions,
      child: Listener(
        onPointerCancel: (_) => _cancel(),
        child: GestureDetector(
          onSecondaryTap: widget.onMenu,
          child: RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            gestures: {
              LongPressGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<
                    LongPressGestureRecognizer
                  >(
                    () => LongPressGestureRecognizer(
                      duration: const Duration(milliseconds: 140),
                    ),
                    (gesture) => gesture
                      ..onLongPressStart = (details) {
                        _press = details.globalPosition;
                        _menuDelay = Timer(
                          const Duration(milliseconds: 360),
                          () => _menuReady = true,
                        );
                        updateKeepAlive();
                      }
                      ..onLongPressMoveUpdate = (details) {
                        final press = _press;
                        if (press == null) return;
                        final position = details.globalPosition;
                        if (!_dragged && (position - press).distance >= 10) {
                          _dragged = widget.list._start(
                            widget.id,
                            press,
                            pointer: true,
                          );
                        }
                        if (_dragged) widget.list._move(widget.id, position);
                      }
                      ..onLongPressEnd = (details) {
                        if (_dragged) {
                          widget.list._move(widget.id, details.globalPosition);
                          widget.list._finish(commit: true, source: widget.id);
                        } else if (_press != null &&
                            widget.list._drag == null) {
                          // Open the sheet after release so a held row can still drag.
                          if (_menuReady) {
                            widget.onMenu();
                          } else {
                            widget.onOpen();
                          }
                        }
                        _reset();
                      }
                      ..onLongPressCancel = _cancel,
                  ),
            },
            child: Focus(
              skipTraversal: true,
              onFocusChange: (hasFocus) {
                _hasFocus = hasFocus;
                updateKeepAlive();
              },
              onKeyEvent: (_, event) => widget.list._keyboard(widget.id, event),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
