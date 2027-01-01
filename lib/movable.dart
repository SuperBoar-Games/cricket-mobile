/// Rows that are put in order by hand: a finger that rests on a row lifts it, and the grip at its end lifts it at once. Below
/// them can stand others that are not in the order, and a row moves between both.
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'scene.dart';
import 'session.dart';
import 'theme.dart';

class Movable extends StatefulWidget {
  const Movable({
    super.key,
    required this.order,
    this.others = const [],
    required this.most,
    required this.line,
    required this.head,
    this.between,
    required this.move,
    this.swap,
  });
  final List<String> order, others;

  /// How many fit into the order. When it is full, one of the [others] takes the place of the row it is dropped on.
  final int most;

  /// A row and the buttons beside its grip. [place] is where it stands in the order right now, counted from 0.
  final (Widget row, List<Widget> buttons) Function(String id, int? place) line;
  final Widget head;

  /// The heading of the [others].
  final Widget? between;

  /// To a place in the order, or out of it.
  final void Function(String id, int? to) move;
  final void Function(String id, int place)? swap;

  /// How wide the grip is, and a button beside it.
  static const grip = 44.0;

  @override
  State<Movable> createState() => _MovableState();
}

class _MovableState extends State<Movable> {
  static const _rest = Duration(milliseconds: 250), _out = -1;

  /// How far a lifted row stands out at each side.
  static const _beyond = 8.0;

  final _all = GlobalKey(), _between = GlobalKey(), _keys = <String, GlobalKey>{};
  final _top = ValueNotifier(0.0);
  EdgeDraggingAutoScroller? _scroller;

  String? _lifted;

  /// Where the lifted row would land in the order, or [_out].
  int _to = _out;

  /// As they were when the row was lifted, within the whole list.
  List<Rect> _boxes = const [];
  Rect _own = Rect.zero;
  double _edge = double.infinity, _grab = 0;
  Offset _pointer = Offset.zero;

  RenderBox get _list => _all.currentContext!.findRenderObject()! as RenderBox;
  int get _from => widget.order.indexOf(_lifted!);
  bool get _swaps => _lifted != null && _from < 0 && widget.order.length >= widget.most;

  @override
  void didUpdateWidget(Movable old) {
    super.didUpdateWidget(old);
    if (_lifted != null && _boxes.length != widget.order.length) _lay();
  }

  @override
  void dispose() {
    _scroller?.stopAutoScroll();
    _top.dispose();
    super.dispose();
  }

  void _lay() {
    _scroller?.stopAutoScroll();
    _lifted = null;
  }

  Drag? _lift(String id, Offset at) {
    if (_lifted != null) return null;
    final list = _list;
    Rect box(GlobalKey key) {
      final it = key.currentContext!.findRenderObject()! as RenderBox;
      return it.localToGlobal(Offset.zero, ancestor: list) & it.size;
    }

    _boxes = [for (final id in widget.order) box(_keys[id]!)];
    _own = box(_keys[id]!);
    _edge = widget.between == null ? double.infinity : box(_between).center.dy;
    _pointer = at;
    _grab = list.globalToLocal(at).dy - _own.top;
    _top.value = _own.top;
    _scroller = EdgeDraggingAutoScroller(Scrollable.of(_all.currentContext!), onScrollViewScrolled: _place, velocityScalar: 30);
    context.session.buzz(HapticFeedback.mediumImpact);
    setState(() {
      _lifted = id;
      _to = widget.order.indexOf(id);
    });
    return _Hand((at) {
      _pointer = at;
      _place();
    }, _drop);
  }

  void _place() {
    if (!mounted || _lifted == null) return;
    final list = _list, high = _own.height;
    final y = (list.globalToLocal(_pointer).dy - _grab).clamp(0.0, list.size.height - high);
    _top.value = y;
    final to = _target(y, y + high / 2);
    if (to != _to) setState(() => _to = to);
    // Only once it was moved towards an edge, or a row that is lifted near one would scroll at once.
    final by = y - _own.top;
    if (by.abs() <= 10) return;
    final at = list.localToGlobal(Offset(0, y));
    _scroller?.startAutoScrollIfNecessary(
      Rect.fromLTRB(at.dx, at.dy - (by < 0 ? 24 : 0), at.dx + 1, at.dy + high + (by > 0 ? 24 + MediaQuery.paddingOf(context).bottom : 0)),
    );
  }

  int _target(double top, double middle) {
    if (middle > _edge) return _out;
    final from = _from, last = _boxes.length - 1;
    if (_swaps) {
      final on = _boxes.indexWhere((b) => middle < b.bottom);
      return on < 0 ? last : on;
    }
    if (from < 0) return _boxes.where((b) => b.center.dy < middle).length;
    var to = from;
    while (to < last && top + _own.height > _boxes[to + 1].center.dy) {
      to++;
    }
    while (to > 0 && to <= from && top < _boxes[to - 1].center.dy) {
      to--;
    }
    return to;
  }

