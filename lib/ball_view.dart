/// The ball on the flat ground: the run-up, the delivery, the stroke, the fielders and the batters, all drawn from the server's
/// tracking at the server's time. Also where all the balls of an innings went.
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'as_it_was.dart';
import 'figures.dart';
import 'game.dart';
import 'kit.dart';
import 'live.dart';
import 'match_room.dart';
import 'oval.dart';
import 'places.dart';
import 'seen.dart';
import 'session.dart';
import 'theme.dart';
import 'turf.dart';

/// A native 3D view of the same balls goes here. It gets the room and the flat view, which it shows until it can draw and
/// whenever it cannot; no score, clock or choice waits for it.
Widget Function(MatchRoom room, Widget flat)? scene3d;

/// Why it has given up for as long as the app runs, in the words of the website; nothing where the phone never had 3D.
enum No3d {
  cannot(''),
  slow('Too slow for 3D here'),
  stopped('The 3D stopped');

  const No3d(this.text);
  final String text;
}

final no3d = ValueNotifier<No3d?>(null);

/// The sounds of a ball, each with its second of the film.
List<(double, String)> soundsOf(Film film, Played p, Object? keeper, int? own) {
  final b = film.event.ball!, bowled = b.out?['how'] == 'bowled';
  return [
    if (p.bounces > 0) (p.bounces, 'pitch'),
    if (b.contact == 'bat' || b.contact == 'edge') (p.meets, b.contact == 'edge' ? 'bat3' : (b.shot == 'defend' ? 'bat2' : 'bat1')),
    if ((b.contact == 'none' || b.contact == 'edge') && !bowled && keeper != null && b.fielding['stopped'] == keeper) (p.stops, 'gloves'),
    // The crowd, once the ball is over the rope, or for a fifty or hundred that was run.
    if (b.boundary > 0)
      (p.stops, b.boundary == 6 ? 'six' : 'four')
    else if (film.event.reached != null && b.out == null)
      (p.scene.settles, 'four'),
    // A review keeps every other wicket until its end.
    if (b.out != null) (bowled ? p.passes : p.scene.settles, b.batting == own ? 'wicketAgainst' : 'wicket'),
  ];
}

class BallView extends StatefulWidget {
  const BallView(this.room, {super.key});
  final MatchRoom room;

  @override
  State<BallView> createState() => _BallViewState();
}

class _BallViewState extends State<BallView> {
  _Show? _show;
  bool _calm = false;
  var _sounds = const <Timer>[];

  /// Painted once for a light and an end; the end changes with every over.
  final _grounds = <Object, Outfield>{};
  final _words = Words();

  MatchRoom get _room => widget.room;

  @override
  void initState() {
    super.initState();
    _room.shown.addListener(_take);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _calm = MediaQuery.disableAnimationsOf(context);
    _words.scaler = MediaQuery.textScalerOf(context);
    _take();
  }

  void _take() {
    final film = _room.shown.value, last = _show, session = context.session;
    final ball = film?.event.ball;
    if (last != null && last.film == film && last.played?.scene.calm == _calm) return;
    final game = film == null ? _room.game : asItWas(_room.game, film.event);
    final ground = _groundIn(game, ball?.over ?? 0), side = ball?.batting ?? 0, teams = game.teams;
    final String? keeper = game.play?.side(1 - side)['keeper'];
    final played = film == null || ball == null
        ? null
        : Played(
            Scene(
              ball,
              starts: film.seconds(film.event.at),
              settles: film.seconds(film.event.at + film.settles),
              ends: film.seconds(film.event.at + film.event.takes),
              wide: ground.whole,
              keeper: keeper,
              leftHanded: leftHanded(game, session.players, ball.batter),
              spins: spins(game, session.players, ball),
              calm: _calm,
            ),
          );
    if (last?.film != film) {
      _hush();
      if (film != null && played != null) _listen(film, soundsOf(film, played, keeper, _room.game.own));
    }
    int skin(String id) => [for (final t in teams) ?t.j['styles']?[id]?['look']?['skin'] as int?].firstOrNull ?? 4;
    setState(() {
      _show = _Show(
        ground,
        Wardrobe(
          jerseys[teams[side].jersey] ?? jerseys['rhinos']!,
          jerseys[teams[1 - side].jersey] ?? jerseys['nomads']!,
          ground.light,
          skin,
        ),
        film,
        played,
      );
    });
  }

  void _hush() {
    for (final t in _sounds) {
      t.cancel();
    }
  }

  /// By timers and not by the frames, of which there are none while the ball is shown in 3D.
  void _listen(Film film, List<(double, String)> sounds) {
    final from = film.seconds(_room.link.now);
    _sounds = [
      for (final (at, sound) in sounds)
        if (at > from)
          Timer(Duration(microseconds: ((at - from) * film.pace * 1e6).round()), () {
            // What passed while the page was away is not played afterwards.
            if (seenNow(context) && film.seconds(_room.link.now) - at < 0.3) context.session.play(sound);
          }),
    ];
  }

