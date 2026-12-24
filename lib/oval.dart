/// The ground seen from above: its rope, the named places, and the drawing that the field editor and the match share.
/// Metres are from the batter, x towards the off side and y towards the bowler, as the server keeps them.
library;

import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

// Angles from straight down the ground, the off side positive. Without a distance the fielder stands inside the rope.
const places = <String, (String, double, double?)>{
  'slip1': ('First slip', 168, 15),
  'slip2': ('Second slip', 157, 15),
  'gully': ('Gully', 130, 14),
  'sillyPoint': ('Silly point', 72, 6),
  'shortLeg': ('Short leg', -72, 6),
  'point': ('Point', 92, 25),
  'cover': ('Cover', 64, 25),
  'extraCover': ('Extra cover', 42, 25),
  'midOff': ('Mid-off', 17, 26),
  'midOn': ('Mid-on', -17, 26),
  'midwicket': ('Midwicket', -50, 25),
  'squareLeg': ('Square leg', -90, 25),
  'fineLeg': ('Fine leg', -137, 25),
  'shortThird': ('Short third', 140, 25),
  'deepPoint': ('Deep point', 92, null),
  'deepCover': ('Deep cover', 62, null),
  'longOff': ('Long-off', 20, null),
  'longOn': ('Long-on', -20, null),
  'deepMidwicket': ('Deep midwicket', -52, null),
  'deepSquare': ('Deep square leg', -85, null),
  'deepBackwardSquare': ('Deep backward square leg', -110, null),
  'deepFineLeg': ('Deep fine leg', -142, null),
  'thirdMan': ('Third man', 142, null),
};

// Slips stand closer together than two dots can be told apart.
const _drawn = <String, (double, double)>{'slip1': (168, 19), 'slip2': (148, 20), 'gully': (126, 21)};

const pitchLength = 20.12;

/// The colours on the grass and around it.
abstract final class Turf {
  static const grass = Color(0xff5f9e4a), mown = Color(0xff69aa52), strip = Color(0xffe2bd74), rim = Color(0xfff6dfa6);
  static const shadow = Color(0x800b3148), man = Color(0xff343c48), ball = Color(0xffc4352c);
}

/// The ground as the batter at one end sees it.
class Oval {
  Oval(List<num> edge, bool far) {
    for (final (i, r) in edge.indexed) {
      final a = 2 * pi * i / edge.length, x = r * sin(a), y = r * cos(a);
      rope.add(far ? Offset(-x, _crease - y) : Offset(x, y + _crease));
    }
    reach = rope.fold(0.0, (most, p) => max(most, max(p.dx.abs(), p.dy.abs()))) + 4;
    wide = rope.fold(0.0, (most, p) => max(most, (p - middle).distance));
  }

  static const _crease = 9.0, _circle = 27.43;
  final rope = <Offset>[];
  late final double reach;

  /// Where the ground has its centre, from either end, and how far the rope is from there at most.
  static const middle = Offset(0, _crease);
  late final double wide;

  /// How far the rope is in the direction of [to].
  double _until(Offset to) {
    final d = to / to.distance;
    for (final (i, p) in rope.indexed) {
      final e = rope[(i + 1) % rope.length] - p, across = d.dx * e.dy - d.dy * e.dx;
      if (across.abs() < 1e-9) continue;
      final distance = (p.dx * e.dy - p.dy * e.dx) / across, along = (p.dx * d.dy - p.dy * d.dx) / across;
      if (distance > 0 && along >= -1e-9 && along <= 1 + 1e-9) return distance;
    }
    return reach;
  }

  Offset inside(Offset at) {
    if (at.distance < 1) return at;
    final most = _until(at) - 2;
    return at.distance <= most ? at : at * (most / at.distance);
  }

  Offset spot(Object at) {
    if (at is Map) return inside(Offset((at['x'] as num).toDouble(), (at['y'] as num).toDouble()));
    final (_, angle, distance) = places[at]!;
    final (a, d) = _drawn[at] ?? (angle, distance);
    final way = Offset(sin(a * pi / 180), cos(a * pi / 180));
    return way * (d ?? _until(way) - 4);
  }

  /// The named place nearest to [at].
  String nearest(Offset at) => places.keys.reduce((a, b) => (spot(b) - at).distance < (spot(a) - at).distance ? b : a);

  /// Where metres lie on a square drawing of [size], seen from behind the bowler with the off side on the left.
  Offset on(Offset p, Size size) => Offset(reach - p.dx, reach + p.dy) * (size.width / (2 * reach));

  // Kept as pictures, because a match draws them again on every frame under another transform.
  (double, Path, ui.Picture)? _kept;

  (Path, ui.Picture) _at(Size size) {
    if (_kept case (final side, final edge, final turf) when side == size.width) return (edge, turf);
    _kept?.$3.dispose();
    final edge = Path()..addPolygon([for (final p in rope) on(p, size)], true), recorder = ui.PictureRecorder();
    _draw(Canvas(recorder), size, edge);
    final turf = recorder.endRecording();
    _kept = (size.width, edge, turf);
    return (edge, turf);
  }

  void _draw(Canvas canvas, Size size, Path edge) {
    final metre = size.width / (2 * reach), all = (Offset.zero & size).inflate(size.width);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round
      ..color = Shade.cream.withValues(alpha: 0.85);
    canvas
      ..drawRect(
        all,
        Paint()
          // Stripes of ten metres, as the mower leaves them.
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, 20 * metre),
            const [Turf.grass, Turf.grass, Turf.mown, Turf.mown],
            const [0, 0.5, 0.5, 1],
            TileMode.repeated,
          ),
      )
      ..drawPath(edge, line);
    final circle = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromPoints(on(const Offset(_circle, -_circle), size), on(const Offset(-_circle, pitchLength + _circle), size)),
          Radius.circular(_circle * metre),
        ),
      );
    final dashes = Path();
    for (final part in circle.computeMetrics()) {
      for (var at = 0.0; at < part.length; at += 11) {
        dashes.addPath(part.extractPath(at, at + 5), Offset.zero);
      }
    }
    canvas
      ..drawPath(
        dashes,
        line
          ..strokeWidth = 1.5
          ..color = Shade.cream.withValues(alpha: 0.7),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromPoints(on(const Offset(3, -2.5), size), on(const Offset(-3, pitchLength + 2.5), size)),
          const Radius.circular(1.5),
        ),
        Paint()..color = Turf.strip,
      );
    for (final y in const [0.0, pitchLength]) {
      canvas.drawLine(
        on(Offset(1, y), size),
        on(Offset(-1, y), size),
        line
          ..strokeWidth = 2
          ..color = Turf.man,
      );
    }
  }

  /// Grass far beyond the rope, for a view that shows only a part of it. With [glow] the rope lights up in [colour], as after
  /// a boundary.
  void turf(Canvas canvas, Size size, {double glow = 0, Color colour = Shade.gold}) {
    final (edge, turf) = _at(size);
    canvas.drawPicture(turf);
    if (glow <= 0) return;
    for (final (width, alpha) in const [(14.0, 0.3), (7.0, 0.5), (3.0, 1.0)]) {
      canvas.drawPath(
        edge,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = width
          ..color = colour.withValues(alpha: alpha * glow),
      );
    }
  }

  /// The whole ground with the sand around it.
  void paint(Canvas canvas, Size size) {
    final (edge, turf) = _at(size);
    canvas
      ..drawPath(
        edge,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 16
          ..color = Turf.rim,
      )
      ..save()
      ..clipPath(edge)
      ..drawPicture(turf)
      ..restore();
  }
}
