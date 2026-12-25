/// The waves that rise here and there on the sea of the map, curl over and sink again. They run the way they curl.
library;

import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'sea.dart';

/// The wave of one field of the sea. It rises again and again, each time somewhere else in its field, and rests in between.
/// What is its own is worked out once: [_own] gives the same numbers for it every time.
class _Wave {
  _Wave(this.i);
  final int i;

  double _own(int k) => (sin(i * 127.1 + k * 311.7) * 43758.5453) % 1;

  late final lasts = 7.5 + 3 * _own(1), start = _own(2);

  int? _turn;
  double _k = 0;
  Rect _field = Rect.zero;

  /// Where it stands in this life, in units, how high and wide it gets and which way it runs. None while it rests.
  ({Offset at, double high, double wide, bool left})? spot;

  /// [clear] tells whether a place is free of words and islands, and [deep] how far down the sea it is, from 0 to 1.
  void settle(int turn, double k, Rect field, double Function(double y) deep, bool Function(Rect place) clear) {
    if (turn == _turn && k == _k && field == _field) return;
    _turn = turn;
    _k = k;
    _field = field;
    spot = null;
    double chance(int n) => _own(200 + 20 * (turn % 97) + n);
    if (chance(0) < 0.4) return;
    final left = chance(1) < 0.4, size = 0.85 + 0.3 * chance(2);
    for (var n = 3; n < 19; n += 2) {
      final at = Offset(field.left + field.width * chance(n), field.top + field.height * chance(n + 1));
      final high = (11 + 22 * deep(at.dy)) * size, wide = 2.3 * high;
      final (back, front) = (0.1 * wide + 15, 1.36 * wide + 15);
      if (!clear(Rect.fromLTRB(at.dx - (left ? front : back), at.dy - high - 4, at.dx + (left ? back : front), at.dy + 0.3 * high))) {
        continue;
      }
      spot = (at: at, high: high, wide: wide, left: left);
      return;
    }
  }

  /// Brush strokes along its back: where on it, how long and how slanted.
  late final strokes = [
    for (var k = 0; k < 9; k++)
      if (0.30 + 0.66 * k / 8 + 0.05 * (_own(20 + k) - 0.5) case final at)
        (light: k % 3 == 1, at: at, long: 0.45 + 0.5 * _own(30 + k), slant: 0.10 * (1 - at) + 0.02 + 0.08 * _own(40 + k)),
  ];

  /// Flakes of foam from the lip down the back.
  late final flakes = [for (var k = 0; k < 22; k++) (at: k / 21, size: (1 + 3.3 * k / 21) * (0.8 + 0.45 * _own(50 + k)))];

  /// What drips where it curls over: from where, which way, and the drop at the end.
  late final drips = [
    for (var k = 0; k < 8; k++)
      if (((20 + 95 * k / 7 + 24 * (_own(80 + k) - 0.5)) * pi / 180, 0.16 + 0.11 * _own(90 + k)) case (final angle, final long))
        (
          at: 0.25 + 0.75 * k / 7,
          end: Offset(cos(angle), sin(angle)) * long,
          bend: Offset(cos(angle - 0.5), sin(angle - 0.5)) * long * 0.7,
          drop: Offset(1 + 3 * _own(100 + k), 4 * _own(110 + k)),
          size: (0.5 + 0.6 * _own(120 + k)) / 24,
        ),
  ];
}

abstract final class Breakers {
  /// How large a field is, in units, and how many there are at most: on a larger sea they grow.
  static const _field = Size(92, 58), _most = 56;
  static final _all = <_Wave>[];

  // The outline of a wave one wide and one high, as points of curves: as a hump, and curled over. Its back, lip, hollow and foot.
  static const _hump = [
    0.0, 0.0, 0.34, -0.06, 0.50, -0.88, 0.74, -0.92, 0.84, -0.92, 0.92, -0.72, 0.97, -0.50, //
    1.0, -0.40, 1.02, -0.30, 1.08, -0.16, 1.14, -0.04, 1.24, 0.0, 1.36, 0.02,
  ];
  static const _curl = [
    0.0, 0.0, 0.34, -0.06, 0.52, -0.98, 0.84, -1.0, 1.0, -1.0, 1.10, -0.80, 1.06, -0.56, //
    1.0, -0.76, 0.80, -0.52, 1.0, -0.16, 1.08, -0.03, 1.22, 0.0, 1.36, 0.02,
  ];