  Outfield _groundIn(Game game, int over) {
    final day = game.day, sky = day?['forecast'], conditions = game.play?.j['conditions'];
    final num cloud = sky?['cloud'] ?? 0.2, worn = conditions?['wear'] ?? 0;
    // In tenths, as new wear means a ground painted anew.
    final hour = game.hourIn(over), rain = sky?['raining'] == true, far = over.isOdd, wear = (worn * 10).round() / 10;
    final key = (hour, cloud, rain, far, wear);
    final ground =
        _grounds.remove(key) ??
        Outfield(
          game.edge,
          Daylight(hour, cloud, rain, far: far),
          far: far,
          pitch: day?['pitch'] ?? 'flat',
          soil: day?['soil'] ?? 'mixed',
          wear: wear,
        );
    _grounds[key] = ground;
    if (_grounds.length > 2) _grounds.remove(_grounds.keys.first)!.dispose();
    return ground;
  }

  @override
  void dispose() {
    _room.shown.removeListener(_take);
    _hush();
    _words.clear();
    for (final ground in _grounds.values) {
      ground.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final flat = _Flat(_room, _show!, _words);
    return scene3d != null && SessionScope.of(context).settings['match3d']! ? scene3d!(_room, flat) : flat;
  }
}

/// The flat view itself, which moves only while it is seen.
class _Flat extends StatefulWidget {
  const _Flat(this.room, this.show, this.words);
  final MatchRoom room;
  final _Show show;
  final Words words;

  @override
  State<_Flat> createState() => _FlatState();
}

class _FlatState extends State<_Flat> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => _tick());
  final _now = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    _go();
  }

  @override
  void didUpdateWidget(_Flat old) {
    super.didUpdateWidget(old);
    if (old.show != widget.show) _go();
  }

  void _go() {
    if (!_ticker.isActive) _ticker.start();
    _tick();
  }

  void _tick() {
    final now = widget.room.link.now, film = widget.show.film, played = widget.show.played;
    _now.value = now;
    if (film == null || played == null) return _ticker.stop();
    if (now > film.event.at + film.event.takes && (played.scene.calm || film.seconds(now) > played.rests)) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _now.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: _BallPainter(widget.show, _now, MediaQuery.devicePixelRatioOf(context), widget.words, context.who),
    ),
  );
}

/// One ball on its ground; without a film the ground lies empty before the first.
class _Show {
  _Show(this.ground, this.clothes, this.film, this.played);
  final Outfield ground;
  final Wardrobe clothes;
  final Film? film;
  final Played? played;

  late final _empty = Places(eye: (x: Oval.middle.dx, y: Oval.middle.dy, wide: ground.whole));

  /// Without movement one sees how it begins, and then how it ended, with the sign of the umpire.
  double second(int now) {
    final film = this.film!, scene = played!.scene;
    if (!scene.calm) return film.seconds(now);
    return now < film.event.at + film.settles ? scene.starts : scene.settles + 0.5;
  }

  Places places(int now) => played?.at(second(now)) ?? _empty;
}

/// The names on the ground, laid out once.
@visibleForTesting
class Words {
  final _all = <(String, bool), TextPainter>{};
  TextScaler _scaler = TextScaler.noScaling;
  set scaler(TextScaler scaler) {
    if (scaler != _scaler) clear();
    _scaler = scaler;
  }

  double get scale => _scaler.scale(1);

  void clear() {
    for (final p in _all.values) {
      p.dispose();
    }
    _all.clear();
  }

  /// The corner of a sign of [size] beside a place, so far [away] from it and whole inside the [oval].
  static Offset beside(Rect oval, Offset at, Size size, double away) {
    final a = oval.width / 2, b = oval.height / 2, middle = oval.center, half = size.width / 2;
    if (half >= a) return middle - size.center(Offset.zero);
    // Where the oval is narrow, nearer to its middle: it never covers what it speaks of while there is room on a side.
    Offset? best;
    for (final x in [at.dx + away, at.dx - away - size.width]) {
      final edge = max((x - middle.dx).abs(), (x + size.width - middle.dx).abs());
      final most = edge < a ? b * sqrt(1 - pow(edge / a, 2)) - size.height / 2 : -1.0;
      if (most < 0) continue;
      final y = at.dy.clamp(middle.dy - most, middle.dy + most);
      if (best == null || (y - at.dy).abs() < (best.dy - at.dy).abs() - 1) best = Offset(x, y);
    }
    if (best != null) return best - Offset(0, size.height / 2);
    // Too long for either side: above or below, towards the middle.
    final beyond = size.height / 2 + away + 8, high = max(0.0, b * sqrt(1 - pow(half / a, 2)) - size.height / 2);
    final y = (at.dy - middle.dy + (at.dy > middle.dy ? -beyond : beyond)).clamp(-high, high);
    final reach = max(half, a * sqrt(max(0, 1 - pow((y.abs() + size.height / 2) / b, 2))));
    return Offset((at.dx - half).clamp(middle.dx - reach, middle.dx + reach - size.width), middle.dy + y - size.height / 2);
  }

