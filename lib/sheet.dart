/// What slides up from the bottom: it follows the finger, and can be caught and turned round at any point of its way.
library;

import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'scene.dart' show OnSea;
import 'theme.dart';

Future<T?> openSheet<T>(BuildContext context, Widget sheet) => Navigator.push(context, Rise<T>((_) => sheet));

class Rise<T> extends PopupRoute<T> with Held<T> {
  Rise(this.sheet);
  final WidgetBuilder sheet;

  final _box = GlobalKey();
  VelocityTracker? _speed;

  /// On its way out after a throw. It can still be caught, but no longer keeps anyone from the page below.
  final _leaving = ValueNotifier(false);

  @override
  Color? get barrierColor => const Color(0x99000000);
  @override
  String? get barrierLabel => 'Close';
  @override
  bool get barrierDismissible => true;

  @override
  void install() {
    super.install();
    controller!.addListener(_gone);
  }

  @override
  void dispose() {
    _leaving.dispose();
    super.dispose();
  }

  void _gone() {
    if (!_leaving.value || controller!.value > 0 || !isActive) return;
    _leaving.value = false;
    isCurrent ? navigator!.pop() : navigator!.removeRoute(this);
  }

  double get _height => max(1, _box.currentContext?.size?.height ?? 1);

  /// How far it is from its place, in pixels.
  double get _missing => (1 - controller!.value) * _height;

  bool get _placed => controller!.value == 1;

  void _drag(double by) => controller!.value -= by / _height;

  void _catch(PointerDownEvent e) {
    _speed = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, e.position);
    if (!isCurrent || !controller!.isAnimating) return;
    controller!.stop();
    _leaving.value = false;
  }

  void _letGo(PointerEvent e) {
    if (!isCurrent || controller!.value == 1) return;
    final speed = (_speed?.getVelocity().pixelsPerSecond.dy ?? 0) / _height;
    final out = speed.abs() > 1.2 ? speed > 0 : controller!.value < 0.6;
    _leaving.value = out;
    controller!.spring(out ? 0 : 1, Motion.page, -speed);
  }

  @override
  Widget buildModalBarrier() => ValueListenableBuilder(
    valueListenable: _leaving,
    child: super.buildModalBarrier(),
    builder: (_, leaving, child) => IgnorePointer(ignoring: leaving, child: child),
  );

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final screen = MediaQuery.sizeOf(context).height, top = MediaQuery.viewPaddingOf(context).top;
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: Listener(
        onPointerDown: _catch,
        onPointerMove: (e) => _speed?.addPosition(e.timeStamp, e.position),
        onPointerUp: _letGo,
        onPointerCancel: _letGo,
        child: GestureDetector(
          onVerticalDragUpdate: (d) => _drag(d.primaryDelta!),
          excludeFromSemantics: true,
          child: ConstrainedBox(
            key: _box,
            constraints: BoxConstraints(maxWidth: 640, maxHeight: screen - top - 24),
            child: Material(
              color: Shade.dark,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
              clipBehavior: Clip.antiAlias,
              child: OnSea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: double.infinity,
                      height: 28,
                      child: Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(color: Color(0xff8c7f90), borderRadius: BorderRadius.all(Radius.circular(2))),
                          child: SizedBox(width: 36, height: 4),
                        ),
                      ),
                    ),
                    Flexible(
                      child: ScrollConfiguration(
                        behavior: ScrollConfiguration.of(context).copyWith(physics: _RisePhysics(this)),
                        child: sheet(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) => Back(
    this,
    Align(
      alignment: Alignment.bottomCenter,
      child: SlideTransition(
        position: animation.drive(Tween(begin: const Offset(0, 1), end: Offset.zero)),
        child: RepaintBoundary(child: child),
      ),
    ),
  );
}

/// Gives the sheet what a list in it cannot use at its top, and takes it back first when the finger turns round.
class _RisePhysics extends ClampingScrollPhysics {
  const _RisePhysics(this.sheet, {super.parent});
  final Rise<dynamic> sheet;

  @override
  _RisePhysics applyTo(ScrollPhysics? ancestor) => _RisePhysics(sheet, parent: buildParent(ancestor));

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) =>
      position.axisDirection == AxisDirection.down || super.shouldAcceptUserOffset(position);

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    if (position.axisDirection != AxisDirection.down) return super.applyPhysicsToUserOffset(position, offset);
    if (offset < 0) {
      final back = min(-offset, sheet._missing);
      if (back > 0) sheet._drag(-back);
      return offset + back;
    }
    final free = clampDouble(position.pixels - position.minScrollExtent, 0, double.infinity);
    if (offset <= free) return offset;
    sheet._drag(offset - free);
    return free;
  }

  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) =>
      position.axisDirection == AxisDirection.down && !sheet._placed ? null : super.createBallisticSimulation(position, velocity);
}

/// The title and the content of most sheets, above the keyboard.
class Sheet extends StatelessWidget {
  const Sheet(this.title, this.children, {super.key});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: ListTileTheme.merge(
        contentPadding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            Text(title, style: big(24)),
            ...children,
          ],
        ),
      ),
    ),
  );
}
