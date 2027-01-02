/// How things move: a few springs, and the parts that use them, so that every page moves alike.
library;

import 'dart:async';
import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'frame.dart';
import 'session.dart';
import 'stumps.dart';
import 'theme.dart';
import 'widgets.dart' show tell;

abstract final class Motion {
  /// Answers a finger.
  static final quick = SpringDescription.withDampingRatio(mass: 1, stiffness: 1400);

  /// Carries a page, a sheet or the menu.
  static final page = SpringDescription.withDampingRatio(mass: 1, stiffness: 420);

  /// Lets go of something: it swings a little past its place.
  static final loose = SpringDescription.withDampingRatio(mass: 1, stiffness: 500, ratio: 0.55);

  /// Something heavy that falls from above and bounces once.
  static final drop = SpringDescription.withDampingRatio(mass: 1, stiffness: 70, ratio: 0.6);

  static const short = Duration(milliseconds: 160), long = Duration(milliseconds: 360);

  /// The phone's setting to remove animations.
  static bool get still => WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
}

extension Sprung on AnimationController {
  /// Goes to [target] from wherever it is, so that it can turn round half way.
  void spring(double target, SpringDescription spring, [double velocity = 0]) {
    if (Motion.still) {
      value = target;
    } else {
      animateWith(SpringSimulation(spring, value, target, velocity, snapToEnd: true, tolerance: _near)).ignore();
    }
  }

  /// Calls [then] when this moves next. Under another page it does not, so a sound waits with its movement.
  void whenMoving(VoidCallback then) {
    void once() {
      removeListener(once);
      then();
    }

    addListener(once);
  }
}

const _near = Tolerance(distance: 0.001, velocity: 0.02);

// ---------- Pressing ----------

/// Gives way under the finger at once, before anyone knows whether it is a tap or a scroll.
class Give extends StatefulWidget {
  const Give(this.child, {super.key, this.on = true, this.by = 0.035});
  final Widget child;
  final bool on;
  final double by;

  @override
  State<Give> createState() => _GiveState();
}

class _GiveState extends State<Give> with SingleTickerProviderStateMixin {
  late final _down = AnimationController.unbounded(vsync: this);
  Offset? _at;

  @override
  void dispose() {
    _down.dispose();
    super.dispose();
  }

  void _free() {
    if (_at == null) return;
    _at = null;
    _down.spring(0, Motion.loose);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (e) {
      if (!widget.on || Motion.still) return;
      _at = e.position;
      _down.spring(1, Motion.quick);
    },
    onPointerMove: (e) => _at != null && (e.position - _at!).distance > kTouchSlop ? _free() : null,
    onPointerUp: (_) => _free(),
    onPointerCancel: (_) => _free(),
    child: AnimatedBuilder(
      animation: _down,
      child: widget.child,
      builder: (_, child) => Transform.scale(scale: 1 - widget.by * _down.value, child: child),
    ),
  );
}

/// A surface to tap. What it opens grows out of it.
class Press extends StatelessWidget {
  const Press({super.key, required this.onTap, required this.child, this.color, this.radius = 14, this.label});
  final VoidCallback? onTap;
  final Widget child;
  final Color? color;
  final double radius;
  final String? label;

  @override
  Widget build(BuildContext context) => Give(
    on: onTap != null,
    Semantics(
      button: onTap != null,
      label: label,
      child: Material(
        color: color ?? Shade.box,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap == null
              ? null
              : () {
                  final box = context.findRenderObject()! as RenderBox;
                  Turn._from = (
                    RRect.fromRectAndRadius(box.localToGlobal(Offset.zero) & box.size, Radius.circular(radius)),
                    color ?? Shade.box,
                  );
                  onTap!();
                  Turn._from = null;
                },
          child: child,
        ),
      ),
    ),
  );
}

// ---------- From page to page ----------

/// Moves a page or a sheet on a spring, and lets the back gesture hold it at any point of its way.
mixin Held<T> on ModalRoute<T> {
  @override
  Duration get transitionDuration => Motion.still ? Duration.zero : Motion.long;

  @override
  Simulation? createSimulation({required bool forward}) =>
      Motion.still ? null : SpringSimulation(Motion.page, controller!.value, forward ? 1 : 0, 0, snapToEnd: true, tolerance: _near);

  // Flutter's own version plays the whole way back once more from the start.
  @override
  void handleCommitBackGesture() {
    final navigator = this.navigator;
    if (isCurrent) navigator?.pop();
    navigator?.didStopUserGesture();
  }

  @override
  void handleCancelBackGesture() {
    if (isCurrent) controller!.spring(1, Motion.page);
    navigator?.didStopUserGesture();
  }
}

