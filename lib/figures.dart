/// The people of a match, the wickets and the ball as one sees them from high up. Each is a few strokes between the places of
/// hands, feet, hips and head; what somebody does only moves those.
library;

import 'dart:math';
import 'dart:ui' show PointMode;

import 'package:material_ui/material_ui.dart';

import 'kit.dart';
import 'oval.dart';
import 'places.dart';
import 'theme.dart';
import 'turf.dart';

/// Metres from the feet: to the front, to the right hand and up.
typedef _Spot = (double, double, double);

_Spot _mix(_Spot a, _Spot b, double t) => (a.$1 + (b.$1 - a.$1) * t, a.$2 + (b.$2 - a.$2) * t, a.$3 + (b.$3 - a.$3) * t);

/// The feet, the hips, the middle between the shoulders, the hands and the end of the bat; first the right one, then the left.
class _Pose {
  _Pose({
    this.feet = const ((0, 0.13, 0), (0, -0.13, 0)),
    this.hip = const (0, 0, 0.9),
    this.chest = const (0, 0, 1.4),
    this.hands = const ((0.08, 0.3, 0.86), (0.08, -0.3, 0.86)),
    this.bat,
    this.twist = 0,
  });
  final (_Spot, _Spot) feet, hands;
  final _Spot hip, chest;
  final _Spot? bat;

  /// How far the shoulders are turned to the right against the feet.
  final double twist;

  static final _still = _Pose();
  static final _guard = _Pose(hands: const ((0.12, 0.3, 0.86), (0.08, -0.3, 0.86)), bat: const (0.3, 0.42, 0.06));
  static final _ready = _Pose(
    feet: const ((0, 0.27, 0), (0, -0.27, 0)),
    hip: const (-0.1, 0, 0.7),
    chest: const (0.24, 0, 1.12),
    hands: const ((0.5, 0.13, 0.6), (0.5, -0.13, 0.6)),
  );
  static final _squat = _Pose(
    feet: const ((0.05, 0.25, 0), (0.05, -0.25, 0)),
    hip: const (-0.12, 0, 0.42),
    chest: const (0.12, 0, 0.88),
    hands: const ((0.46, 0.09, 0.34), (0.46, -0.09, 0.34)),
  );

  factory _Pose.of(Someone p) {
    final t = p.part;
    return switch (p.act) {
      Act.stand => _sign(p),
      Act.ready => _ready,
      Act.keep => _squat,
      Act.run => _run(t, p.pace, bat: p.role == Role.bat),
      Act.bowl || Act.throws => _bowl(t),
      Act.take => _take(t.clamp(0, 1), p.high),
      Act.down => _kneel(t),
      Act.dive => _dive(t, p.high),
      Act.appeal => _sign(p, const (0.5, 0.26, 1.85), const (0.5, -0.26, 1.85)),
      Act.cheer => _sign(p, const (0.1, 0.42, 2.1), const (0.1, -0.42, 1.95)),
      Act.out => _sign(p, const (0.1, 0.44, 2.2)),
      Act.six => _sign(p, const (0.02, 0.4, 2.2), const (0.02, -0.4, 2.2)),
      Act.four => _sign(p, const (0.5, -0.05, 1.1)),
      Act.wide => _sign(p, const (0, 0.82, 1.38), const (0, -0.82, 1.38)),
      final shot => _stroke(shot, t),
    };
  }

  /// Someone who stands and only lifts the hands to where they show something.
  static _Pose _sign(Someone p, [_Spot? right, _Spot? left]) {
    final still = p.role == Role.bat ? _guard : _still, t = p.part.clamp(0.0, 1.0);
    if (right == null) return still;
    final (r, l) = still.hands;
    return _Pose(hands: (_mix(r, right, t), left == null ? l : _mix(l, left, t)), bat: still.bat);
  }

  static _Pose _run(double t, double pace, {required bool bat}) {
    final s = sin(2 * pi * t) * min(1, 0.35 + pace / 6), c = cos(2 * pi * t);
    return _Pose(
      feet: ((0.46 * s, 0.09, 0.3 * max(0, c)), (-0.46 * s, -0.09, 0.3 * max(0, -c))),
      hip: const (0, 0, 0.88),
      chest: const (0.2, 0, 1.34),
      hands: ((0.2 - 0.36 * s, 0.27, 1.0), (0.2 + 0.36 * s, -0.27, 1.0)),
      bat: bat ? (0.75 - 0.3 * s, 0.42, 0.55) : null,
      twist: 0.25 * s,
    );
  }