  void _drop({required bool done}) {
    if (!mounted || _lifted == null) return;
    final id = _lifted!, from = _from, to = _to, swaps = _swaps;
    setState(_lay);
    if (!done || to == from) return;
    swaps ? widget.swap?.call(id, to) : widget.move(id, to == _out ? null : to);
  }

  /// How many rows further down one makes room: 1, 0 or -1. The heading of the others counts as the one behind the last.
  int _step(int at) {
    if (_lifted == null || _swaps) return 0;
    final from = _from;
    if (from < 0) return _to >= 0 && at >= _to ? 1 : 0;
    if (at > from && (_to == _out || at <= _to)) return -1;
    return _to != _out && at >= _to && at < from ? 1 : 0;
  }

  Widget _shifted(int step, Widget child) => TweenAnimationBuilder<double>(
    tween: Tween(end: step * _own.height),
    duration: _lifted == null || Motion.still ? Duration.zero : const Duration(milliseconds: 150),
    builder: (_, by, child) => Transform.translate(offset: Offset(0, by), child: child),
    child: child,
  );

  Widget _hold<T extends MultiDragGestureRecognizer>(String id, T Function() make, Widget child) => RawGestureDetector(
    behavior: HitTestBehavior.opaque,
    gestures: {T: GestureRecognizerFactoryWithHandlers<T>(make, (it) => it.onStart = (at) => _lift(id, at))},
    child: child,
  );

  Widget _row(String id, int? place, int step, {bool on = false, required bool last}) {
    final n = place == null ? null : place + step, lifted = id == _lifted, moves = place != null;
    final (row, buttons) = widget.line(id, lifted && _to != _out ? _to : n);
    return KeyedSubtree(
      key: _keys[id] ??= GlobalKey(),
      child: _shifted(
        lifted ? 0 : step,
        Opacity(
          opacity: lifted ? 0 : 1,
          child: CustomPaint(
            foregroundPainter: last ? null : const SandRule(),
            child: ColoredBox(
              color: on ? Shade.gold.withValues(alpha: 0.45) : Colors.transparent,
              child: _arrange([
                _hold(
                  id,
                  () => DelayedMultiDragGestureRecognizer(delay: _rest),
                  MergeSemantics(
                    child: Semantics(
                      customSemanticsActions: {
                        if (moves && place > 0) const CustomSemanticsAction(label: 'Move up'): () => widget.move(id, place - 1),
                        if (moves && place < widget.order.length - 1)
                          const CustomSemanticsAction(label: 'Move down'): () => widget.move(id, place + 1),
                      },
                      child: row,
                    ),
                  ),
                ),
                ...buttons,
                _hold(id, ImmediateMultiDragGestureRecognizer.new, _grip),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  // Give large names the full row width, also while lifted.
  Widget _arrange(List<Widget> parts) => largeText(context)
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            parts.first,
            Row(mainAxisAlignment: MainAxisAlignment.end, children: parts.skip(1).toList()),
          ],
        )
      : Row(
          children: [
            Expanded(child: parts.first),
            ...parts.skip(1),
          ],
        );

  static Widget get _grip => SizedBox(
    width: Movable.grip,
    height: 48,
    child: ExcludeSemantics(child: Icon(Icons.drag_handle, color: Shade.onSand)),
  );

  Widget _raised(String id) {
    final (row, buttons) = widget.line(id, _to == _out ? null : _to);
    return Material(
      color: Around.of(context).menu,
      elevation: 8,
      borderRadius: const BorderRadius.all(Radius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: _beyond),
        child: _arrange([row, ...buttons, _grip]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order, others = widget.others, lifted = _lifted;
    final came = lifted == null ? -1 : others.indexOf(lifted);
    return Stack(
      key: _all,
      clipBehavior: Clip.none,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            widget.head,
            if (order.isNotEmpty)
              RowCard([for (final (i, id) in order.indexed) _row(id, i, _step(i), on: _swaps && i == _to, last: i == order.length - 1)]),
            if (widget.between != null) _shifted(_step(order.length), KeyedSubtree(key: _between, child: widget.between!)),
            if (others.isNotEmpty)
              RowCard([
                for (final (i, id) in others.indexed) _row(id, null, i < came ? _step(order.length) : 0, last: i == others.length - 1),
              ]),
          ],
        ),
        if (lifted != null)
          ValueListenableBuilder(
            valueListenable: _top,
            builder: (_, top, child) =>
                Positioned(top: top, left: SandCard.margin - _beyond, right: SandCard.margin - _beyond, child: child!),
            child: IgnorePointer(child: ExcludeSemantics(child: _raised(lifted))),
          ),
      ],
    );
  }
}

class _Hand extends Drag {
  _Hand(this.move, this.drop);
  final void Function(Offset at) move;
  final void Function({required bool done}) drop;

  @override
  void update(DragUpdateDetails details) => move(details.globalPosition);
  @override
  void end(DragEndDetails details) => drop(done: true);
  @override
  void cancel() => drop(done: false);
}
