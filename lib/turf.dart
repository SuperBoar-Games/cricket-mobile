/// The ground of a match from above, kept as two pictures for one light: the whole of it, and the pitch as close as the view
/// goes. Its colours and sizes are those of the web's match/turf.
library;

import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'oval.dart';
import 'places.dart';
import 'theme.dart';

/// The ground lies back: so much of a metre down the page is seen, and so much of a metre of height.
const flat = 0.82, lift = 0.57;

/// The place of number [i] of many that lie about evenly but in no rows, each side from 0 to 1.
Offset scattered(int i) => Offset(i * 0.7548777 % 1, i * 0.5698403 % 1);

/// From metres to the window that shows them.
class Lens {
  Lens(this.window, this.eye)
    : metre = window.width / eye.wide,
      person = max(max(12, window.width / 19), 1.9 * window.width / eye.wide),
      lies = min(flat, window.height / window.width);
  final Rect window;
  final Eye eye;

  /// The ground lies flatter than its people in a low window, so that all of it fits.
  final double lies;

  /// Pixels of a metre on the ground, and of one of a person, who is drawn bigger than life.
  final double metre, person;

  /// Near the ground a height belongs to a person, and far above it to the ground: from one to the other without a bend.
  Offset on(double x, double y, [double z = 0]) => Offset(
    window.center.dx + (x - eye.x) * metre,
    window.center.dy + (y - eye.y) * metre * lies - lift * (z * metre + (person - metre) * 4 * (1 - exp(-z / 4))),
  );
  Offset at(At p) => on(p.x, p.y, p.z);
}

/// The light of an hour and a sky.
class Daylight {
  Daylight(num hour, num cloud, this.rain, {bool far = false}) {
    final h = hour.toDouble().clamp(_keys.first.$1, _keys.last.$1);
    var i = 0;
    while (i + 2 < _keys.length && _keys[i + 1].$1 < h) {
      i++;
    }
    final a = _keys[i], b = _keys[i + 1], s = (h - a.$1) / (b.$1 - a.$1);
    lamps = a.$4 + (b.$4 - a.$4) * s;
    final dull = (1.1 * cloud - 0.2 + (rain ? 0.4 : 0)).clamp(0.0, 1.0), grey = 0.5 * dull * (1 - 0.6 * lamps);
    middle = Color.lerp(Color.lerp(a.$2, b.$2, s), _grey, grey)!;
    rim = Color.lerp(Color.lerp(a.$3, b.$3, s), _grey, grey)!;
    shade = Offset.lerp(a.$5, b.$5, s)! * (far ? -1 : 1);
    sun = 0.3 * (1 - lamps) * (1 - 0.75 * dull);
  }

  static const _grey = Color(0xffd3dade);
  static const _keys = <(double, Color, Color, double, Offset)>[
    (7, Color(0xfffff1d6), Color(0xffffe9c6), 0, Offset(-1.7, -0.5)),
    (12, Color(0xffffffff), Color(0xffffffff), 0, Offset(0.35, -0.3)),
    (16.5, Color(0xfffff8ea), Color(0xfffff3de), 0, Offset(0.8, -0.4)),
    (18.5, Color(0xffffedd4), Color(0xfff0d9c2), 0.2, Offset(1.15, -0.5)),
    (19.5, Color(0xfffbe8d6), Color(0xffdcc5bf), 0.4, Offset(1.3, -0.55)),
    (21.5, Color(0xffeef3fb), Color(0xff93a5c9), 1, Offset(1.3, -0.55)),
  ];

  final bool rain;

  /// What the colours are multiplied with, in the middle of the ground and at its rim.
  late final Color middle, rim;

  /// How much the floodlights give, and how dark the shadow of the sun is.
  late final double lamps, sun;

  /// Where the shadow of one metre of height falls.
  late final Offset shade;

  /// [c] in this light, [out] from the middle to the rim.
  Color on(Color c, [double out = 0.3]) {
    final l = Color.lerp(middle, rim, out)!;
    return Color.from(alpha: c.a, red: c.r * l.r, green: c.g * l.g, blue: c.b * l.b);
  }
}

class Outfield {
  Outfield(this.edge, this.light, {this.far = false, this.pitch = 'flat', this.soil = 'mixed', this.wear = 0}) {
    final oval = Oval(edge, far);
    _edge = [for (final p in oval.rope) Offset(-p.dx, p.dy)];
    rope = _smooth(_edge);
    whole = 2 * (oval.wide + 4);
  }
  final List<num> edge;
  final Daylight light;
  final bool far;
  final String pitch, soil;
  final double wear;
  late final List<Offset> _edge;
  late final Path rope;