  /// The arm comes over once; the hand lets go at its highest.
  static _Pose _bowl(double t) {
    final turn = (t - 0.5) * 5.4, step = ((t - 0.1) / 0.4).clamp(0.0, 1.0), after = ((t - 0.5) / 0.5).clamp(0.0, 1.0);
    final lean = -0.12 + 0.24 * step + 0.34 * after;
    return _Pose(
      feet: (_mix((-0.1, 0.1, 0.25), (-0.36, 0.14, 0.05), step), _mix((0.1, -0.1, 0.35), (0.5, -0.1, 0), step)),
      hip: (0.02, 0, 0.88 - 0.1 * after),
      chest: (lean, 0, 1.4 - 0.22 * after),
      hands: ((lean + 0.66 * sin(turn), 0.24, 1.4 - 0.2 * after + 0.62 * cos(turn)), (lean + 0.45 - 0.7 * step, -0.26, 1.95 - 1.05 * step)),
      twist: 0.7 - 1.3 * step,
    );
  }

  static _Pose _take(double t, double high) {
    final low = ((1.1 - high) / 1.1).clamp(0.0, 1.0) * t, hand = 0.86 + (high - 0.86) * t;
    return _Pose(
      feet: ((0.12 * low, 0.2, 0), (-0.12 * low, -0.2, 0)),
      hip: (-0.22 * low, 0, 0.9 - 0.42 * low),
      chest: (0.36 * low, 0, 1.4 - 0.62 * low),
      hands: ((0.1 + 0.36 * t, 0.3 - 0.23 * t, hand), (0.1 + 0.36 * t, -0.3 + 0.23 * t, hand)),
    );
  }

  /// On one knee, a hand on the ground.
  static _Pose _kneel(double t) => _Pose(
    feet: (_mix(_still.feet.$1, (0.3, 0.2, 0), t), _mix(_still.feet.$2, (-0.5, -0.16, 0), t)),
    hip: _mix(_still.hip, (-0.12, 0, 0.5), t),
    chest: _mix(_still.chest, (0.22, 0, 0.98), t),
    hands: (_mix(_still.hands.$1, (0.34, 0.24, 0.5), t), _mix(_still.hands.$2, (0.5, -0.3, 0.05), t)),
  );

  static _Pose _dive(double t, double high) => _Pose(
    feet: (_mix((-0.1, 0.12, 0), (-1.0, 0.14, 0.12), t), _mix((0, -0.12, 0), (-0.95, -0.12, 0.08), t)),
    hip: _mix((0, 0, 0.8), (-0.2, 0, 0.2), t),
    chest: _mix((0.2, 0, 1.2), (0.36, 0, 0.26), t),
    hands: (_mix((0.4, 0.2, 0.9), (1.0, 0.1, high), t), _mix((0.4, -0.2, 0.9), (0.98, -0.08, high), t)),
  );

  static const _tapped = ((0.3, 0.04, 0.82), (0.36, 0.2, 0.04)), _lifted = ((0.18, 0.34, 1.08), (0.1, 0.72, 1.72));

  /// Hands and end of the bat as it meets the ball, and at the end of the stroke. The bowler is on the left hand's side.
  static ((_Spot, _Spot), (_Spot, _Spot)) _way(Act shot) => switch (shot) {
    Act.defend => (((0.34, -0.22, 0.88), (0.42, -0.14, 0.1)), ((0.34, -0.24, 0.88), (0.43, -0.18, 0.1))),
    Act.work => (((0.36, -0.2, 0.86), (0.46, -0.24, 0.16)), ((0.18, -0.36, 1.05), (-0.36, -0.72, 0.95))),
    Act.loft => (((0.4, -0.16, 0.86), (0.52, -0.36, 0.22)), ((0.1, -0.34, 1.66), (-0.4, 0.05, 2.2))),
    Act.cut => (((0.5, 0.06, 1.02), (1.22, 0.16, 0.9)), ((0.46, -0.3, 1.2), (0.6, -1.02, 1.3))),
    Act.pull => (((0.3, -0.42, 1.1), (0.36, -1.16, 1.02)), ((-0.12, -0.36, 1.3), (-0.72, 0.02, 1.52))),
    Act.sweep => (((0.36, -0.42, 0.56), (0.62, -1.02, 0.14)), ((-0.02, -0.42, 0.8), (-0.66, -0.3, 1.0))),
    Act.leave => (((0.12, 0.2, 1.3), (-0.05, 0.3, 2.1)), ((0.12, 0.2, 1.3), (-0.05, 0.3, 2.1))),
    _ => (((0.4, -0.2, 0.84), (0.5, -0.26, 0.1)), ((0.14, -0.44, 1.42), (-0.1, -0.3, 2.14))),
  };

