/// The controls that a theme alone cannot give the game's look: the arrow, the tick, and the list that drops from a field.
/// The others are dressed in theme.dart.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'theme.dart';

/// Points down beside what can be opened, and turns up when it is [open].
class Arrow extends StatelessWidget {
  const Arrow(this.open, {super.key});
  final bool open;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedRotation(
      turns: open ? 0.5 : 0,
      duration: Motion.still ? Duration.zero : Motion.short,
      curve: Curves.easeOutCubic,
      child: CustomPaint(size: const Size.square(24), painter: _Chevron(theme.colorScheme.primary, theme.colorScheme.onPrimary)),
    );
  }
}

class _Chevron extends CustomPainter {
  const _Chevron(this.disc, this.line);
  final Color disc, line;

  static final _way = Path()
    ..moveTo(7.5, 10.2)
    ..lineTo(12, 14.7)
    ..lineTo(16.5, 10.2);

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..drawCircle(size.center(Offset.zero), 12, Paint()..color = disc)
    ..drawPath(
      _way,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

  @override
  bool shouldRepaint(_Chevron old) => old.disc != disc || old.line != line;
}

/// Says yes or no to one of a list.
class Tick extends StatelessWidget {
  const Tick(this.on, this.change, {super.key, required this.label});
  final bool on;

  /// Without it the tick is grey, as when no more can be chosen.
  final VoidCallback? change;
  final String label;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: change == null ? 0.45 : 1,
    child: Transform.scale(
      scale: 24 / Checkbox.width,
      child: Checkbox(value: on, onChanged: change == null ? null : (_) => change!(), semanticLabel: label),
    ),
  );
}

/// One of a list, by its words.
class Pick<T> extends StatefulWidget {
  const Pick(this.value, this.choices, this.pick, {super.key, this.label, this.notes = const {}, this.sign = false});
  final T value;

  /// A small sign for the line under a title, in place of a field.
  final bool sign;
  final Map<T, String> choices;
  final Map<T, String> notes;
  final String? label;
  final void Function(T)? pick;

  @override
  State<Pick<T>> createState() => _PickState<T>();
}

class _PickState<T> extends State<Pick<T>> {
  final _field = GlobalKey(), _focus = FocusNode();
  bool _open = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _drop() async {
    // Otherwise the keyboard of a text field comes back when the list closes.
    if (!_focus.hasFocus) FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _open = true);
    final navigator = Navigator.of(context);
    final chosen = await navigator.push(_Drop<T>(_field, widget, InheritedTheme.capture(from: context, to: navigator.context)));
    if (!mounted) return;
    setState(() => _open = false);
    if (chosen != null) widget.pick?.call(chosen.$1);
  }

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme, on = widget.pick != null;
    if (widget.sign) {
      return Semantics(
        button: true,
        expanded: _open,
        label: widget.label,
        child: GestureDetector(
          key: _field,
          behavior: HitTestBehavior.opaque,
          onTap: _drop,
          child: DecoratedBox(
            decoration: BoxDecoration(color: colours.primary, borderRadius: const BorderRadius.all(Radius.circular(99))),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(11, 2, 5, 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.choices[widget.value] ?? '',
                    style: TextStyle(fontSize: 13.5, height: 1.4, fontWeight: FontWeight.w600, color: colours.onPrimary),
                  ),
                  Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: colours.onPrimary),
                ],
              ),
            ),
          ),
        ),
      );
    }
    final field = MergeSemantics(
      child: Semantics(
        button: true,
        enabled: on,
        expanded: _open,
        child: Opacity(
          opacity: on ? 1 : 0.45,
          child: InkWell(
            key: _field,
            focusNode: _focus,
            borderRadius: fieldCorners,
            onTap: on ? _drop : null,
            child: InputDecorator(
              isFocused: _open,
              decoration: const InputDecoration(contentPadding: EdgeInsets.fromLTRB(14, 14, 12, 14)),
              child: Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: Text(
                      widget.choices[widget.value] ?? '',
                      // Larger, the field takes the page from what is chosen for.
                      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5),
                      style: TextStyle(fontSize: 16, height: 1.5, fontWeight: FontWeight.w500, color: colours.onSurface),
                    ),
                  ),
                  Arrow(_open),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final label = widget.label;
    if (label == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text(
          label,
          style: small.copyWith(color: colours.onSurfaceVariant, fontWeight: FontWeight.w500),
        ),
        field,
      ],
    );
  }
}