  /// The width of a view that holds all of it.
  late final double whole;

  /// The closest view, and what of the ground is kept as sharp as that.
  static const closest = 30.0, _near = Rect.fromLTRB(-19, -13, 19, 33);

  static const _soils = {
    'red': (Color(0xffdba276), Color(0xffa3522f)),
    'black': (Color(0xffb9a68a), Color(0xff5a4d43)),
    'mixed': (Color(0xffd9b67c), Color(0xff9a6f42)),
  };
  static const _kinds = {'dry': (Color(0xffead7b0), 0.3), 'green': (Color(0xff86ad5a), 0.38), 'sporting': (Color(0xff86ad5a), 0.14)};
  static const _wide = 1.6, _crack = Color(0xff5a4d43);

  double _side = 0;
  ui.Image? _all, _close;

  void dispose() {
    _all?.dispose();
    _close?.dispose();
  }

  static Path _smooth(List<Offset> p) {
    Offset at(int i) => p[(i + p.length) % p.length];
    final path = Path()..moveTo(p.first.dx, p.first.dy);
    for (var i = 0; i < p.length; i++) {
      final a = at(i) + (at(i + 1) - at(i - 1)) / 6, b = at(i + 1) - (at(i + 2) - at(i)) / 6, to = at(i + 1);
      path.cubicTo(a.dx, a.dy, b.dx, b.dy, to.dx, to.dy);
    }
    return path..close();
  }

  static ui.Image _image(double metre, Rect part, void Function(Canvas, double) draw) {
    final recorder = ui.PictureRecorder(), canvas = Canvas(recorder);
    // Whole pixels: a last column that is painted in part would show as a thin line.
    final wide = (part.width * metre).ceil(), high = (part.height * metre * flat).ceil();
    canvas
      ..scale(wide / part.width, high / part.height)
      ..translate(-part.left, -part.top);
    draw(canvas, metre);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(wide, high);
    picture.dispose();
    return image;
  }

  /// The island with its sand, and a little of the sea.
  Rect get _square => Rect.fromCircle(center: Oval.middle, radius: whole / 2 + sand + 1);

  /// The ground as [view] sees it. The two pictures are made once for a width.
  void paint(Canvas canvas, Lens view, double pixels) {
    if (_side != view.window.width) {
      dispose();
      _side = view.window.width;
      _all = _image(_side * pixels / whole, _square, (c, metre) => _draw(c, metre / pixels));
      _close = _image(_side * pixels / closest, _near, (c, metre) => _draw(c, metre / pixels));
    }
    void put(ui.Image image, Rect part) => canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      Rect.fromPoints(view.on(part.left, part.top), view.on(part.right, part.bottom)),
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.drawRect(view.window, Paint()..color = _sea);
    put(_all!, _square);
    if (view.eye.wide < whole * 0.85) put(_close!, _near);
  }

  static const _beyond = Color(0xff548f43), _sea = Color(0xff12526b);

