/// The ball on the flat ground: the run-up, the delivery, the stroke, the fielders and the batters, all drawn from the server's
/// tracking at the server's time. Also where all the balls of an innings went.
library;

import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'game.dart';
import 'kit.dart';
import 'match_room.dart';
import 'oval.dart';
import 'session.dart';
import 'theme.dart';

/// A native 3D view of the same balls goes here. It gets the room and the flat view, which it shows until it can draw and
/// whenever it cannot; no score, clock or choice waits for it.
Widget Function(MatchRoom room, Widget flat)? scene3d;

class BallView extends StatefulWidget {
  const BallView(this.room, {super.key});
  final MatchRoom room;

  @override
  State<BallView> createState() => _BallViewState();
}

class _BallViewState extends State<BallView> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => _tick());
  late final _ovals = [Oval(widget.room.game.edge, false), Oval(widget.room.game.edge, true)];
  final _now = ValueNotifier(0);
  _Stage? _stage;
  bool _calm = false;

  MatchRoom get _room => widget.room;

  @override
  void initState() {
    super.initState();
    _room.film.addListener(_take);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _calm = MediaQuery.disableAnimationsOf(context);
    _take();
  }

  void _take() {
    final film = _room.film.value;
    if (film == null) return;
    final ball = film.event.ball!;
    final last = _stage;
    if (last?.film != film) {
      _heard = film.seconds(_room.link.now);
      _sounds = _soundsOf(film, _room.game.play?.side(1 - ball.batting)['keeper'], _room.game.own);
    }
    setState(() {
      _stage = _Stage(
        film,
        _ovals[ball.over % 2],
        mirrored: context.session.players[ball.batter]?.leftHanded ?? false,
        calm: _calm,
        kit: jerseys[_room.game.teams[ball.batting].jersey] ?? jerseys['rhinos']!,
        from: last?.film == film ? last!.from : last?.look(_room.link.now),
      );
    });
    if (!_ticker.isActive) _ticker.start();
    _tick();
  }

  void _tick() {
    final now = _room.link.now, film = _room.film.value;
    _now.value = now;
    if (film == null) return _ticker.stop();
    final t = film.seconds(now);
    for (final (at, sound) in _sounds) {
      // What passed while the page was away is not played afterwards.
      if (at > _heard && at <= t && t - at < 0.3) context.session.play(sound);
    }
    _heard = t;
    if (now > film.event.at + film.event.takes) _ticker.stop();
  }

  /// How far into the ball its [_sounds] were played, in the seconds of the film.
  double _heard = 0;
  var _sounds = const <(double, String)>[];

  static List<(double, String)> _soundsOf(Film film, Object? keeper, int? own) {
    final b = film.event.ball!, hit = Film.hit(b), there = hit + max(0.15, b.track('end'));
    final touched = b.contact == 'bat' || b.contact == 'edge', bowled = b.out?['how'] == 'bowled';
    return [
      if (_Stage.bounce(b) case final at?) (at, 'pitch'),
      if (touched)
        (hit, b.contact == 'edge' ? 'bat3' : (b.shot == 'defend' ? 'bat2' : 'bat1'))
      else if (b.contact == 'none' && !bowled && keeper != null && b.fielding['stopped'] == keeper)
        (there, 'gloves'),
      // The crowd, once the ball is over the rope.
      if (b.boundary > 0) (there, b.boundary == 6 ? 'six' : 'four'),
      if (b.out != null)
        // A review keeps every other wicket until its end.
        (
          bowled ? (b.contact == 'none' ? hit * 1.115 : hit + 0.12) : (film.settles - film.runUp) / 1000 / film.pace,
          b.batting == own ? 'wicketAgainst' : 'wicket',
        ),
    ];
  }

  @override
  void dispose() {
    _room.film.removeListener(_take);
    _ticker.dispose();
    _now.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final flat = Stack(
      fit: StackFit.expand,
      children: [
        const RepaintBoundary(child: CustomPaint(painter: _Island())),
        RepaintBoundary(child: CustomPaint(painter: _BallPainter(_stage, _ovals.first, _now))),
      ],
    );
    return scene3d != null && SessionScope.of(context).settings['match3d']! ? scene3d!(_room, flat) : flat;
  }
}

/// The island with the ground, a little flat because it is seen from the shore. The grass is a window that stays where it is
/// while the view behind it moves.
class _Island extends CustomPainter {
  const _Island();

