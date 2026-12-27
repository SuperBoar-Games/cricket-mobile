/// One figure of the last days as a line, with the day under the finger told above it.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'scene.dart';
import 'theme.dart';

typedef TrendDay = ({DateTime day, int value});

/// The top of the scale: a round number that is not far above the most.
int roundUp(int most) {
  final ten = pow(10, max(most, 1).toString().length - 1).toInt();
  return max(2, const [1, 2, 4, 6, 8, 10].map((n) => n * ten).firstWhere((n) => n >= most));
}

class Trend extends StatefulWidget {
  const Trend(this.title, this.days, {super.key});
  final String title;

  /// The oldest first, up to today.
  final List<TrendDay> days;

  @override
  State<Trend> createState() => _TrendState();
}

class _TrendState extends State<Trend> {
  int? _at;

  static const _left = 36.0;

  @override
  Widget build(BuildContext context) {
    final days = widget.days, last = days.length - 1, at = min(_at ?? last, last), note = sandText.copyWith(fontSize: 13, height: 1.2);
    String name(int i) => i == last ? 'Today' : MaterialLocalizations.of(context).formatShortMonthDay(days[i].day);
    final most = days.map((d) => d.value).reduce(max);
    return Semantics(
      container: true,
      label: '${widget.title}, the last ${days.length} days: ${days[last].value} today, $most at most',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.title, style: bold.copyWith(color: Shade.dark)),
                        Text(name(at), style: sandText),
                      ],
                    ),
                  ),
                  Text('${days[at].value}', style: big(28, color: Shade.dark)),
                ],
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (_, box) {
                  void point(Offset to) =>
                      setState(() => _at = ((to.dx - _left) / (box.maxWidth - _left - 6) * last).round().clamp(0, last));
                  void leave() => setState(() => _at = null);
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => point(d.localPosition),
                    onHorizontalDragStart: (d) => point(d.localPosition),
                    onHorizontalDragUpdate: (d) => point(d.localPosition),
                    onHorizontalDragEnd: (_) => leave(),
                    onHorizontalDragCancel: leave,
                    child: CustomPaint(
                      size: Size(box.maxWidth, 130),
                      painter: _Line([for (final d in days) d.value], roundUp(most), at, note, MediaQuery.textScalerOf(context)),
                    ),
                  );
                },
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: _left),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(name(0), style: note),
                    Text(name(last), style: note),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Line extends CustomPainter {
  const _Line(this.values, this.top, this.at, this.style, this.scaler);
  final List<int> values;
  final int top, at;
  final TextStyle style;
  final TextScaler scaler;

  @override
  void paint(Canvas canvas, Size size) {
    const left = _TrendState._left;
    Offset to(int i, num value) => Offset(left + (size.width - left - 6) * i / max(1, values.length - 1), size.height * (1 - value / top));
    for (final value in [0, top ~/ 2, top]) {
      final y = to(0, value).dy;
      canvas.drawLine(Offset(left, y), Offset(size.width, y), Paint()..color = Shade.line);
      final words = TextPainter(
        text: TextSpan(text: '$value', style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      words
        ..paint(canvas, Offset(left - 8 - words.width, y - words.height / 2))
        ..dispose();
    }
    final points = [for (final (i, value) in values.indexed) to(i, value)];
    canvas
      ..drawPath(
        Path()..addPolygon([to(0, 0), ...points, to(values.length - 1, 0)], true),
        Paint()..color = Shade.dark.withValues(alpha: 0.1),
      )
      ..drawPath(
        Path()..addPolygon(points, false),
        Paint()
          ..color = Shade.dark
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawCircle(points[at], 7, Paint()..color = SandCard.ground.color!)
      ..drawCircle(points[at], 5, Paint()..color = Shade.dark);
  }

  @override
  bool shouldRepaint(_Line old) => old.values != values || old.at != at || old.style != style || old.scaler != scaler;
}