  static _Pose _stroke(Act shot, double t) {
    final (hit, end) = _way(shot);
    final played = shot == Act.leave ? 0.0 : ((t - 0.3) / 0.2).clamp(0.0, 1.0);
    final (from, to, s) = t < 0.35
        ? (_tapped, _lifted, t / 0.35)
        : t < 0.5
        ? (_lifted, hit, (t - 0.35) / 0.15)
        : (hit, end, (t - 0.5) / 0.5);
    final ease = Curves.easeInOut.transform(s.clamp(0, 1)), hands = _mix(from.$1, to.$1, ease), tip = _mix(from.$2, to.$2, ease);
    final open = switch (shot) {
      Act.pull || Act.sweep || Act.work => 1.3,
      Act.cut => -0.35,
      Act.defend => 0.25,
      Act.leave => 0.0,
      _ => 0.8,
    };
    // A knee on the ground.
    final down = shot == Act.sweep ? played : 0.0;
    return _Pose(
      // One foot goes towards the ball.
      feet: ((0.13, 0.26 + 0.2 * down, 0), (-0.13 + 0.1 * played, -0.22 - 0.3 * played, 0)),
      hip: (-0.04, 0.02 - 0.12 * played, 0.84 - 0.34 * down),
      chest: (0.12, -0.02 - 0.18 * played, 1.32 - 0.36 * down),
      hands: (hands, (hands.$1 - 0.02, hands.$2 - 0.02, hands.$3 + 0.1)),
      bat: tip,
      twist: -open * ((t - 0.35) / 0.4).clamp(0.0, 1.0),
    );
  }
}

/// The colours of one role in one light.
class _Wear {
  _Wear(this.light, this.shirt, this.trim, this.trousers, this.head, {this.gloves, this.pads, this.halo, this.brim = false});
  final Daylight light;
  final Color shirt, trim, trousers, head;
  final Color? gloves, pads;

  /// A light edge: a dark outline outlines no dark shirt, and in the evening the grass is dark too.
  final Color? halo;

  /// Goes all round, as on the hat of an umpire.
  final bool brim;
}

/// Everybody's clothes: made once for a match and its light.
class Wardrobe {
  Wardrobe(Jersey bats, Jersey fields, this.light, this.skins) {
    // Two teams in nearly the same colour could not be told apart.
    final same = contrast(Color(bats.base), Color(fields.base)) < 1.25;
    final field = same ? (fields.trim, fields.base) : (fields.base, fields.trim);
    _bat = _team(bats.base, bats.trim, pads: _pads, gloves: _glove);
    _field = _team(field.$1, field.$2);
    _keeper = _team(field.$1, field.$2, pads: _pads, gloves: const Color(0xffe3a13a));
    _umpire = _Wear(
      light,
      light.on(const Color(0xfff2f0ea)),
      light.on(const Color(0xfff2f0ea)),
      light.on(_dark),
      light.on(Shade.cream),
      brim: true,
    );
  }

  static const _dark = Color(0xff343c48), _pads = Color(0xfff4efe2), _glove = Color(0xffe9e2d0);
  static const _skins = [0xffcfa387, 0xffc79c7d, 0xffbd8f70, 0xffb08266, 0xffa1755c, 0xff825945, 0xff6b4a3b];

  final Daylight light;

  /// From 1 to 7, by player.
  final int Function(String id) skins;
  late final _Wear _bat, _field, _keeper, _umpire;
  late final bat = light.on(const Color(0xffe6c792)), stump = light.on(const Color(0xfff3dca4)), ball = light.on(Turf.ball, 0);
  late final _skin = [for (final c in _skins) light.on(Color(c))];