/// The list of a [Pick]. A route of its own, so that going back closes it and not the page.
class _Drop<T> extends PopupRoute<(T,)> {
  _Drop(this.field, this.pick, this.themes);
  final GlobalKey field;
  final Pick<T> pick;
  final CapturedThemes themes;

  @override
  Color? get barrierColor => null;
  @override
  String get barrierLabel => 'Close';
  @override
  bool get barrierDismissible => true;
  @override
  Duration get transitionDuration => Motion.still ? Duration.zero : Motion.short;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) =>
      themes.wrap(_List<T>(field, pick, CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)));
}

class _List<T> extends StatefulWidget {
  const _List(this.field, this.pick, this.open);
  final GlobalKey field;
  final Pick<T> pick;
  final CurvedAnimation open;

  @override
  State<_List<T>> createState() => _ListState<T>();
}

class _ListState<T> extends State<_List<T>> {
  final _chosen = GlobalKey(), _scroll = ScrollController();
  Rect _at = Rect.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chosen.currentContext case final chosen?) Scrollable.ensureVisible(chosen, alignment: 0.5).ignore();
    });
  }

  @override
  void dispose() {
    widget.open.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Rect _find() {
    if (widget.field.currentContext?.findRenderObject() case final RenderBox box when box.attached) {
      return box.localToGlobal(Offset.zero, ancestor: Navigator.of(context).context.findRenderObject()) & box.size;
    }
    return _at;
  }

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme, media = MediaQuery.of(context);
    _at = _find();
    // The field moves while the keyboard goes, and only this frame's layout tells where to.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _find() != _at) setState(() {});
    });
    return CustomSingleChildLayout(
      delegate: _Beside(_at, media.padding.top + 8, max(media.padding.bottom, media.viewInsets.bottom) + 8, widget.pick.choices.length),
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: widget.pick.label ?? 'Choices',
        child: Material(
          color: Around.of(context).menu,
          elevation: 6,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: fieldCorners,
            side: BorderSide(color: colours.primary, width: 2),
          ),
          child: SizeTransition(
            sizeFactor: widget.open,
            alignment: Alignment.topCenter,
            child: Scrollbar(
              controller: _scroll,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.all(6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [for (final MapEntry(key: id, value: text) in widget.pick.choices.entries) _row(colours, id, text)],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(ColorScheme colours, T id, String text) {
    final chosen = id == widget.pick.value, ink = chosen ? colours.onPrimary : colours.onSurface;
    return Semantics(
      key: chosen ? _chosen : null,
      button: true,
      selected: chosen,
      child: Material(
        color: chosen ? colours.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          autofocus: chosen,
          focusColor: ink.withValues(alpha: 0.16),
          onTap: () => Navigator.pop(context, (id,)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    text,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: ink),
                  ),
                  if (widget.pick.notes[id] case final note?)
                    Text(note, style: tiny.copyWith(color: chosen ? ink : colours.onSurfaceVariant)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// As wide as the field, 8 below it, or above it where there is more room.
class _Beside extends SingleChildLayoutDelegate {
  const _Beside(this.field, this.top, this.bottom, this.rows);
  final Rect field;
  final double top, bottom;
  final int rows;

  static const _gap = 8.0, _least = 150.0;

  (bool, double) _side(Size page) {
    final below = page.height - bottom - field.bottom - _gap, above = field.top - top - _gap;
    final down = below >= min(rows * 48.0 + 12, 260) || below >= above;
    return (down, max(0, min(440, down ? below : above)));
  }

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(minWidth: max(field.width, _least), maxWidth: max(field.width, _least), maxHeight: _side(constraints.biggest).$2);

  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      Offset(field.left, _side(size).$1 ? field.bottom + _gap : field.top - _gap - childSize.height);

  @override
  bool shouldRelayout(_Beside old) => old.field != field || old.top != top || old.bottom != bottom || old.rows != rows;
}
