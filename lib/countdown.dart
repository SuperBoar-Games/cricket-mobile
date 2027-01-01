/// The clock that runs down to the server's end time. It alone repaints on every frame.
library;

import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'link.dart';
import 'models.dart';
import 'theme.dart';

String clockText(int ms) {
  final s = (ms / 1000).ceil();
  return s < 60 ? '$s' : '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// How a clock looks: a ring in the colours of the page, a disc like the sun for a bar, or the setting sun itself, whose
/// box ends at the horizon.
enum Face { ring, disc, sunset }

class Countdown extends StatefulWidget {
  const Countdown({
    super.key,
    required this.link,
    required this.end,
    this.still = 0,
    this.whole = 0,
    required this.size,
    this.face = Face.ring,
    this.onSecond,
  });
  Countdown.lot(Lot lot, {super.key, required this.link, required this.size, this.face = Face.ring, this.onSecond})
    : end = lot.endsAt,
      still = lot.pausedLeftMs ?? 0,
      whole = lot.phase == 'bidding' ? lot.bidMs : 0;
  final Link link;

  /// Null while the clock is stopped, with [still] milliseconds left.
  final DateTime? end;
  final int still;

  /// How long a full ring lasts, when it is known.
  final int whole;
  final double size;
  final Face face;

  /// Called with each new whole second while the clock runs.
  final void Function(int seconds)? onSecond;

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => _read());
  final _left = ValueNotifier(0);
  int _whole = 1;
  int _second = 0;
  bool _calm = false;

  @override
  void initState() {
    super.initState();
    widget.link.addListener(_start);
    _take();
  }

  int get _now => widget.end == null ? widget.still : widget.link.until(widget.end!);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _calm = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(Countdown old) {
    super.didUpdateWidget(old);
    old.end == widget.end ? _start() : _take();
  }

  void _take() {
    _whole = max(1, max(_now, widget.whole));
    _second = 0;
    _start();
  }

  void _start() {
    if (widget.end != null && !_ticker.isActive) _ticker.start();
    _read();
  }

  void _read() {
    final end = widget.end, left = _now;
    final second = (left / 1000).ceil();
    _left.value = _calm ? second * 1000 : left;
    if (end == null || left == 0) _ticker.stop();
    if (second == _second) return;
    _second = second;
    if (end != null) widget.onSecond?.call(second);
  }

  @override
  void dispose() {
    widget.link.removeListener(_start);
    _ticker.dispose();
    _left.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme, face = widget.face, size = widget.size;
    final light = face != Face.ring || colours.brightness == Brightness.light;
    return Semantics(
      label: widget.end == null ? 'The clock is stopped' : 'Time left',
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(size, face == Face.sunset ? size * _Clock.horizon : size),
          painter: _Clock(
            _left,
            _whole,
            face,
            paused: widget.end == null,
            ink: face == Face.ring ? colours.onSurface : Shade.dark,
            soft: face == Face.ring ? colours.onSurfaceVariant : Shade.softOnSun,
            gauge: face == Face.ring ? colours.primary : Shade.dark,
            low: light ? const Color(0xffa3182a) : Tone.danger,
            scaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15),
          ),
        ),
      ),
    );
  }
}

class _Clock extends CustomPainter {
  _Clock(
    this.left,
    this.whole,
    this.face, {
    required this.paused,
    required this.ink,
    required this.soft,
    required this.gauge,
    required this.low,
    required this.scaler,
  }) : super(repaint: left);
  final ValueNotifier<int> left;
  final int whole;
  final Face face;
  final bool paused;
  final Color ink, soft, gauge, low;
  final TextScaler scaler;

  /// How far down the box of the sunset the horizon is, for its width.
  static const horizon = 100 / 144;

  final _number = TextPainter(textDirection: TextDirection.ltr), _unit = TextPainter(textDirection: TextDirection.ltr);
  int? _drawn;

  @override
  void paint(Canvas canvas, Size size) {
    final ms = left.value, second = (ms / 1000).ceil(), side = size.width, hurry = second <= 3 && !paused;
    final middle = Offset(side / 2, side / 2), share = min(1.0, ms / whole), sunset = face == Face.sunset;
    if (sunset) {
      canvas
        ..clipRect(Offset.zero & size)
        ..drawCircle(middle, side / 2, Paint()..color = const Color(0x40ffe9b0));
      _arc(canvas, middle, side * 0.4375, side / 8, const Color(0x80fff1c9), hurry ? low : null, share);
    }
    if (face != Face.ring) canvas.drawCircle(middle, side * (sunset ? 0.375 : 0.5), Paint()..color = Shade.sun);
    if (face == Face.disc) _arc(canvas, middle, side * 0.455, side / 14, Shade.line, hurry ? low : gauge, share);
    if (face == Face.ring) _arc(canvas, middle, side * 0.46, side / 14, ink.withValues(alpha: 0.14), hurry ? low : gauge, share);
    if (_drawn != second) {
      _drawn = second;
      _number
        ..textScaler = scaler
        ..text = TextSpan(
          text: clockText(ms),
          style: big(
            side *
                (second >= (face == Face.sunset ? 60 : 600)
                    ? 0.28
                    : face == Face.disc && second < 60
                    ? 0.5
                    : 0.34),
            color: hurry ? low : ink,
            height: 1,
          ),
        )
        ..layout();
      final unit = switch (second) {
        // Too small to read. What stands beside the clock says it.
        _ when side < 60 => '',
        _ when paused => 'paused',
        0 => 'Waiting',
        1 => 'second',
        < 60 => 'seconds',
        _ => 'minutes',
      };
      _unit
        ..textScaler = scaler
        ..text = TextSpan(
          text: unit,
          style: TextStyle(fontFamily: 'InstrumentSans', fontSize: max(10, side * (sunset ? 0.095 : 0.15)), color: soft, height: 1.2),
        )
        ..layout();
    }
    final high = _number.height + (_unit.width > 0 ? _unit.height : 0), top = middle.dy - high / 2 - (sunset ? side * 0.1 : 0);
    _number.paint(canvas, Offset(middle.dx - _number.width / 2, top));
    _unit.paint(canvas, Offset(middle.dx - _unit.width / 2, top + _number.height));
  }

  /// The time left, on the [track]. Of the setting sun only what is above the horizon counts.
  void _arc(Canvas canvas, Offset middle, double radius, double wide, Color track, Color? color, double share) {
    final circle = Rect.fromCircle(center: middle, radius: radius);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = wide;
    if (face == Face.sunset) {
      final below = asin((horizon - 0.5) * 2 * middle.dx / radius), way = pi + 2 * below;
      if (share > 0) canvas.drawArc(circle, pi - below, way * share, false, line..color = color ?? track);
      return;
    }
    canvas.drawArc(circle, 0, 2 * pi, false, line..color = track);
    if (share > 0) {
      canvas.drawArc(
        circle,
        -pi / 2,
        2 * pi * share,
        false,
        line
          ..color = color ?? gauge
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_Clock old) =>
      old.paused != paused || old.whole != whole || old.scaler != scaler || old.face != face || old.ink != ink || old.gauge != gauge;
}