  _Wear _team(int base, int trim, {Color? pads, Color? gloves}) {
    final shirt = Color(base), cap = contrast(shirt, Color(trim)) < 1.25 ? _dark : Color(trim);
    Color? on(Color? c) => c == null ? null : light.on(c);
    final trousers = Color.from(alpha: 1, red: shirt.r * 0.72, green: shirt.g * 0.72, blue: shirt.b * 0.72);
    final halo = contrast(shirt, const Color(0xff1f2530)) < 1.8 ? light.on(Shade.cream) : null;
    return _Wear(light, on(shirt)!, on(Color(trim))!, on(trousers)!, on(cap)!, pads: on(pads), gloves: on(gloves), halo: halo);
  }

  _Wear _of(Role role) => switch (role) {
    Role.bat => _bat,
    Role.keep => _keeper,
    Role.umpire => _umpire,
    _ => _field,
  };

  /// Of the batting and of the fielding side.
  (Color, Color) get shirts => (_bat.shirt, _field.shirt);
  Color skin(String id) => _skin[(skins(id) - 1).clamp(0, 6)];
}

/// The people and the wickets.
void paintPlay(Canvas canvas, Lens view, Places places, Wardrobe wear) {
  if (places.review case final review?) {
    // They make room for it, and the wickets stay.
    if (review.shows < 1) {
      canvas.saveLayer(null, Paint()..color = Color.from(alpha: 1 - review.shows, red: 0, green: 0, blue: 0));
      _paintPeople(canvas, view, places, wear);
      canvas.restore();
    }
    _wicket(canvas, view, 0, -1, wear);
    _wicket(canvas, view, pitchLength, -1, wear);
  } else {
    _paintPeople(canvas, view, places, wear);
  }
}

void _paintPeople(Canvas canvas, Lens view, Places places, Wardrobe wear) {
  final people = [...places.people]..sort((a, b) => a.y.compareTo(b.y));
  _shadows(canvas, view, people, wear.light);
  // The wickets stand among the people.
  var next = 0;
  final wickets = [(0.0, places.wickets.$1), (pitchLength, places.wickets.$2)];
  for (final p in people) {
    while (next < 2 && wickets[next].$1 <= p.y) {
      _wicket(canvas, view, wickets[next].$1, wickets[next].$2, wear);
      next++;
    }
    // A batter may stand in the field of the other side too.
    _Figure(canvas, view, p, wear, holds: places.held == p.id && p.role != Role.bat).paint();
  }
  for (; next < 2; next++) {
    _wicket(canvas, view, wickets[next].$1, wickets[next].$2, wear);
  }
}

/// The ball, its shadow and its way, and what it leaves in the sea: they may leave the ground.
void paintBall(Canvas canvas, Lens view, Places places, Wardrobe wear, {bool out = false}) {
  final ball = places.ball, held = places.held != null;
  if (places.way.length > 1 && places.trail > 0) {
    final colour = (out ? Turf.ball : Shade.gold).withValues(alpha: places.trail);
    canvas.drawPath(_through([for (final p in places.way) view.at(p)]), _line(colour, 0.11 * view.person));
  }
  if (places.six case final six? when six.sea) {
    final at = view.on(six.at.dx, six.at.dy);
    for (final late in const [0.0, 0.35]) {
      final t = (six.since - late) / 1.4, wide = 2.6 * t * view.person;
      if (t <= 0 || t >= 1) continue;
      final ring = Rect.fromCenter(center: at, width: wide, height: wide * flat * 0.7);
      canvas.drawOval(ring, _line(Shade.cream.withValues(alpha: 1 - t), 0.09 * view.person * (1 - t)));
    }
  }
  if (ball == null || held) return;
  final r = 0.17 * view.person * (1 + 0.03 * min(ball.z, 25));
  canvas.drawOval(
    Rect.fromCenter(center: view.on(ball.x, ball.y), width: 2 * r, height: 2 * r * flat),
    Paint()..color = const Color(0x590b3148),
  );
  _seam(canvas, view.at(ball), r, wear);
}

