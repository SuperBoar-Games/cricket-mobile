/// The shapes of the game's mark in motion: the menu button, the welcome, and pulling to refresh draw with them.
library;

import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/animation.dart';
import 'package:flutter/rendering.dart';

import 'theme.dart';

/// The menu button, in a box of 24 by 24 as in the web game: at 0 the bails lie on the stumps, at 1 they have come down
/// beside them.
class MenuStumps extends CustomPainter {
  MenuStumps(this.open) : super(repaint: open);
  final Animation<double> open;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final at = open.value, paint = Paint()..color = _cream;
    for (final x in const [5.0, 10.7, 16.4]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, 8, 2.6, 12), const Radius.circular(1.3)), paint);
    }
    paint.color = _sand;
    // Up and out in an arc, with a whole turn on the way to where the web game leaves them.
    final up = 4 * sin(pi * at);
    for (final (x, dx, dy, turn) in const [(8.25, -3.0, -4.0, -40.0 - 360), (15.75, 3.0, -3.0, 25.0 + 360)]) {
      _turned(canvas, Offset(x + dx * at, 5.9 + dy * at - up), turn * at, const Rect.fromLTRB(-3.25, -0.9, 3.25, 0.9), paint);
    }
  }

  @override
  bool shouldRepaint(MenuStumps old) => old.open != open;
}

void _turned(Canvas canvas, Offset at, double degrees, Rect rect, Paint paint) => canvas
  ..save()
  ..translate(at.dx, at.dy)
  ..rotate(degrees * pi / 180)
  ..drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(rect.shortestSide / 2)), paint)
  ..restore();

/// The bell of the messages, made like the stumps, in a box of 24 by 24: its rim is a bail.
class Bell extends CustomPainter {
  const Bell();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final paint = Paint()..color = _cream;
    canvas
      ..drawCircle(const Offset(12, 3.9), 1.5, paint)
      ..drawPath(
        Path()
          ..moveTo(12, 4.2)
          ..cubicTo(8.5, 4.2, 6.7, 6.8, 6.7, 10)
          ..lineTo(6.7, 14.6)
          ..lineTo(17.3, 14.6)
          ..lineTo(17.3, 10)
          ..cubicTo(17.3, 6.8, 15.5, 4.2, 12, 4.2)
          ..close(),
        paint,
      )
      ..drawArc(const Rect.fromLTRB(9.7, 17.2, 14.3, 21.8), 0, pi, true, paint)
      ..drawRRect(RRect.fromLTRBR(4.4, 15.5, 19.6, 17.7, const Radius.circular(1.1)), paint..color = _sand);
  }

  @override
  bool shouldRepaint(Bell old) => false;
}

const _red = Color(0xffc4352c), _cream = Shade.cream, _sand = Shade.gold;

/// A cricket ball, as in the web game's ball.svg.
class LeatherBall extends CustomPainter {
  const LeatherBall();

  static Path _arc(double x) => Path()
    ..moveTo(x, -2)
    ..quadraticBezierTo(x + 7, 32, x, 66);
  static final _seam = _arc(27);
  static final _stitches = Path.from(
    [20.5, 33.5].map(_arc).fold(Path(), (all, arc) {
      final line = arc.computeMetrics().single;
      for (var at = 0.0; at < line.length; at += 5.8) {
        all.addPath(line.extractPath(at, at + 3.2), Offset.zero);
      }
      return all;
    }),
  );
  static final _shade = Path()
    ..moveTo(52, 2)
    ..arcToPoint(const Offset(8, 52), radius: const Radius.circular(34))
    ..lineTo(2, 66)
    ..lineTo(66, 66)
    ..lineTo(66, 2)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final seam = Paint()
      ..style = PaintingStyle.stroke
      ..color = _cream;
    canvas
      ..scale(size.width / 64)
      ..clipPath(Path()..addOval(Rect.fromCircle(center: const Offset(32, 32), radius: 30)))
      ..drawPaint(Paint()..color = _red)
      ..drawPath(_shade, Paint()..color = const Color(0xff9c2622))
      ..translate(32, 32)
      ..rotate(24 * pi / 180)
      ..translate(-32, -32)
      ..drawPath(_seam, seam..strokeWidth = 3)
      ..drawPath(_stitches, seam..strokeWidth = 2.4);
  }

  @override
  bool shouldRepaint(LeatherBall old) => false;
}

/// The colour of stumps that can be seen on [ground].
Color stumpsOn(Color ground) => contrast(Shade.dark, ground) > contrast(_cream, ground) ? Shade.dark : _cream;

/// When the ball hits the stumps, as a part of its way from the bowler's hand to the mark.
const hit = 0.5;

/// How far the ball of the mark is at [u], from the hand at 0 to its rest at 1. It pitches before the tile and comes up into
/// the stumps.
Offset _bowled(double u) {
  const hand = Offset(-78, 8), pitch = Offset(-16, 53), rest = Offset(22.099, 44), first = 0.62;
  if (u < first) {
    final t = u / first;
    return Offset.lerp(hand, pitch, t)! - Offset(0, 16 * sin(pi * t) * (1 - 0.4 * t));
  }
  final t = (u - first) / (1 - first);
  return Offset.lerp(pitch, rest, t)! - Offset(0, 3 * sin(pi * t));
}

