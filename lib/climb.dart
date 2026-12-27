/// The dotted way up a mountain of Glory with its numbered steps, on the home page and in the Gullyverse. Each mountain says
/// where its steps stand and how far down its snow lies.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

class Climb {
  const Climb(
    this.steps, {
    required this.snow,
    required this.pale,
    required this.reached,
    required this.dot,
    required this.gap,
    required this.letters,
  });

  /// From the foot to the top.
  final List<Offset> steps;

  /// The pale dots would not be seen above this height.
  final double snow;
  final Color pale, reached;

  /// The radius of a dot, how far they are apart, and how high the numbers are.
  final double dot, gap, letters;

  /// [step] of [count], also between two of them.
  Offset at(double step, int count) {
    final at = (step * (steps.length - 1) / max(1, count - 1)).clamp(0, steps.length - 1).toDouble();
    final i = min(at.floor(), steps.length - 2);
    return Offset.lerp(steps[i], steps[i + 1], at - i)!;
  }

  /// The dots between the steps, up to [own] as the way that is climbed. Of all of them so much is [shown], from 0 to 1.
  void way(Canvas canvas, int count, {int own = -1, double shown = 1}) {
    for (var i = 1; i <= (count - 1) * shown; i++) {
      final a = at(i - 1, count), b = at(i.toDouble(), count), n = (b - a).distance ~/ gap;
      for (var j = 1; j < n; j++) {
        final to = Offset.lerp(a, b, j / n)!;
        canvas.drawCircle(
          to,
          i <= own ? dot * 1.2 : dot,
          Paint()
            ..color = to.dy < snow
                ? Shade.dark
                : i <= own
                ? reached
                : pale,
        );
      }
    }
  }

  /// A step with its [number], in a ring of the radius [r]. With [scale] both grow, to be read on a small mountain.
  void step(Canvas canvas, Offset at, int number, double r, {required bool lit, double scale = 1, double alpha = 1}) {
    canvas
      ..drawCircle(at, r, Paint()..color = pale.withValues(alpha: alpha))
      ..drawCircle(at, r - 2, Paint()..color = (lit ? Shade.gold : Shade.dark).withValues(alpha: alpha));
    final words = TextPainter(
      text: TextSpan(
        text: '$number',
        style: big(letters * scale, color: (lit ? Shade.dark : pale).withValues(alpha: alpha)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    words
      ..paint(canvas, at - Offset(words.width / 2, words.height / 2))
      ..dispose();
  }
}