void _seam(Canvas canvas, Offset at, double r, Wardrobe wear) => canvas
  ..drawCircle(at, r, Paint()..color = wear.ball)
  ..drawCircle(at, r, _line(Shade.cream, max(1, 0.4 * r)));

Path _through(List<Offset> points) => Path()..addPolygon(points, false);

/// Where something of a review is seen. The stumps are drawn wider than they are, so what is beside them has to be as far out.
Offset reviewed(Lens view, Offset at, [double z = 0]) => view.on(at.dx * _stretch, at.dy, z);
const _stretch = 0.13 * 1.9 / 0.1145;

/// What the third umpire looks at: the lane between the wickets, the ball's way along it, and the marks without their words.
void paintReview(Canvas canvas, Lens view, Review review, Wardrobe wear) {
  const half = 0.1145;
  final m = view.metre, shows = review.shows;
  Offset put(Offset at) => reviewed(view, at);
  Color seen(Color c, [double alpha = 1]) => c.withValues(alpha: alpha * shows);
  void track(List<Offset> points, double width, Color colour) {
    if (points.length > 1) canvas.drawPath(_through(points.map(put).toList()), _line(colour, width * m));
  }

  canvas.drawRect(
    Rect.fromPoints(put(const Offset(-half, 0)), put(const Offset(half, pitchLength))),
    Paint()..color = seen(Turf.shadow, 0.22),
  );
  // Gold alone is hard to see on the pitch.
  const edge = Color(0xff1f2530);
  if (review.line case final x?) {
    for (final (width, colour) in [(0.26, edge), (0.14, Shade.gold)]) {
      track([Offset(x, -0.6), Offset(x, 2.6)], width, seen(colour));
    }
  }
  if (review.height case final z?) {
    final gate = [
      for (final (x, up) in [(-0.6, 0.0), (-0.6, z), (0.6, z), (0.6, 0.0)]) reviewed(view, Offset(x, Review.crease), up),
    ];
    for (final (width, colour) in [(0.26, edge), (0.14, Shade.gold)]) {
      canvas.drawPath(_through(gate), _line(seen(colour), width * m));
    }
  }
  for (final (points, colour) in [(review.on, Shade.gold), (review.way, Turf.ball)]) {
    track(points, 0.26, seen(Shade.cream, 0.9));
    track(points, 0.16, seen(colour));
  }
  final ball = put(review.ball);
  canvas
    ..drawCircle(ball, 0.17 * m, Paint()..color = seen(wear.ball))
    ..drawCircle(ball, 0.17 * m, _line(seen(Shade.cream), max(1, 0.068 * m)));
  for (final mark in review.marks) {
    final at = reviewed(view, mark.at, mark.z);
    if (mark.z > 0) canvas.drawLine(put(mark.at), at, _line(seen(Shade.cream, 0.9 * mark.shows), 0.07 * m));
    canvas
      ..drawCircle(at, 0.25 * m, Paint()..color = seen(edge, mark.shows))
      ..drawCircle(at, 0.18 * m, Paint()..color = seen(mark.against ? Turf.ball : Shade.cream, mark.shows));
  }
}

/// Rain over the [window], falling with the [seconds].
void paintRain(Canvas canvas, Rect window, double seconds) {
  final drop = _line(const Color(0x59dbe9f2), 1);
  for (var i = 0; i < 70; i++) {
    final p = scattered(i), at = window.topLeft + Offset(p.dx * window.width, (p.dy + seconds * 1.7) % 1 * window.height);
    canvas.drawLine(at, at + const Offset(-1.6, 9), drop);
  }
}

final _pen = Paint()
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..style = PaintingStyle.stroke;

/// One paint for all strokes, as a picture has hundreds of them: valid until the next call.
Paint _line(Color color, double width) => _pen
  ..color = color
  ..strokeWidth = width;