  static const _flat = 150 / 184, _rim = 12.0, _side = 11.0, _shadow = 8.0;

  /// The grass in a box of [size].
  static Rect grass(Size size) {
    final wide = min(size.width - 2 * _side, (size.height - _shadow) / _flat);
    final outer = Rect.fromCenter(center: size.center(const Offset(0, -_shadow / 2)), width: wide, height: wide * _flat);
    return outer.deflate(_rim);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final grass = _Island.grass(size), rim = grass.inflate(_rim);
    canvas
      ..drawOval(rim.shift(const Offset(0, _shadow)), Paint()..color = Turf.shadow)
      ..drawOval(rim, Paint()..color = Turf.rim)
      ..drawOval(grass, Paint()..color = Turf.grass);
  }

  @override
  bool shouldRepaint(_Island old) => false;
}

/// Where the eye is: the metres in the middle of the view, and how close.
typedef _Eye = ({Offset at, double zoom});

/// A batter or a fielder: in the later stages of a season both teams may have the same player.
typedef _Man = (bool bats, String id);
typedef _Look = ({_Eye eye, Map<_Man, Offset> men});

double _ease(double x) => Curves.easeInOutCubic.transform(x.clamp(0, 1));

/// Where everyone and the ball are at any time of one ball.
class _Stage {
  _Stage(this.film, this.oval, {required this.mirrored, required this.calm, required Jersey kit, this.from}) {
    final b = ball, base = Color(kit.base);
    shirt = contrast(base, Turf.man) < 1.5 ? Color(kit.trim) : base;
    bat = Offset(b.track('batX'), 1.2);
    atBat = Film.hit(b);
    end = b.end == Offset.zero ? const Offset(0, -14) : b.end;
    atEnd = atBat + max(0.15, b.track('end'));
    dead = max(atEnd, b.track('dead'));
    final f = b.fielding;
    hunter = b.out?['fielder'] ?? f['dropped'] ?? f['misfielded'] ?? f['stopped'];
    if (hunter == null || !b.field.any((p) => p['player'] == hunter)) {
      hunter = b.field.reduce((a, c) => (_place(a) - end).distance < (_place(c) - end).distance ? a : c)['player'];
    }
  }

  final Film film;
  final Oval oval;
  final bool mirrored, calm;

  /// The colour of the batters, never that of the fielders.
  late final Color shirt;
  final _Look? from;
  late final Offset bat, end;
  late final double atBat, atEnd, dead;
  late String? hunter;

  Ball get ball => film.event.ball!;
  static const near = (at: Offset(0, 8), zoom: 2.1);

  /// Seconds from the hand to the bounce, as timesOf of the 3D view: the pitch takes some of the speed, and a bounce at the bat
  /// or the hand is none.
  static double? bounce(Ball b) {
    final y = b.track('bounceY'), before = 18.4 - y;
    if (b.j['tracking']?['pitched'] != true || y <= 1.65 || y >= 17) return null;
    return Film.hit(b) * before / (before + (y - 1.55) / 0.85);
  }

  /// All of the ground, with a little grass beyond the rope.
  static _Eye all(Oval oval) => (at: Oval.middle, zoom: oval.reach / (oval.wide + 4));

  static Offset _place(Map<String, dynamic> p) => Offset((p['x'] as num).toDouble(), (p['y'] as num).toDouble());

  /// Seconds after the release; without movement, before it or after everything.
  double time(int now) => calm ? (now < film.event.at + film.settles ? -0.01 : dead) : min(film.seconds(now), dead);

  /// How much of the run-up and of the change from the ball before is over.
  double _in(int now) => calm ? 1 : _ease((now - film.event.at) / max(1, film.runUp * 0.7));

  _Eye eye(int now) {
    final t = time(now), out = _ease((t - atBat) / 0.6);
    final target = end.distance > 22 ? all(oval) : (at: Offset.lerp(near.at, end, 0.35)!, zoom: 1.7);
    final start = from == null ? near : _mix(from!.eye, near, _in(now));
    return t < atBat ? start : _mix(near, target, out);
  }

  static _Eye _mix(_Eye a, _Eye b, double t) => (at: Offset.lerp(a.at, b.at, t)!, zoom: a.zoom + (b.zoom - a.zoom) * t);