  /// On a dark sign beside a place, and whole [below] a height of the page. Tells where its lower edge is, also when not [seen].
  /// With a [page] it stands away from the middle, over the edge of the ground, as long as the page has room there.
  double paint(
    Canvas canvas,
    Rect oval,
    Offset at,
    String text,
    double away, {
    bool gold = false,
    double below = double.negativeInfinity,
    bool seen = true,
    Rect? page,
  }) {
    if (text.isEmpty) return below;
    if (_all.length > 20) clear();
    final words = _all[(text, gold)] ??= TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'InstrumentSans',
          fontSize: 12.5,
          height: 1.2,
          fontWeight: FontWeight.w600,
          color: gold ? Shade.gold : Shade.cream,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: _scaler,
    )..layout();
    final size = Size(words.width + 14, words.height + 6), place = Offset(at.dx, max(at.dy, below + size.height / 2));
    final outer = Offset(at.dx < oval.center.dx ? at.dx - away - size.width : at.dx + away, at.dy - size.height / 2);
    final free = page != null && outer.dx >= page.left && outer.dx + size.width <= page.right;
    final corner = free ? outer : beside(oval, place, size, away);
    if (!seen) return corner.dy + size.height;
    canvas.drawRRect(RRect.fromRectAndRadius(corner & size, const Radius.circular(6)), Paint()..color = Shade.dark);
    words.paint(canvas, corner + const Offset(7, 3));
    return corner.dy + size.height;
  }
}

/// The island with everything on it. The grass is a window that stays where it is while the view behind it moves; only for a six
/// that goes far out to sea all of the island becomes smaller.
class _BallPainter extends CustomPainter {
  _BallPainter(this.show, this.now, this.pixels, this.words, this.name) : super(repaint: now);
  final _Show show;
  final ValueNotifier<int> now;
  final double pixels;
  final Words words;
  final String Function(String? id) name;

  static const _rim = 12.0, _side = 11.0, _low = 8.0;

  /// The grass in a box of [size]: in a low one it lies flatter, to be wider.
  static Rect _grass(Size size) {
    final most = size.width - 2 * _side,
        high = size.height - _low,
        flat = (high / most).clamp(min(0.72, high / 180), 150 / 184),
        wide = min(most, high / flat);
    final outer = Rect.fromCenter(center: size.center(const Offset(0, -_low / 2)), width: wide, height: wide * flat);
    return outer.deflate(_rim);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final window = _grass(size), ground = show.ground, clothes = show.clothes, film = show.film, played = show.played;
    if (window.isEmpty) return;
    final places = show.places(now.value), view = Lens(window, places.eye), part = min(1.0, ground.whole / places.eye.wide);
    final grass = Rect.fromCenter(center: window.center, width: window.width * part, height: window.height * part);
    final rim = grass.inflate(_rim * part);
    canvas
      ..drawOval(rim.shift(Offset(0, _low * part)), Paint()..color = Turf.shadow)
      ..drawOval(rim, Paint()..color = Turf.rim)
      ..save()
      ..clipRRect(RRect.fromRectXY(grass, grass.width / 2, grass.height / 2));
    ground.paint(canvas, view, pixels);
    final touched = places.rope >= 0 ? played!.stop : null;
    ground.paintLines(canvas, view, touched, places.rope);
    paintPlay(canvas, view, places, clothes);
    final review = places.review;
    if (review != null) paintReview(canvas, view, review, clothes);
    if (ground.light.rain) paintRain(canvas, grass, now.value % 100000 / 1000);
    canvas.restore();
    if (review != null && review.shows > 0.5) {
      // From the stumps down, one below the other and clear of them. All have their places from the first on, so that none moves.
      // On a small ground or in large text they would cover what they speak of, and go over its edge instead.
      final small = grass.width < 230 * words.scale, room = small ? (Offset.zero & size).inflate(80) : grass;
      var below = grass.top;
      for (final mark in played!.found.reversed) {
        final at = reviewed(view, mark.at, mark.z), away = max(0.55 * view.metre, view.on(1.35, 0).dx - at.dx);
        final seen = review.marks.any((m) => m.of == mark.of && m.shows > 0.5);
        below = words.paint(canvas, room, at, mark.text, away, gold: mark.of == Finding.stumps, below: below, seen: seen) + 3;
      }
      return;
    }

    if (film == null || played == null) return;
    final settled = now.value >= film.event.at + film.settles;
    paintBall(canvas, view, places, clothes, out: settled && film.event.ball!.out != null);
    final k = view.person;
    if (places.six case final six?) {
      words.paint(canvas, grass, view.on(six.at.dx, six.at.dy), '${six.metres} m', 0.5 * k, gold: true, page: Offset.zero & size);
    }
    if (places.word case (final id, _, final at)?) words.paint(canvas, grass, view.on(at.dx, at.dy, 1.2), name(id), 0.6 * k);
  }

  @override
  bool shouldRepaint(_BallPainter old) => old.show != show || old.pixels != pixels;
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
        ..drawLine(
          from,
          end,
          Paint()
            ..color = colour.withAlpha(190)
            ..strokeWidth = 1.8
            ..strokeCap = StrokeCap.round,
        )
        ..drawCircle(end, 3, Paint()..color = colour);
    }
  }

  @override
  bool shouldRepaint(_Shots old) => old.lines != lines;
}