/// The shadows of everybody, all of one light at once.
void _shadows(Canvas canvas, Lens view, List<Someone> people, Daylight light) {
  void fall(List<Offset> ways, double alpha, List<double> wide) {
    if (alpha < 0.01) return;
    final lines = <Offset>[];
    for (final p in people) {
      final from = view.on(p.x, p.y), tall = (p.act == Act.keep ? 1.1 : 1.7) * view.person;
      for (final way in ways) {
        lines
          ..add(from)
          ..add(from + Offset(way.dx, way.dy * flat) * tall);
      }
    }
    for (final width in wide) {
      canvas.drawPoints(PointMode.lines, lines, _line(Turf.shadow.withValues(alpha: alpha), width * view.person));
    }
  }

  // The sun's twice, so that its edge is soft; those of the lamps are too faint for one.
  fall([light.shade], 0.55 * light.sun, const [0.52, 0.31]);
  fall(const [Offset(0.46, 0.34), Offset(-0.46, 0.34), Offset(0.46, -0.34), Offset(-0.46, -0.34)], 0.11 * light.lamps, const [0.34]);
  final under = Paint()..color = Turf.shadow.withValues(alpha: 0.2);
  for (final p in people) {
    canvas.drawOval(Rect.fromCenter(center: view.on(p.x, p.y), width: 0.7 * view.person, height: 0.5 * view.person * flat), under);
  }
}

/// Three stumps, and the bails on them or on their way to the grass.
void _wicket(Canvas canvas, Lens view, double y, double fallen, Wardrobe wear) {
  final at = view.on(0, y), k = view.person;
  Offset up(double x, double z) => at + Offset(x * k, -z * lift * k);
  for (final (width, colour) in [(0.13, _Figure._ink), (0.07, wear.stump)]) {
    final wood = _line(colour, width * k);
    for (final x in const [-0.13, 0.0, 0.13]) {
      final lean = fallen < 0 ? 0.0 : x * 1.6 * min(1, fallen * 6);
      canvas.drawLine(up(x, 0), up(x + lean, 0.72 - lean.abs() * 0.4), wood);
    }
  }
  final bail = _line(Turf.ball, 0.07 * k);
  for (final side in const [-1, 1]) {
    if (fallen < 0) {
      canvas.drawLine(up(0.01 * side, 0.75), up(0.13 * side, 0.75), bail);
      continue;
    }
    final t = min(fallen, 0.75), x = side * (0.07 + 1.1 * t), z = max(0.03, 0.75 + 2.2 * t - 4.2 * t * t), turn = side * 11.0 * t;
    final half = Offset(cos(turn), sin(turn)) * (0.07 * k);
    canvas.drawLine(up(x, z) - half, up(x, z) + half, bail);
  }
}

class _Figure {
  _Figure(this.canvas, this.view, this.who, this.wear, {this.holds = false})
    : at = view.on(who.x, who.y),
      k = view.person,
      _sin = sin(who.turn),
      _cos = cos(who.turn),
      _side = who.left ? -1 : 1;
  final Canvas canvas;
  final Lens view;
  final Someone who;
  final Wardrobe wear;

  /// The ball, in the right hand.
  final bool holds;
  final Offset at;
  final double k, _sin, _cos;
  final int _side;

  static const _ink = Color(0x8c1f2530);

  Offset _on(_Spot s, [double turn = 0]) {
    final sn = turn == 0 ? _sin : sin(who.turn + turn), c = turn == 0 ? _cos : cos(who.turn + turn), r = s.$2 * _side;
    return at + Offset((s.$1 * sn - r * c) * k, ((s.$1 * c + r * sn) * flat - s.$3 * lift) * k);
  }

  /// How far down the page it is, for what covers what.
  double _near(_Spot s) => s.$1 * _cos + s.$2 * _side * _sin;

  void _limb(Offset a, Offset b, double width, Color color) {
    canvas
      ..drawLine(a, b, _line(_ink, (width + 0.1) * k))
      ..drawLine(a, b, _line(color, width * k));
  }