  Offset ballAt(double t) {
    final b = ball;
    if (t <= 0) return const Offset(0.6, 18.4);
    if (t < atBat) {
      const hand = Offset(0.6, 18.4);
      final turn = bounce(b), at = Offset(b.track('bounceX'), b.track('bounceY'));
      if (turn == null) return Offset.lerp(hand, bat, t / atBat)!;
      return t < turn ? Offset.lerp(hand, at, t / turn)! : Offset.lerp(at, bat, (t - turn) / (atBat - turn))!;
    }
    final u = ((t - atBat) / (atEnd - atBat)).clamp(0.0, 1.0);
    if (u < 1) return Offset.lerp(bat, end, 1 - pow(1 - u, 1.5).toDouble())!;
    if (b.boundary > 0 || b.out?['how'] == 'caught' || dead - atEnd < 0.4) return end;
    final home = end.dy > 10 ? const Offset(0, pitchLength) : const Offset(0, 0);
    return Offset.lerp(end, home, _ease((t - atEnd - 0.2) / (dead - atEnd - 0.2)))!;
  }

  /// Metres above the ground after the stroke.
  double height(double t) {
    final carry = ball.track('carry'), way = (ballAt(t) - bat).distance;
    if (t < atBat || t > atEnd || carry < 4 || way > carry) return 0;
    return 4 * ball.track('peak') * (way / carry) * (1 - way / carry);
  }

  Map<_Man, Offset> men(int now) {
    final b = ball, t = time(now), into = _in(now);
    final spots = <_Man, Offset>{};
    for (final p in ball.field) {
      final String id = p['player'];
      var at = _place(p);
      if (id == ball.bowler) {
        at += Offset(0, t < 0 ? 13 * (-t * film.pace * 1000 / film.runUp).clamp(0, 1) : -3 * _ease(t / 0.8));
      } else if (at.distance > 18) {
        // They walk in with the bowler.
        at *= 1 - 1.6 * _ease(into) / at.distance;
      }
      if (id == hunter && t > atBat) {
        // After a boundary they were too late.
        final reach = b.boundary > 0 ? 0.7 : 1.0;
        at = Offset.lerp(at, end, reach * Curves.easeInOutSine.transform(((t - atBat) / (atEnd - atBat)).clamp(0, 1)))!;
      }
      spots[(false, id)] = at;
    }
    final run = ball.crossings * ((t - atBat - 0.15) / max(0.3, dead - atBat - 0.15)).clamp(0.0, 1.0);
    final along = (run % 2) <= 1 ? run % 2 : 2 - run % 2;
    spots[(true, ball.batter)] = Offset.lerp(const Offset(-0.9, 1), const Offset(-0.9, 19), along)!;
    if (ball.nonStriker case final other?) spots[(true, other)] = Offset.lerp(const Offset(-2.2, 19), const Offset(-2.2, 1), along)!;
    if (from == null || into >= 1) return spots;
    return {for (final MapEntry(:key, :value) in spots.entries) key: Offset.lerp(from!.men[key] ?? value, value, into)!};
  }

  _Look look(int now) => (eye: eye(now), men: men(now));
}

/// Without a [stage] the ground lies empty before the first ball.
class _BallPainter extends CustomPainter {
  _BallPainter(this.stage, this.empty, this.now) : super(repaint: now);
  final _Stage? stage;
  final Oval empty;
  final ValueNotifier<int> now;

  /// Pixels for each metre above the ground.
  static const _up = 1.6;