  /// Lines that would be too thin at so many pixels a [metre] are drawn thicker.
  void _draw(Canvas canvas, double metre) {
    final fill = Paint(), line = Paint()..style = PaintingStyle.stroke;
    double least(double metres, double pixels) => max(metres, pixels / metre);
    final all = _square.inflate(40);
    canvas
      ..drawRect(all, fill..color = _sea)
      ..drawCircle(Oval.middle, whole / 2 + sand, fill..color = Turf.rim)
      ..drawCircle(Oval.middle, whole / 2, fill..color = _beyond)
      ..save()
      ..clipPath(rope);
    for (var y = -90.0, i = 0; y < 110; y += 10, i++) {
      canvas.drawRect(Rect.fromLTRB(all.left, y, all.right, y + 10), fill..color = i.isEven ? Turf.grass : Turf.mown);
    }
    // Tufts, so that the grass near the pitch is not one flat colour.
    for (var i = 0; i < 3300; i++) {
      final at = const Offset(-30, -16) + scattered(i).scale(60, 52);
      canvas.drawLine(
        at,
        at + const Offset(0.05, -0.28),
        line
          ..strokeWidth = 0.08
          ..color = i.isEven ? const Color(0x1f2f5a24) : const Color(0x1fe9ffc9),
      );
    }
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: const Offset(0, pitchLength / 2), width: 24, height: 32), const Radius.circular(3)),
        fill..color = const Color(0x477fb865),
      )
      ..restore();
    _strip(canvas, least);
    // Not on the sand and the sea, which go on in the page.
    canvas.drawCircle(
      Oval.middle,
      whole / 2,
      Paint()
        ..blendMode = BlendMode.multiply
        ..shader = ui.Gradient.radial(Oval.middle, whole / 2, [light.middle, light.middle, light.rim], const [0, 0.25, 1]),
    );
  }

  /// The circle, and the rope, which shakes for a moment where a ball touched it so many seconds [since]. They keep their width
  /// while the view moves.
  void paintLines(Canvas canvas, Lens view, [Offset? touched, double since = -1]) {
    final wide = max(0.9, 2 / view.metre), at = view.on(0, 0);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = wide;
    var path = rope;
    if (touched != null && since >= 0 && since < 0.9) {
      final swing = 3.2 * exp(-4 * since) * cos(22 * since);
      path = _smooth([
        for (final (i, p) in _edge.indexed)
          for (final q in [p, Offset.lerp(p, _edge[(i + 1) % _edge.length], 1 / 3)!, Offset.lerp(p, _edge[(i + 1) % _edge.length], 2 / 3)!])
            q + (q - Oval.middle) / (q - Oval.middle).distance * (swing * exp(-pow((q - touched).distance / 7, 2))),
      ]);
    }
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(view.metre, view.metre * view.lies)
      ..drawPath(
        _ring,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 / view.metre
          ..color = light.on(Shade.cream).withValues(alpha: 0.7),
      )
      ..drawPath(path.shift(Offset(0, 0.8 * wide)), line..color = const Color(0x400b3148))
      ..drawPath(path, line..color = light.on(Shade.cream, 0.8))
      ..restore();
  }

  static final _ring = () {
    const r = 27.43;
    final ring = Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-r, -r, r, pitchLength + r), const Radius.circular(r))),
        dashes = Path();
    for (final part in ring.computeMetrics()) {
      for (var at = 0.0; at < part.length; at += 5.3) {
        dashes.addPath(part.extractPath(at, at + 2.4), Offset.zero);
      }
    }
    return dashes;
  }();

  void _strip(Canvas canvas, double Function(double, double) least) {
    final (ground, dark) = _soils[soil] ?? _soils['mixed']!;
    final kind = _kinds[pitch];
    final strip = Rect.fromCenter(center: const Offset(0, pitchLength / 2), width: 3.05 * _wide, height: 22.6);
    final worn = Paint()..color = dark.withValues(alpha: 0.10 + 0.4 * wear);
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(strip, const Radius.circular(0.4)),
        Paint()..color = kind == null ? ground : Color.lerp(ground, kind.$1, kind.$2)!,
      )
      ..save()
      ..clipRect(strip);
    for (final y in const [4.5, 15.6]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(0, y), width: 1.1 * _wide, height: 2.6), worn);
    }
    for (final y in const [-0.4, 20.5]) {
      for (final x in const [-0.7, 0.7]) {
        canvas.drawOval(Rect.fromCenter(center: Offset(x * _wide, y), width: 0.9 * _wide, height: 1.6), worn);
      }
    }
    if (pitch == 'green') {
      for (var i = 0; i < 160; i++) {
        final at = strip.topLeft + scattered(i).scale(strip.width, strip.height);
        canvas.drawOval(Rect.fromCenter(center: at, width: 0.35, height: 0.2), Paint()..color = const Color(0x4d5f9e4a));
      }
    }
    if (pitch == 'dry' || wear > 0.35) {
      final crack = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.05
        ..color = _crack.withValues(alpha: 0.45);
      for (var i = 0; i < 9; i++) {
        final x = (i * 0.618034 % 1 - 0.5) * strip.width * 0.9, y = 1.5 + i * 2.1, side = i.isEven ? 1 : -1;
        canvas.drawPath(
          Path()
            ..moveTo(x, y)
            ..relativeLineTo(0.35 * side, 0.7)
            ..relativeLineTo(-0.3 * side, 0.6)
            ..relativeLineTo(0.45 * side, 0.8),
          crack,
        );
      }
    }
    canvas.restore();
    final crease = Paint()
      ..strokeWidth = least(0.07, 1)
      ..color = Shade.cream.withValues(alpha: 0.9);
    for (final (y, front) in const [(0.0, 1.22), (pitchLength, pitchLength - 1.22)]) {
      final back = y == 0 ? -1.4 : pitchLength + 1.4;
      canvas
        ..drawLine(Offset(-1.32 * _wide, y), Offset(1.32 * _wide, y), crease)
        ..drawLine(Offset(-1.83 * _wide, front), Offset(1.83 * _wide, front), crease);
      for (final x in const [-1.32, 1.32]) {
        canvas.drawLine(Offset(x * _wide, front), Offset(x * _wide, back), crease);
      }
    }
  }
}