/// tool/mark.svg in its box of 64 by 64, sky and all. Drawn, because a picture would not be there in the first frame. At 0
/// the stumps stand and there is no ball yet; at 1 it is the mark.
void drawMark(Canvas canvas, [double at = 1]) {
  const sky = [Color(0xffee7f47), Color(0xfff8c77e), Color(0xfffad797)], radius = 6.8;
  final come = min(1.0, at / hit), after = max(0.0, (at - hit) / (1 - hit));
  // The blow goes through the whole tile.
  final blow = after == 0 ? 0.0 : 2.4 * exp(-5 * after) * sin(26 * after);
  canvas
    ..save()
    ..translate(blow, 0)
    ..drawRRect(
      RRect.fromLTRBR(0, 0, 64, 64, const Radius.circular(16)),
      Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 64), sky, const [0, 0.75, 1]),
    )
    ..save()
    ..translate(3.6, 0);
  _wicket(canvas, Shade.dark, after, 0);
  canvas.restore();
  if (come > 0) {
    final ball = _bowled(come), way = ball - _bowled(max(0, come - 0.04)), heading = after > 0 ? 0.0 : way.direction;
    final line = _line(2.7), long = 1 + 1.8 * (1 - Curves.easeOutCubic.transform(after));
    canvas
      ..translate(ball.dx, ball.dy)
      ..save()
      ..rotate(heading)
      ..drawLine(Offset(-7.3 - 9 * long, -3), const Offset(-7.3, -3), line)
      ..drawLine(Offset(-7.3 - 6 * long, 3), const Offset(-7.3, 3), line)
      ..restore()
      ..drawCircle(Offset.zero, radius, Paint()..color = _red)
      ..clipPath(Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: radius)))
      ..rotate(24 * pi / 180 - 9 * (1 - come))
      ..drawPath(_markSeam, _line(1.7));
  }
  canvas.restore();
}

Paint _line(double width) => Paint()
  ..style = PaintingStyle.stroke
  ..color = _cream
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round;

/// Where the ball comes to rest against the stumps.
const struck = Offset(21, 44);

/// The mark as it moves, on a [ground] of its own instead of the sky, in the same box. [fallen] goes from standing stumps at 0
/// to the mark at 1; [shake] moves the bails a little; the ball lies at [ball], turned by [spin], with a [trail] as long as
/// it is fast. On a red [ground] it needs a [rim] to be seen.
void drawBowled(
  Canvas canvas, {
  required Color ground,
  bool rim = false,
  double fallen = 0,
  double shake = 0,
  required Offset ball,
  double spin = 0,
  double trail = 0,
}) {
  _wicket(canvas, stumpsOn(ground), fallen, shake);
  if (trail > 0) {
    final line = _line(2.6);
    canvas
      ..drawLine(ball + const Offset(-6.7, -3), ball + Offset(-6.7 - trail, -3), line)
      ..drawLine(ball + const Offset(-6.7, 3), ball + Offset(-4.7 - trail, 3), line);
  }
  if (rim) canvas.drawCircle(ball, 6.6, Paint()..color = _cream);
  canvas
    ..drawCircle(ball, 5.5, Paint()..color = _red)
    ..save()
    ..translate(ball.dx, ball.dy)
    ..rotate(spin)
    ..drawPath(_seam, _line(1.6))
    ..restore();
}

/// The mark without its sky, broken wicket and ball, standing on [ground] in a box of 64 by 52.
void drawBroken(Canvas canvas, Color ground, {bool sky = false}) {
  final ink = stumpsOn(ground), line = _line(2.7)..color = sky ? _cream : ink;
  canvas
    ..translate(0, -6)
    ..drawOval(const Rect.fromLTRB(10, 51.6, 60, 56.4), Paint()..color = ink.withValues(alpha: 0.14))
    ..drawLine(const Offset(4, 41), const Offset(13, 41), line)
    ..drawLine(const Offset(7, 47), const Offset(13, 47), line)
    ..save()
    ..translate(3.6, 0);
  _wicket(canvas, ink, 1, 0);
  canvas
    ..restore()
    ..translate(15.3, 37.2);
  const LeatherBall().paint(canvas, const Size.square(13.6));
}

void _wicket(Canvas canvas, Color colour, double fallen, double shake) {
  final paint = Paint()..color = colour;
  final lean = Curves.easeOutBack.transform(min(1, fallen * 2.2));
  for (final (x, top, degrees) in const [(26.0, 26.0, 0.0), (33.5, 25.0, 10.0), (41.0, 26.0, 4.0)]) {
    _turned(canvas, Offset(x + 2.5, 54), degrees * lean, Rect.fromLTRB(-2.5, top - 54, 2.5, 0), paint);
  }
  final fly = Curves.easeOutCubic.transform(min(1, fallen * 1.3)), up = 9 * sin(pi * min(1, fallen * 1.3));
  for (final (from, to, turn, side) in const [
    (Offset(30, 23.2), Offset(27.5, 12.8), -40.0 - 360, 1),
    (Offset(42, 23.2), Offset(45.5, 16.8), 18.0 + 360, -1),
  ]) {
    _turned(
      canvas,
      Offset.lerp(from, to, fly)! - Offset(0, up),
      turn * fly + shake * side,
      const Rect.fromLTRB(-5.5, -1.8, 5.5, 1.8),
      paint,
    );
  }
}

final _seam = Path()
  ..moveTo(-1.6, -4.4)
  ..relativeCubicTo(1.2, 2.6, 1.2, 6.2, 0, 8.8);
final _markSeam = Path()
  ..moveTo(-0.816, -7.48)
  ..quadraticBezierTo(2.856, 0, -0.816, 7.48);