  void paint() {
    final pose = _Pose.of(who), w = wear._of(who.role), skin = wear.skin(who.id);
    final hip = _on(pose.hip), chest = _on(pose.chest), twist = pose.twist * _side;
    // The shoulders turn round the chest.
    Offset shoulder(double r) {
      final a = who.turn - twist, side = r * _side;
      return chest + Offset(-side * cos(a), side * sin(a) * flat) * k;
    }

    void leg(_Spot foot, double side) {
      final top = _on((pose.hip.$1, pose.hip.$2 + 0.09 * side, pose.hip.$3)), end = _on(foot);
      _limb(top, end, 0.19, w.trousers);
      if (w.pads case final pads?) canvas.drawLine(Offset.lerp(top, end, 0.42)!, end, _line(pads, 0.24 * k));
    }

    void arm(_Spot hand, double side) {
      final top = shoulder(0.21 * side), end = _on(hand), elbow = Offset.lerp(top, end, 0.5)! + Offset(0, 0.05 * k);
      _limb(elbow, end, 0.12, skin);
      _limb(top, elbow, 0.17, w.shirt);
      canvas.drawCircle(end, 0.1 * k, Paint()..color = w.gloves ?? skin);
      if (holds && side > 0) _seam(canvas, end, 0.13 * k, wear);
    }

    void bat() {
      final tip = pose.bat;
      if (tip == null) return;
      final hand = _on(pose.hands.$1), end = _on(tip), neck = Offset.lerp(hand, end, 0.25)!;
      canvas.drawLine(hand, neck, _line(const Color(0xff343c48), 0.07 * k));
      _limb(neck, end, 0.13, wear.bat);
    }

    if (w.halo case final halo?) {
      void edge(Offset a, Offset b, double width) => canvas.drawLine(a, b, _line(halo, (width + 0.1) * k + 2 * min(0.065 * k, 1.25)));
      edge(hip, _on(pose.feet.$1), 0.19);
      edge(hip, _on(pose.feet.$2), 0.19);
      edge(shoulder(0.21), _on(pose.hands.$1), 0.14);
      edge(shoulder(-0.21), _on(pose.hands.$2), 0.14);
      edge(hip, chest, 0.4);
      edge(shoulder(0.17), shoulder(-0.17), 0.24);
    }
    final feet = [(pose.feet.$1, 1.0), (pose.feet.$2, -1.0)]..sort((a, b) => _near(a.$1).compareTo(_near(b.$1)));
    for (final (foot, side) in feet) {
      leg(foot, side);
    }
    final hands = [(pose.hands.$1, 1.0), (pose.hands.$2, -1.0)], middle = _near(pose.chest);
    final front = _near(pose.hands.$1) >= middle - 0.02;
    if (!front) bat();
    for (final (hand, side) in hands) {
      if (_near(hand) < middle - 0.02) arm(hand, side);
    }
    _limb(hip, chest, 0.4, w.shirt);
    _limb(shoulder(0.17), shoulder(-0.17), 0.24, w.shirt);
    canvas.drawLine(shoulder(0.2), shoulder(-0.2), _line(w.trim, 0.09 * k));
    if (front) bat();
    // Hands above the head cover it.
    for (final above in const [false, true]) {
      if (above) _head(w, skin, chest);
      for (final (hand, side) in hands) {
        if (_near(hand) >= middle - 0.02 && (hand.$3 > 1.7) == above) arm(hand, side);
      }
    }
  }

  void _head(_Wear w, Color skin, Offset chest) {
    // The striker looks at the bowler, everybody else where the chest faces.
    final looks = strokes.contains(who.act) ? who.turn + pi / 2 * _side : who.turn;
    final way = Offset(sin(looks), cos(looks) * flat), at = chest + Offset(0, -0.27 * lift * k) + way * (0.06 * k);
    canvas.drawCircle(at, 0.225 * k, Paint()..color = _ink);
    if (w.brim) {
      canvas
        ..drawOval(Rect.fromCenter(center: at, width: 0.62 * k, height: 0.52 * k), Paint()..color = _ink)
        ..drawOval(Rect.fromCenter(center: at, width: 0.54 * k, height: 0.44 * k), Paint()..color = w.head)
        ..drawCircle(at + Offset(0, -0.05 * k), 0.14 * k, Paint()..color = w.trousers.withValues(alpha: 0.35))
        ..drawCircle(at + Offset(0, -0.07 * k), 0.13 * k, Paint()..color = w.head);
      return;
    }
    canvas
      ..drawCircle(at, 0.18 * k, Paint()..color = skin)
      ..drawCircle(at + Offset(0, -0.05 * k) - way * (0.03 * k), 0.175 * k, Paint()..color = w.head);
    // The peak of the cap or the helmet, and nothing of it from behind.
    if (way.dy < -0.3) return;
    final peak = at + way * (0.13 * k), across = Offset(way.dy, -way.dx) * (0.1 * k);
    canvas.drawLine(peak - across, peak + across, _line(Color.lerp(w.head, _ink, 0.35)!, 0.08 * k));
  }
}