  @override
  void paint(Canvas canvas, Size size) {
    final s = stage, at = now.value, oval = s?.oval ?? empty, eye = s?.eye(at) ?? _Stage.all(empty);
    final window = _Island.grass(size), square = Size.square(window.width), flat = window.height / window.width;
    if (window.isEmpty) return;
    final middle = window.center, focus = oval.on(eye.at, square), b = s?.ball;

    canvas
      ..save()
      ..clipRRect(RRect.fromRectXY(window, window.width / 2, window.height / 2))
      ..save()
      ..translate(middle.dx, middle.dy)
      ..scale(eye.zoom, eye.zoom * flat)
      ..translate(-focus.dx, -focus.dy);
    final since = s == null ? 0.0 : (at - s.film.event.at - s.film.settles) / 1300;
    oval.turf(
      canvas,
      square,
      glow: b != null && b.boundary > 0 && since > 0 && since < 1 && !s!.calm ? sin(pi * sqrt(since)) : 0,
      colour: b?.boundary == 6 ? Shade.gold : Shade.cream,
    );
    canvas.restore();
    if (s == null || b == null) return canvas.restore();

    Offset on(Offset p) {
      final from = (oval.on(s.mirrored ? Offset(-p.dx, p.dy) : p, square) - focus) * eye.zoom;
      return middle + Offset(from.dx, from.dy * flat);
    }

    final t = s.time(at), scale = (window.width / 344).clamp(0.7, 1.4) * (0.8 + eye.zoom * 0.2);
    final fill = Paint(), edge = _line(Shade.cream, 2 * scale);
    for (final MapEntry(key: (bats, _), :value) in s.men(at).entries) {
      final p = on(value);
      canvas
        ..drawCircle(p, 6.5 * scale, fill..color = bats ? s.shirt : Turf.man)
        ..drawCircle(p, 6.5 * scale, edge);
    }
    // The ball and its way may leave the ground.
    canvas.restore();
    if (t < 0) return;

    final ball = s.ballAt(t), p = on(ball), high = Offset(0, s.height(t) * _up);
    if (t > s.atBat && (b.contact == 'bat' || b.contact == 'edge')) {
      final settled = s.film.settles <= at - s.film.event.at;
      canvas.drawPath(_way(s, t, on), _line(settled && b.out != null ? Turf.ball : Shade.gold, 3.5 * scale));
    } else if (t < s.atBat) {
      canvas.drawLine(on(s.ballAt(max(0, t - 0.12))), p, _line(Shade.gold.withAlpha(150), 2.5 * scale));
    }
    if (high.dy > 0.5) canvas.drawCircle(p, 4 * scale, fill..color = Turf.shadow);
    canvas
      ..drawCircle(p - high, 5 * scale, fill..color = Turf.ball)
      ..drawCircle(p - high, 5 * scale, edge);
  }

  /// The way of the ball after the stroke: an arc for as long as it was in the air, and then along the ground.
  static Path _way(_Stage s, double t, Offset Function(Offset) on) {
    final to = t < s.atEnd ? s.ballAt(t) : s.end, far = (to - s.bat).distance, carry = s.ball.track('carry');
    final from = on(s.bat), way = Path()..moveTo(from.dx, from.dy);
    if (carry >= 4 && far > 0) {
      final down = on(s.bat + (to - s.bat) * (carry / far)), share = min(1.0, far / carry);
      final top = (from + down) / 2 - Offset(0, 2 * s.ball.track('peak') * _up);
      final turn = Offset.lerp(from, top, share)!, end = Offset.lerp(turn, Offset.lerp(top, down, share), share)!;
      way.quadraticBezierTo(turn.dx, turn.dy, end.dx, end.dy);
    }
    if (carry < 4 || far > carry) way.lineTo(on(to).dx, on(to).dy);
    return way;
  }

  static Paint _line(Color color, double width) => Paint()
    ..color = color
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;

  @override
  bool shouldRepaint(_BallPainter old) => old.stage != stage;
}

/// Where the balls went: one line for each that was hit.
class ShotMap extends StatelessWidget {
  const ShotMap(this.oval, this.balls, {super.key});
  final Oval oval;
  final List<Ball> balls;

  static const runs = Shade.dark, four = Shade.cream, six = Shade.gold, out = Turf.ball, none = Color(0xff4a7d3b);

  static Color colour(Ball b) => b.out != null
      ? out
      : b.boundary == 6
      ? six
      : b.boundary == 4
      ? four
      : b.bat > 0
      ? runs
      : none;

  @override
  Widget build(BuildContext context) {
    final players = context.session.players;
    return AspectRatio(
      aspectRatio: 1,
      child: Semantics(
        label: 'Where ${balls.length} balls went',
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _Shots(oval, [
              for (final b in balls)
                if (b.contact == 'bat' || b.contact == 'edge')
                  (players[b.batter]?.leftHanded ?? false ? Offset(-b.end.dx, b.end.dy) : b.end, colour(b)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Shots extends CustomPainter {
  _Shots(this.oval, this.lines);
  final Oval oval;
  final List<(Offset, Color)> lines;

  @override
  void paint(Canvas canvas, Size size) {
    oval.paint(canvas, size);
    final from = oval.on(Offset.zero, size);
    for (final (to, colour) in lines) {
      final end = oval.on(to, size);
      canvas
        ..drawLine(from, end, _BallPainter._line(colour.withAlpha(190), 1.8))
        ..drawCircle(end, 3, Paint()..color = colour);
    }
  }

  @override
  bool shouldRepaint(_Shots old) => old.lines != lines;
}