  /// A wave one high, from its top into the water.
  static final _waters = [
    for (final (top, low) in const [
      (Color(0xff438f9f), Color(0xff1f6480)),
      (Color(0xff377f95), Color(0xff1a5774)),
      (Color(0xff5a9ca6), Color(0xff256b84)),
    ])
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, -1),
          const Offset(0, 0.3),
          [top, low, low.withValues(alpha: 0.9), low.withValues(alpha: 0)],
          const [0, 0.52, 0.76, 1],
        ),
  ];
  static final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  static const _foam = Color(0xffa6cfd2), _dark = Color(0xff17506f), _light = Color(0xff6fabb5);
  static final _white = Paint()..color = _foam;

  /// Used again for each wave.
  static final _points = List.filled(_hump.length, 0.0), _path = Path(), _other = Path();

  /// The point [t] of the curve that begins with the point [i] of the outline.
  static Offset _on(int i, double t) {
    final p = _points, u = 1 - t, a = u * u * u, b = 3 * t * u * u, c = 3 * t * t * u, d = t * t * t, j = 2 * i;
    return Offset(a * p[j] + b * p[j + 2] + c * p[j + 4] + d * p[j + 6], a * p[j + 1] + b * p[j + 3] + c * p[j + 5] + d * p[j + 7]);
  }

  static double _step(double from, double to, double x) {
    final u = ((x - from) / (to - from)).clamp(0.0, 1.0);
    return u * u * (3 - 2 * u);
  }

  /// The words on the sea, and the islands without their edge, behind which a wave may pass. In units.
  static List<Rect> _taken(Size size, double k, Places at) {
    Rect units(Rect r) => Rect.fromLTRB(r.left / k, r.top / k, r.right / k, r.bottom / k);
    final wide = at.wide / k, side = (size.width - at.wide) / 2 / k, step = (wide - 30) / at.columns, friends = at.friends / k;
    return [
      if (at.title.height > 0) units(at.title).inflate(4),
      units(at.words).inflate(4),
      for (final row in {at.upper, at.lower})
        for (var c = 0; c < at.columns; c++)
          Rect.fromCenter(center: Offset(side + 15 + step * (c + 0.5), row / k + 5), width: 60, height: 78),
      Rect.fromLTRB(side + 20, friends - 50, side + 180, friends + 40),
    ];
  }

  static void paint(Canvas canvas, Size size, double k, Places at) {
    final t = tide.value, top = at.shore / k + 14, wide = size.width / k, deep = size.height / k + 6 - top;
    if (deep < 20) return;
    final large = max(1.0, sqrt(wide * deep / (_field.width * _field.height * _most)));
    final columns = max(2, (wide / _field.width / large).round()), rows = max(1, (deep / _field.height / large).round());
    final field = Size(wide / columns, deep / rows), taken = _taken(size, k, at);
    for (var i = 0; i < rows * columns; i++) {
      if (i == _all.length) _all.add(_Wave(i));
      final wave = _all[i], life = t / wave.lasts + wave.start, u = life % 1, up = _step(0, 0.42, u) * (1 - _step(0.74, 1, u));
      wave.settle(
        life.floor(),
        k,
        Offset(i % columns * field.width, top + i ~/ columns * field.height) & field,
        (y) => (y - top) / deep,
        (place) => !taken.any(place.overlaps),
      );
      final spot = wave.spot;
      if (spot == null || up < 0.04) continue;
      final way = spot.left ? -1 : 1, x = spot.at.dx + way * (30 * u - 15);
      canvas
        ..save()
        ..translate(x * k, (spot.at.dy + 0.6 * swell(x, spot.at.dy - top, t)) * k)
        ..scale(way * k, k);
      _wave(
        canvas,
        wave,
        spot.high,
        spot.wide * (0.86 + 0.14 * up),
        spot.high * up,
        _step(0.24, 0.62, u),
        _step(0.20, 0.50, u) * _step(0.20, 0.80, up),
      );
      canvas.restore();
    }
  }

  static void _wave(Canvas canvas, _Wave wave, double full, double w, double h, double curl, double foam) {
    final p = _points, body = _path..reset();
    for (var j = 0; j < p.length; j++) {
      p[j] = _hump[j] + (_curl[j] - _hump[j]) * curl;
    }
    body.moveTo(0, 0);
    for (var j = 2; j < p.length; j += 6) {
      body.cubicTo(p[j], p[j + 1], p[j + 2], p[j + 3], p[j + 4], p[j + 5]);
    }
    body
      ..cubicTo(1.1, 0.30, 0.3, 0.34, -0.16, 0.05)
      ..quadraticBezierTo(-0.06, 0.04, 0, 0)
      ..close();
    canvas
      ..save()
      ..scale(w, h)
      ..drawPath(body, _waters[wave.i % 3])
      ..restore();

    final dark = _path..reset(), light = _other..reset();
    for (final s in wave.strokes) {
      final a = _on(0, s.at), down = min(a.dy + s.long, 0.10);
      (s.light ? light : dark)
        ..moveTo(a.dx * w, (a.dy + 0.05) * h)
        ..quadraticBezierTo((a.dx - 0.03) * w, (a.dy + down) / 2 * h, (a.dx + s.slant) * w, down * h);
    }
    _line.strokeWidth = 0.5 + 0.022 * full;
    canvas
      ..drawPath(dark, _line..color = _dark)
      ..drawPath(light, _line..color = _light);
    if (foam < 0.05) return;

    final white = _path..reset(), size = full / 34 * foam;
    void flake(double x, double y, double r) => white.addOval(Rect.fromCircle(center: Offset(x, y), radius: r));
    for (final f in wave.flakes) {
      final r = f.size * size * ((foam * 1.6 - 1 + f.at) / 0.6).clamp(0.0, 1.0);
      if (r <= 0.1) continue;
      final a = f.at < 0.7 ? _on(0, 0.42 + 0.58 * f.at / 0.7) : _on(3, (f.at - 0.7) / 0.3);
      flake(a.dx * w, a.dy * h, r);
    }
    final reach = curl * foam;
    if (reach <= 0.1) return canvas.drawPath(white, _white);
    final drip = _other..reset();
    for (final d in wave.drips) {
      final on = _on(3, d.at), a = Offset(on.dx * w, on.dy * h), end = a + d.end * reach * full, bend = a + d.bend * reach * full;
      drip
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo(bend.dx, bend.dy, end.dx, end.dy);
      final drop = end + (d.drop + Offset(0, 5 * max(0, curl - 0.6))) * reach;
      flake(drop.dx, drop.dy, d.size * reach * full);
    }
    canvas
      ..drawPath(white, _white)
      ..drawPath(
        drip,
        _line
          ..strokeWidth = full / 17 * reach
          ..color = _foam,
      );
  }
}