/// Every page change. The page grows out of the [Press] that opened it, or else comes in from the right; the back
/// gesture holds it at any point of the same way.
class Turn<T> extends PageRoute<T> with Held<T> {
  Turn(this.page, {super.settings, this.still = false}) : from = still ? null : _from;

  /// Its settings tell the menu which page it is.
  Turn.of(Widget page, {bool still = false})
    : this(
        (_) => page,
        settings: RouteSettings(arguments: page),
        still: still,
      );
  final WidgetBuilder page;

  /// There at once. It leaves like any other.
  final bool still;

  @override
  Duration get transitionDuration => still ? Duration.zero : super.transitionDuration;
  @override
  Duration get reverseTransitionDuration => super.transitionDuration;
  @override
  Simulation? createSimulation({required bool forward}) => still && forward ? null : super.createSimulation(forward: forward);

  /// Where it grows from. Set only while a [Press] calls what it opens, so nothing else can leave a wrong one behind.
  final (RRect, Color)? from;
  static (RRect, Color)? _from;

  /// Lets a page that [go] opens at once grow out of something that is not a [Press].
  static void out(RRect from, Color color, VoidCallback go) {
    _from = (from, color);
    go();
    _from = null;
  }

  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;
  @override
  bool get maintainState => true;

  /// The page below makes room for one from the right, and stays put for one that grows out of it.
  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) => nextRoute is Turn && nextRoute.from == null;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) =>
      Semantics(scopesRoute: true, explicitChildNodes: true, child: page(context));

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) => Back(
    this,
    AnimatedBuilder(
      animation: Listenable.merge([animation, secondaryAnimation]),
      child: child,
      builder: (context, child) {
        final at = animation.value, size = MediaQuery.sizeOf(context), from = this.from;
        // One shape of the tree at all times, or the page would lose its state when it arrives.
        final RRect hole;
        final Offset shift;
        if (from == null) {
          shift = Offset((1 - at) * size.width - 0.2 * secondaryAnimation.value * size.width, 0);
          hole = RRect.fromRectAndRadius(shift & size, Radius.zero);
        } else {
          hole = RRect.lerp(from.$1, RRect.fromRectAndRadius(Offset.zero & size, Radius.zero), at)!;
          shift = Offset(hole.left - 0.2 * secondaryAnimation.value * size.width, hole.top);
        }
        final veil = from == null ? 0.0 : (1 - at * 2.5).clamp(0.0, 1.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              child: at < 1 ? ColoredBox(color: Colors.black.withValues(alpha: 0.5 * at)) : null,
            ),
            // Close to the thing tapped, it gives way to it.
            Opacity(
              opacity: from == null ? 1 : (at * 7).clamp(0, 1),
              child: ClipRRect(
                clipBehavior: at < 1 ? Clip.antiAlias : Clip.none,
                clipper: _Hole(hole),
                child: CustomPaint(
                  foregroundPainter: veil > 0 ? _Veil(hole, from!.$2.withValues(alpha: veil)) : null,
                  child: Transform.translate(offset: shift, child: child),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// Uncovers a page that has no route of its own, out of [from], the way a [Turn] does.
class Grow extends StatelessWidget {
  const Grow(this.at, this.from, {super.key, required this.child});
  final Animation<double> at;

  /// Null once the page is there.
  final (RRect, Color)? from;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: at,
    child: child,
    builder: (context, child) {
      final from = this.from, all = RRect.fromRectAndRadius(Offset.zero & MediaQuery.sizeOf(context), Radius.zero);
      final hole = from == null ? all : RRect.lerp(from.$1, all, at.value)!, veil = (1 - at.value * 2.5).clamp(0.0, 1.0);
      return ClipRRect(
        clipBehavior: from == null ? Clip.none : Clip.antiAlias,
        clipper: _Hole(hole),
        child: CustomPaint(
          foregroundPainter: from == null || veil == 0 ? null : _Veil(hole, from.$2.withValues(alpha: veil)),
          child: child,
        ),
      );
    },
  );
}

class _Hole extends CustomClipper<RRect> {
  const _Hole(this.hole);
  final RRect hole;
  @override
  RRect getClip(Size size) => hole;
  @override
  bool shouldReclip(_Hole old) => old.hole != hole;
}

/// The surface of the thing tapped, over the page that is not ready to be read yet.
class _Veil extends CustomPainter {
  const _Veil(this.hole, this.color);
  final RRect hole;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(hole, Paint()..color = color);
  @override
  bool shouldRepaint(_Veil old) => old.color != color || old.hole != hole;
}

/// Lets the back gesture hold the page: Android tells how far the finger is, on an iPhone the edge is watched here.
class Back extends StatefulWidget {
  const Back(this.route, this.child, {super.key});
  final ModalRoute<dynamic> route;
  final Widget child;

  @override
  State<Back> createState() => _BackState();
}

class _BackState extends State<Back> with WidgetsBindingObserver {
  double _far = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool get _may => widget.route.isCurrent && widget.route.popGestureEnabled && (Frame.around(context)?.answers ?? true);

  @override
  bool handleStartBackGesture(PredictiveBackEvent event) {
    if (event.isButtonEvent || !_may) return false;
    widget.route.handleStartBackGesture(progress: 1 - event.progress);
    return true;
  }

  // Android sends no more than a hint of the way, up to the point where letting go means back.
  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent event) =>
      widget.route.handleUpdateBackGestureProgress(progress: 1 - 0.6 * event.progress);
  @override
  void handleCancelBackGesture() => widget.route.handleCancelBackGesture();
  @override
  void handleCommitBackGesture() => widget.route.handleCommitBackGesture();

  @override
  Widget build(BuildContext context) => defaultTargetPlatform != TargetPlatform.iOS || widget.route is! PageRoute
      ? widget.child
      : Stack(
          children: [
            widget.child,
            if (!widget.route.isFirst)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 24,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragStart: (_) {
                    _far = 0;
                    if (_may) widget.route.handleStartBackGesture(progress: 1);
                  },
                  onHorizontalDragUpdate: (d) {
                    if (!widget.route.popGestureInProgress) return;
                    _far += d.primaryDelta! / MediaQuery.sizeOf(context).width;
                    widget.route.handleUpdateBackGestureProgress(progress: (1 - _far).clamp(0, 1));
                  },
                  onHorizontalDragEnd: (d) {
                    if (!widget.route.popGestureInProgress) return;
                    _far > 0.4 || d.primaryVelocity! > 500
                        ? widget.route.handleCommitBackGesture()
                        : widget.route.handleCancelBackGesture();
                  },
                  onHorizontalDragCancel: () {
                    if (widget.route.popGestureInProgress) widget.route.handleCancelBackGesture();
                  },
                ),
              ),
          ],
        );
}

// ---------- Pulling to refresh ----------

/// Pulling the page down draws the ball back from the stumps. Let go far enough and it runs in: it turns before them
/// until the answer is there and then hits them, or passes them when [refresh] throws.
class Pull extends StatefulWidget {
  const Pull(this.refresh, {super.key, required this.child});
  final Future<void> Function() refresh;
  final Widget child;

  @override
  State<Pull> createState() => _PullState();
}

enum _Run { none, waiting, hit, missed }

class _PullState extends State<Pull> with TickerProviderStateMixin {
  /// The status bar, on a page that reaches up behind it.
  double _top = 0;

  /// What shows above the page that is pulled down.
  Color _ground = Shade.box;
  double get _enough => _top + 84;
  double get _held => _top + 72;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ground = Theme.of(context).scaffoldBackgroundColor;
    // The padding of such a page also holds the buttons over it, between which the ball may pass, and a scaffold takes the
    // status bar out of the view padding: its height is only to be had from the view.
    _top = min(MediaQuery.paddingOf(context).top, MediaQueryData.fromView(View.of(context)).padding.top);
  }

  /// How far the page is down, in pixels.
  late final _down = AnimationController.unbounded(vsync: this);

  /// Runs while the ball or the bails move by themselves: seconds since the finger went, or since the answer.
  late final _time = AnimationController.unbounded(vsync: this);
  late final _physics = _PullPhysics(this);
  var _run = _Run.none;
  bool _armed = false, _finger = false;

  /// Where the ball was let go, and where it was last drawn: the hit takes it up from there.
  double _from = -60, _ball = -60;

  @override
  void dispose() {
    _down.dispose();
    _time.dispose();
    super.dispose();
  }

  void _count() => _time
    ..value = 0
    ..animateWith(_Clock()).ignore();

  void _pull(double by) {
    // Past the point where letting go refreshes, the page gets heavy.
    _down.value += by > 0 && _down.value > _enough ? by * 0.35 : by;
    final armed = _run == _Run.none && _down.value >= _enough;
    if (armed == _armed) return;
    _armed = armed;
    if (armed) {
      context.session.buzz(HapticFeedback.selectionClick);
      _count();
    } else if (_run == _Run.none) {
      _time.stop();
    }
  }

  void _letGo() {
    _finger = false;
    if (_armed) {
      _start().ignore();
    } else {
      _rest();
    }
  }

  void _rest() {
    if (!_finger && _down.value > 0) _down.spring(_run == _Run.waiting && _down.value > _held / 2 ? _held : 0, Motion.page);
  }

  Future<void> _start() async {
    if (_run == _Run.waiting) return;
    _armed = false;
    _run = _Run.waiting;
    context.session.play('pull');
    _count();
    if (!_finger) _down.spring(_held, Motion.page);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.refresh();
      _run = _Run.hit;
    } on Exception catch (e) {
      _run = _Run.missed;
      tell(messenger, '$e', failed: true);
    }
    if (!mounted) return;
    if (_run == _Run.hit) context.session.play('caught');
    _count();
    // The new page is there already: this is only the time in which the ball gets there.
    await Future<void>.delayed(Motion.still ? Duration.zero : const Duration(milliseconds: 180));
    if (!mounted) return;
    _rest();
    await Future<void>.delayed(const Duration(milliseconds: 320));
    if (!mounted || _run == _Run.waiting) return;
    _time.stop();
    _run = _Run.none;
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    customSemanticsActions: {const CustomSemanticsAction(label: 'Refresh'): _start},
    child: Listener(
      onPointerDown: (_) => _finger = true,
      onPointerUp: (_) => _letGo(),
      onPointerCancel: (_) => _letGo(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(child: CustomPaint(painter: _PullPainter(this))),
          AnimatedBuilder(
            animation: _down,
            builder: (_, child) => Transform.translate(offset: Offset(0, _down.value), child: child),
            child: RepaintBoundary(
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(physics: _physics),
                child: widget.child,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Seconds, for as long as nobody stops it.
class _Clock extends Simulation {
  @override
  double x(double time) => time;
  @override
  double dx(double time) => 1;
  @override
  bool isDone(double time) => false;
}

/// Gives what a list cannot use at its top to the page as a whole, so that the page follows the finger by itself, however
/// much stands above the list.
class _PullPhysics extends ClampingScrollPhysics {
  const _PullPhysics(this.pull, {super.parent});
  final _PullState pull;

  @override
  _PullPhysics applyTo(ScrollPhysics? ancestor) => _PullPhysics(pull, parent: buildParent(ancestor));

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) =>
      position.axisDirection == AxisDirection.down || super.shouldAcceptUserOffset(position);

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    if (position.axisDirection != AxisDirection.down) return super.applyPhysicsToUserOffset(position, offset);
    final down = pull._down.value;
    if (offset < 0 && down > 0) {
      final back = clampDouble(-offset, 0, down);
      pull._pull(-back);
      return offset + back;
    }
    final free = clampDouble(position.pixels - position.minScrollExtent, 0, double.infinity);
    if (offset <= free) return offset;
    pull._pull(offset - free);
    return free;
  }
}

class _PullPainter extends CustomPainter {
  _PullPainter(this.pull) : super(repaint: Listenable.merge([pull._down, pull._time]));
  final _PullState pull;

  static const _unit = 1.15;

  @override
  void paint(Canvas canvas, Size size) {
    final down = pull._down.value, top = pull._top, run = pull._run, ground = pull._ground;
    if (down <= top + 1) return;
    canvas.clipRect(Rect.fromLTRB(0, top, size.width, down));
    if (Motion.still) {
      final text = run != _Run.none
          ? 'Refreshing'
          : pull._armed
          ? 'Let go to refresh'
          : 'Pull to refresh';
      final words = TextPainter(
        text: TextSpan(
          text: text,
          style: small.copyWith(fontFamily: 'InstrumentSans', color: stumpsOn(ground)),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      words.paint(canvas, Offset((size.width - words.width) / 2, (top + down - words.height) / 2));
      return words.dispose();
    }
    canvas
      ..translate(size.width / 2 - 36 * _unit, top + min(down - pull._held, 0) + 2)
      ..scale(_unit);
    final t = pull._time.value, far = clampDouble((down - top) / (pull._enough - top), 0, 1.5);
    // Drawn back with the finger, as far as the page is wide at most, and not behind the button over a page without a bar.
    final least = top > 0 ? 36 + (76 - size.width / 2) / _unit : double.negativeInfinity;
    double drawn(double far) => max(struck.dx - 8 - far * size.width / _unit / 3.2, least);
    switch (run) {
      case _Run.none:
        final x = pull._from = pull._ball = drawn(far);
        drawBowled(canvas, ground: ground, ball: Offset(x, struck.dy), spin: x / 5.5, shake: pull._armed ? 7 * sin(t * 70) : 0);
      case _Run.waiting:
        // Reaches the stumps in a fifth of a second, and turns before them.
        final near = Curves.easeOut.transform(clampDouble(t / 0.2, 0, 1));
        pull._ball = lerpDouble(pull._from, struck.dx - 5, near)!;
        drawBowled(canvas, ground: ground, ball: Offset(pull._ball, struck.dy), spin: t * 16, trail: 5 + 9 * (1 - near));
      case _Run.hit:
        final x = lerpDouble(pull._ball, struck.dx, clampDouble(t / 0.05, 0, 1))!;
        drawBowled(canvas, ground: ground, ball: Offset(x, struck.dy), fallen: clampDouble((t - 0.04) / 0.26, 0, 1), trail: 9);
      case _Run.missed:
        final x = pull._ball + t * 1400;
        drawBowled(canvas, ground: ground, ball: Offset(x, struck.dy + 6), spin: x / 5.5, trail: 16);
    }
  }

  @override
  bool shouldRepaint(_PullPainter old) => false;
}

// ---------- Arriving ----------

/// One of a page's parts, which come up one after the other the first time the page is seen, and never again.
class Arrive extends StatefulWidget {
  const Arrive(this.page, this.order, {super.key, required this.child});
  final String page;
  final int order;
  final Widget child;

  static final _seen = <String, DateTime>{};
  static const _window = Duration(milliseconds: 250);

  @override
  State<Arrive> createState() => _ArriveState();
}

class _ArriveState extends State<Arrive> with SingleTickerProviderStateMixin {
  AnimationController? _in;
  Timer? _turn;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now(), first = Arrive._seen.putIfAbsent(widget.page, () => now);
    if (Motion.still || widget.order > 8 || now.difference(first) > Arrive._window) return;
    _in = AnimationController(vsync: this);
    _turn = Timer(Duration(milliseconds: 45 * widget.order), () => _in!.spring(1, Motion.page));
  }

  @override
  void dispose() {
    _turn?.cancel();
    _in?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final come = _in;
    if (come == null) return widget.child;
    return FadeTransition(
      opacity: come,
      child: AnimatedBuilder(
        animation: come,
        child: widget.child,
        builder: (_, child) => Transform.translate(offset: Offset(0, 36 * (1 - come.value)), child: child),
      ),
    );
  }
}

/// The children of an [AnimatedSwitcher] that can come back before they are gone: two bids can take turns within a moment, and
/// two children with one key are an error.
List<Widget> eachOnce(Iterable<Widget> children) => [
  ...{for (final c in children) c.key: c}.values,
];

Widget stacked(Widget? now, List<Widget> before) => Stack(alignment: Alignment.center, children: eachOnce([...before, ?now]));

// ---------- Numbers ----------

/// A number that counts on to its new value. A screen reader hears only where it ends.
class Roll extends StatelessWidget {
  const Roll(this.value, this.text, {super.key, required this.style});
  final int value;
  final String Function(int) text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: IntTween(end: value),
    duration: Motion.still ? Duration.zero : Motion.long,
    curve: Curves.easeOutCubic,
    builder: (_, at, _) => Text(text(at), style: style, semanticsLabel: text(value)),
  );
}
