/// Where everybody and everything of one ball is at a second, for the flat view. The web has the same in match/places.ts, and both
/// are held to the same places.json: a number changed here changes there too. Nothing is by chance, and nothing depends on an
/// earlier picture.
///
/// Metres of the picture: x to the right, y down the page and z up, from the middle of the striker's stumps; the bowler's are at
/// the bottom. A right-hander's off side is on the left. Seconds of the ball, from the bowler's hand on.
library;

import 'dart:math';
import 'dart:ui';

import 'game.dart';
import 'oval.dart';

/// The middle of the view, and how many metres it is wide.
typedef Eye = ({double x, double y, double wide});
typedef At = ({double x, double y, double z});

enum Role { bat, bowl, keep, field, umpire }

/// What somebody does. How far they are with it is [Someone.part].
enum Act {
  stand,
  ready,
  keep,
  run,
  bowl,
  defend,
  work,
  drive,
  loft,
  cut,
  pull,
  sweep,
  leave,
  take,
  throws,

  /// On one knee.
  down,
  dive,
  appeal,
  cheer,
  out,
  four,
  six,
  wide,
}

const strokes = {Act.defend, Act.work, Act.drive, Act.loft, Act.cut, Act.pull, Act.sweep, Act.leave};

class Someone {
  const Someone(
    this.id,
    this.role,
    this.x,
    this.y, {
    this.turn = 0,
    this.act = Act.stand,
    this.part = 0,
    this.pace = 0,
    this.left = false,
    this.high = 0.3,
  });
  final String id;
  final Role role;
  final double x, y;

  /// Where the chest faces: 0 down the page, a quarter turn to the right of it.
  final double turn;
  final Act act;

  /// Strides of a run, one for two steps, which go on counting; from 0 to 1 for everything else.
  final double part;

  /// Metres a second.
  final double pace;
  final bool left;

  /// How high the hands take the ball.
  final double high;
}

enum Did { took, dropped, misfielded }

class Places {
  const Places({
    required this.eye,
    this.ball,
    this.held,
    this.way = const [],
    this.trail = 1,
    this.review,
    this.people = const [],
    this.wickets = const (-1, -1),
    this.rope = -1,
    this.word,
    this.six,
  });
  final Eye eye;

  /// A ball that lies in the sea is not there.
  final At? ball;

  /// Who has the ball in the hands.
  final String? held;

  /// Where the ball came from, the oldest first.
  final List<At> way;

  /// How much of that is still seen, from 1 to 0.
  final double trail;

  /// While the third umpire looks at the ball again.
  final Review? review;
  final List<Someone> people;

  /// Seconds since the bails fell at the striker's and at the bowler's end, below 0 while they lie.
  final (double, double) wickets;

  /// Seconds since the ball touched the rope, below 0 before.
  final double rope;

  /// Who has just had the ball, and where they are.
  final (String id, Did did, Offset at)? word;

  /// Where a six came down, how far that is from the bat, and whether in the sea.
  final ({Offset at, int metres, double since, bool sea})? six;
}

enum Finding { pitched, hit, stumps, edge, wide }

/// One finding of the third umpire; [against] speaks for the bowler.
typedef Mark = ({Finding of, Offset at, String text, bool against, double shows, double z});

/// What the third umpire sees, all of it on the ground: the ball's way, and what counts of it one after the other.
class Review {
  const Review({required this.shows, required this.ball, required this.way, required this.on, required this.marks, this.line, this.height});

  /// How much of it is there instead of the people, from 0 to 1.
  final double shows;
  final Offset ball;
  final List<Offset> way;

  /// The way to the stumps it would have gone on from the pad.
  final List<Offset> on;

  /// Where a ball becomes wide on the side it went, or the height above which it does. A ball stored without them has only the
  /// line outside off.
  final double? line, height;

  /// How far in front of the stumps that is judged.
  static const crease = _contact;
  final List<Mark> marks;
}

/// All that the places depend on. Its times are seconds of the ball too: when the film starts, when the outcome is known, its end.
class Scene {
  const Scene(
    this.ball, {
    required this.starts,
    required this.settles,
    required this.ends,
    required this.wide,
    this.keeper,
    this.leftHanded = false,
    this.spins = false,
    this.calm = false,
  });
  final Ball ball;
  final double starts, settles, ends;

  /// Metres across the whole ground.
  final double wide;
  final String? keeper;
  final bool leftHanded, spins;

  /// No movement of the picture wanted.
  final bool calm;
}

const _g = 9.81, _middle = Offset(0, 9), _close = (x: 0.0, y: 9.0, wide: 30.0);

/// For a review: where the ball pitches, the pad and the stumps, with room for the words on the right.
const _wicket = (x: 2.4, y: 4.6, wide: 15.0);

/// The engine's `wideGuidelineMm`, for balls that do not say their line.
const _wide = 0.889;

/// Where bat and ball meet, and the lines the batters run between.
const _contact = 1.55, _home = 1.0, _away = pitchLength - 1, _hand = 2.15;

/// Round the grass of the whole ground is this much of sand, then the sea.
const sand = 3.5, _fastest = 7.0, _never = double.infinity;

/// Of a ball: its middle is no lower.
const _radius = 0.036;

/// For someone who was there, as the server says.
const _quickest = 8;

double _mix(double a, double b, double u) => a + (b - a) * u;
Offset _between(Offset a, Offset b, double u) => Offset(_mix(a.dx, b.dx, u), _mix(a.dy, b.dy, u));
double _far(Offset a, Offset b) => (a - b).distance;
double _part(double v) => v.clamp(0.0, 1.0);
double _soft(double v) {
  final u = _part(v);
  return u * u * (3 - 2 * u);
}

double _towards(Offset a, Offset b) => atan2(b.dx - a.dx, b.dy - a.dy);

/// From [a] on the way to [b], so many [metres] far; past it when that is further.
Offset _along(Offset a, Offset b, double metres) {
  final d = _far(a, b);
  return d < 1e-6 ? a : _between(a, b, metres / d);
}

At _up(Offset p, double z) => (x: p.dx, y: p.dy, z: z);
Offset _ground(At p) => Offset(p.x, p.y);

/// Through the air from one point to another, falling as things do. [bends] is how far it swings aside in all.
At _flown(At from, At to, double u, double takes, [double bends = 0]) {
  final t = u * takes, rise = (to.z - from.z + _g * takes * takes / 2) / takes;
  return (x: _mix(from.x, to.x, u) - bends * u * (1 - u), y: _mix(from.y, to.y, u), z: max(0, from.z + rise * t - _g * t * t / 2));
}

// ---------- Someone's way ----------

class _Leg {
  _Leg(this.from, this.to, this.starts, this.ends, this.rise, this.fall);
  final Offset from, to;
  final double starts, ends, rise, fall;

  /// The share of it that is behind someone who gets going in its first part [rise] and slows down in its last part [fall].
  double share(double t) {
    final u = _part((t - starts) / (ends - starts)), top = 1 / (1 - rise / 2 - fall / 2);
    if (u < rise) return top * u * u / (2 * rise);
    if (u <= 1 - fall) return top * (u - rise / 2);
    return 1 - top * (1 - u) * (1 - u) / (2 * fall);
  }
}

class _Way {
  _Way(this.home) : last = home;
  final Offset home;
  Offset last;
  final _legs = <_Leg>[];
  double _free = -_never;

  /// Goes to [to] between two moments, or later when still on the way before.
  void go(Offset to, double starts, double ends, [double rise = 0.25, double fall = 0.25]) {
    final from = max(starts, _free);
    if (ends <= from) return;
    _legs.add(_Leg(last, to, from, ends, rise, fall));
    last = to;
    _free = ends;
  }

  /// Runs there as fast as people do and waits, and is there at [by] however fast that is.
  void run(Offset to, double starts, double by, [double pace = _fastest]) {
    go(to, starts, min(by, there(to, starts, pace)), 0.15, 0.1);
  }

  /// When someone who runs there arrives.
  double there(Offset to, double starts, [double pace = _fastest]) => max(starts, _free) + 0.4 + _far(last, to) / pace;

  /// Walks there without a hurry.
  void walk(Offset to, double starts, [double pace = 1.6]) {
    final from = max(starts, _free);
    go(to, from, from + 0.3 + _far(last, to) / pace);
  }

  Offset at(double t) {
    final leg = _legs.where((l) => l.starts <= t).lastOrNull;
    return leg == null ? home : _between(leg.from, leg.to, leg.share(t));
  }

  /// How many metres were walked up to [t].
  double walked(double t) => _legs.fold(0, (sum, l) => sum + _far(l.from, l.to) * l.share(t));
}

typedef _Doing = ({Act act, double from, double to, double high});

class _Player {
  _Player(this.id, this.role, this.way, {this.left = false, this.faces});
  final String id;
  final Role role;
  _Way way;
  final bool left;
  final double? faces;
  final acts = <_Doing>[];

  void does(Act act, double from, double to, [double high = 0]) => acts.add((act: act, from: from, to: to, high: high));
}

// ---------- The ball ----------

/// A six comes down at least so many metres beyond the rope, as one that falls on it looks like a four or a catch.
const _clears = 6;

/// How a ball goes off: metres to its first bounce, the highest it gets, and metres a second.
typedef _Off = ({double carry, double peak, double speed, bool caught, int boundary});

/// Someone put a catch down or let the ball through: from there it goes on elsewhere.
typedef _Slip = ({String id, Did did, double at, At spot});

/// Off someone's hands: it falls, and rolls out to where it was stopped or over the rope; a six is parried over that.
_Off _parried(At from, Offset to, double takes, int boundary) {
  if (boundary == 6) return (carry: 0, peak: from.z + 1.2, speed: 0, caught: false, boundary: boundary);
  final reach = _far(_ground(from), to), falls = sqrt(2 * from.z / _g);
  final carry = min(0.5 * reach, (boundary == 4 ? 1.2 : 1.5) * reach * falls / takes);
  return (carry: carry, peak: from.z, speed: 0, caught: false, boundary: boundary);
}

/// The ball's way from the bat: through the air to its first bounce, then hopping and rolling to where it was stopped.
class _Hit {
  _Hit(this.from, this.to, this.takes, _Off off) {
    final said = off.carry, top = max(off.peak, from.z), speed = off.speed;
    _reach = _far(_ground(from), to);
    _carry = off.boundary == 6
        ? max(said, _reach + _clears)
        : off.caught
        ? max(said, _reach)
        : min(said, 0.97 * _reach);
    _arch = (2 * top - from.z + 2 * sqrt(top * (top - from.z))) / 4;
    _drops = sqrt(2 * _g * top);
    if (_carry >= _reach) {
      lands = takes / (1 - pow(1 - _reach / _carry, 1 / 1.15));
    } else {
      final hangs = sqrt(2 * (top - from.z) / _g) + _drops / _g;
      lands = min(min(hangs, speed > 1 && _carry > 0.5 ? _carry / (0.8 * speed) : hangs), 0.8 * takes);
    }
    _rolls = max(0.01, takes - lands);
    _slows = _carry > 0.5 ? (1.15 * _carry / lands * _rolls / max(0.1, _reach - _carry)).clamp(1, 2.2) : 1.6;
  }
  final At from;
  final Offset to;
  final double takes;
  late final double lands, _reach, _carry, _arch, _drops, _rolls, _slows;

  /// How far over the end of its way it came down.
  Offset get lies => _along(_ground(from), to, _carry);

  /// And from the middle of the ground.
  double get out => _far(lies, _middle);

  /// [t] seconds after the bat.
  At at(double t, int boundary) {
    final u = _part(t / lands), high = _carry >= _reach;
    var gone = high ? _carry * (1 - pow(1 - u, 1.15)) : _carry * u + (_reach - _carry) * (1 - pow(1 - _part((t - lands) / _rolls), _slows));
    // Over the rope it runs out in the sand.
    if (boundary == 4 && t > takes) gone += 2.6 * (1 - exp(-3 * (t - takes)));
    if (boundary == 6 && t > lands) gone += 1.8 * (1 - exp(-2.5 * (t - lands)));
    final z = t < lands ? max(0.0, from.z * (1 - u) + 4 * _arch * u * (1 - u)) : _hops(t - lands, boundary == 6 ? 0.2 : 0.45);
    return _up(_along(_ground(from), to, gone), z);
  }

  double _hops(double t, double keeps) {
    for (var up = _drops * keeps; up > 0.5; up *= 0.5) {
      final lasts = 2 * up / _g;
      if (t < lasts) return up * t - _g * t * t / 2;
      t -= lasts;
    }
    return 0;
  }
}

// ---------- What the third umpire finds ----------

typedef _Judged = (String text, bool against);

/// From the middle of the stumps to that of a ball that just touches them, and the height of one that just clips the bails.
const _touch = 0.1145 + 0.036, _bails = 0.711 + 0.036;

/// The three questions of an LBW, by the engine's rule (engine/src/attempt.cpp). Its technology sees a few millimetres wrong, and
/// the decision counts: where the exact way says otherwise, the words follow the decision.
(_Judged pitched, _Judged hit, _Judged stumps) _judged(Ball b) {
  final padX = b.track('padX'), bounceX = b.track('bounceX');
  final out = b.review?['out'] == true, call = b.review?['umpiresCall'] == true, sure = out || call;
  final pitched = sure || bounceX >= -_touch, inLine = padX.abs() <= _touch;
  final left = b.shot == 'leave' && padX > 0, hit = sure || inLine || left;
  return (
    pitched ? (bounceX > _touch ? 'Pitched outside off' : 'Pitched in line', true) : ('Pitched outside leg', false),
    hit ? (inLine || !left ? 'Hit in line' : 'Outside off, no shot', true) : (padX > 0 ? 'Hit outside off' : 'Hit outside leg', false),
    call
        ? ('Umpire’s call', b.review?['given'] == true)
        : out
        ? ('Would hit', true)
        : b.track('stumpZ') > _bails
        ? ('Would go over', false)
        : b.track('stumpX').abs() > _touch || (pitched && hit)
        ? ('Would miss', false)
        : ('Would hit', true),
  );
}

// ---------- One ball ----------

/// Everything that is known of a ball before its first picture; [at] any second it tells the places.
class Played {
  Played(this.scene) {
    final b = scene.ball, fielding = b.fielding, boundary = b.boundary, out = b.out, settles = scene.settles;
    final String? how = out?['how'];
    final side = _side = scene.leftHanded ? 1 : -1;
    final runOut = how == 'run out', dead = b.track('dead'), contact = b.contact;
    final field = [
      for (final p in b.field) (id: p['player'] as String, at: Offset(side * (p['x'] as num).toDouble(), (p['y'] as num).toDouble())),
    ];

    // The pitch takes some of the speed, and a bounce at the bat or the hand is none.
    meets = 18 / max(12, b.track('speed'));
    final bounceY = b.track('bounceY'), before = 18.4 - bounceY;
    bounces = b.j['tracking']?['pitched'] == true && bounceY > _contact + 0.1 && bounceY < 17
        ? meets * before / (before + (bounceY - _contact) / 0.85)
        : 0;
    _missed = contact == 'none';
    passes = _missed ? meets * 1.115 : meets + 0.12;
    _bowled = how == 'bowled';
    stops = _bowled ? passes : meets + max(0.15, b.track('end'));

    final bowls = field.where((p) => p.id == b.bowler).firstOrNull?.at ?? Offset(side * 0.55, 18.4);
    // The side of the pitch the bowler runs in on, as the partner stands on the other.
    final lane = bowls.dx < 0 ? -1 : 1;
    _from = _up(bowls, _hand);
    final flight = b.flight;
    double way(String key) => ((flight[key] ?? 0) as num).toDouble();
    _bat = (x: side * b.track('batX'), y: _contact, z: max(0.05, way('batZ')));
    _bounce = (x: side * b.track('bounceX'), y: bounceY, z: 0.04);
    _stumps = (x: side * way('stumpX'), y: 0, z: max(0.05, way('stumpZ')));
    final end = _end = Offset(side * b.track('endX'), b.track('endY'));
    final caught = how == 'caught';
    final _Off own = (carry: b.track('carry'), peak: b.track('peak'), speed: b.track('exitSpeed'), caught: caught, boundary: boundary);
    var from = _missed ? _stumps : _bat;
    _off = _missed ? passes : meets;

    // ---- Whom it slipped, and its ways from one to the next

    final all = <_Slip>[
      for (final (did, String? id, m) in [
        (Did.dropped, fielding['dropped'], b.dropped),
        (Did.misfielded, fielding['misfielded'], b.misfielded),
      ])
        if (id != null && m != null) (id: id, did: did, at: meets + m.seconds, spot: (x: side * m.x, y: m.y, z: m.z)),
    ];
    final slips = _slips = [
      for (final s in all)
        if (s.at < stops) s,
    ];
    for (final (i, s) in slips.indexed) {
      final start = from, takes = max(0.05, s.at - _off), flies = s.did == Did.dropped || (_missed && i == 0 && takes < 1.2);
      final _Off off = i > 0
          ? _parried(start, _ground(s.spot), takes, 0)
          : (carry: own.carry, peak: own.peak, speed: own.speed, caught: false, boundary: 0);
      final rolls = _Hit(start, _ground(s.spot), takes, off);
      At at(double since) => flies ? _flown(start, s.spot, _part(since / takes), takes) : rolls.at(min(since, takes), 0);
      _ways.add((from: _off, at: at));
      from = (x: s.spot.x, y: s.spot.y, z: max(_radius, at(takes).z));
      _off = s.at;
    }
    final left = slips.isEmpty ? stops - _off : max(0.05, stops - _off);
    _hit = _Hit(from, end, left, slips.isEmpty ? own : _parried(from, end, left, boundary));
    if (slips.isNotEmpty) {
      final start = from;
      _ways.add((from: _off, at: (since) => caught ? _flown(start, _up(end, 1.4), _part(since / left), left) : _hit.at(since, boundary)));
    }

    // ---- Who goes for it, and where it is thrown

    final String? named = out?['fielder'] ?? fielding['stopped'];
    final String? lapsed = all.isEmpty ? fielding['dropped'] ?? fielding['misfielded'] : null;
    final free = field.where((p) => !slips.any((s) => s.id == p.id));
    final chased = free.isEmpty ? null : free.reduce((a, c) => _far(a.at, end) <= _far(c.at, end) ? a : c).id;
    final hunts = _bowled ? null : (boundary > 0 ? lapsed : named) ?? chased;
    final broke = b.broken, past = boundary > 0 || broke != null ? null : b.missed;
    final astray = _astray = boundary > 0 || broke != null
        ? null
        : all.where((s) => s.at >= stops && !(past != null && meets + past.seconds > s.at)).firstOrNull;
    // Thrown past a wicket it went on nearly straight.
    double detour(_Slip s, double y) => _far(end, Offset(0, y)) + _far(Offset(0, y), _ground(s.spot));
    final aimed = (broke ?? past)?.striker ?? (astray == null ? null : detour(astray, 0) < detour(astray, pitchLength));
    int count(String kind) => b.j[kind] as int? ?? 0;
    final int completed = b.bat + count('byes') + count('legByes') + max(0, count('wides') - 1);
    final laps = runOut ? completed + 1 : b.crossings;
    // On an odd run the striker makes for the bowler's end.
    final guessed = runOut ? (out?['batter'] == b.batter) != laps.isOdd : b.crossings.isOdd || end.dy < pitchLength / 2;
    final strikers = aimed ?? guessed;
    final target = _target = Offset(0, strikers ? 0 : pitchLength);
    final usual = strikers ? scene.keeper : b.bowler, alone = hunts == usual && _far(end, target) < 8;
    final flies = (_far(end, target) / 26).clamp(0.3, 2.4), direct = fielding['direct'] == true;
    // Without a run out only when it is there before the ball is dead: else whoever has it keeps it.
    final urgent = runOut || direct || fielding['missedRunOut'] != null;
    final inTime = b.crossings > 0 && dead >= stops + 0.4 + (alone ? _far(end, target) / _fastest : flies);
    final needed = boundary == 0 && !caught && !_bowled && (urgent || inTime);
    var back = needed ? max(dead, stops + 0.5) : _never;
    _throws = needed ? back - min(flies, back - stops - 0.2) : _never;
    if (aimed != null) {
      var comes = 0.0;
      if (broke != null) {
        comes = meets + broke.seconds - (direct ? 0 : 0.12);
      } else if (past != null) {
        comes = meets + past.seconds;
      } else if (astray != null) {
        final there = _far(end, target), on = _far(target, _ground(astray.spot));
        comes = _mix(stops + 0.3, astray.at, there / max(0.1, there + on));
      }
      back = max(stops + 0.15, comes);
      _throws = max(stops + 0.05, back - flies);
    }
    _back = back;
    _wild = fielding['missedRunOut'] != null || astray != null;
    // With time left the batters run on, and someone has to fetch it.
    _rolls = past != null && astray == null ? (2.5 * (dead - back)).clamp(3, 20) : 3;

    // ---- The wickets

    var broken = (_never, _never);
    if (_bowled) broken = (passes, _never);
    if (how == 'hit wicket') broken = (meets + 0.15, _never);
    if (how == 'stumped') broken = (stops + 0.4, _never);
    // Of a direct hit after a throw that missed nobody says where it was.
    if (runOut || (direct && aimed == null)) {
      final falls = back + (direct ? 0 : 0.12);
      broken = strikers ? (falls, broken.$2) : (broken.$1, falls);
    }
    _broken = broken;
    final breaks = min(broken.$1, broken.$2);
    quiet = [stops, dead, if (back.isFinite) back, if (breaks.isFinite) breaks, ?astray?.at].reduce(max);

    // ---- The fielders

    final judged = how == 'lbw' || runOut || b.review != null;
    final joy = out == null ? _never : max(quiet + 0.2, judged ? settles : 0.0);
    final lost = contact == 'pad' && b.j['appeal'] != null;
    for (final p in field) {
      final role = p.id == b.bowler
          ? Role.bowl
          : p.id == scene.keeper
          ? Role.keep
          : Role.field;
      final player = _Player(p.id, role, _Way(p.at), left: role == Role.bowl && lane * side > 0);
      var way = player.way, reacts = meets + 0.2;
      if (role == Role.bowl) {
        final runs = scene.spins ? 3.4 : 6.2, from = min(-0.5, scene.starts);
        way = player.way = _Way(p.at - Offset(lane * 0.05 * runs * from, runs * from));
        way
          ..go(p.at, from, 0, 0.12, 0.02)
          ..go(p.at + Offset(lane * 1.8, -runs * 0.35), 0, 0.8, 0.02, 0.8);
        player.does(Act.bowl, -0.32, 0.4);
        reacts = max(0.7, reacts);
      } else if (role == Role.keep) {
        player.does(Act.keep, scene.starts, meets * 0.6);
      } else {
        // They walk in with the bowler.
        way.go(_along(p.at, _middle, _far(p.at, _middle) > 20 ? 1.6 : 0.3), scene.starts + 0.1, -0.05);
        player.does(Act.ready, -0.3, reacts);
      }

      void lets(_Slip s, double starts) {
        final to = _ground(s.spot), most = max(0.0, _quickest * (s.at - starts));
        way.run(_along(way.last, to, (_far(way.last, to) - 0.4).clamp(0, most)), starts, s.at);
        player.does(Act.take, s.at - 0.3, s.at + 0.1, s.spot.z.clamp(0.1, 2));
        _lapses.add((id: s.id, did: s.did, at: s.at));
      }

      final slipped = slips.where((s) => s.id == p.id);
      for (final s in slipped) {
        lets(s, role == Role.keep && _missed ? meets * 0.4 : reacts);
        reacts = s.at + 0.3;
      }
      // Not to where it was stopped before it was turned aside.
      final turned = slips.lastOrNull;
      if (turned != null && p.id == hunts) {
        reacts = min(max(reacts, stops - 0.45 - _far(way.last, end) / _fastest), max(reacts, turned.at + 0.2));
      }

      if (p.id == hunts) {
        _hunter = player;
        // Too late for a boundary, however fast; and a six goes over someone who looks after it, not into the hands.
        if (boundary == 6) {
          final ahead = _towards(_ground(_bat), end), dx = sin(ahead), dy = cos(ahead), from = way.last - end;
          final beside = from.dx * dy - from.dy * dx < 0 ? -7 : 7;
          final goal = end + Offset(-5 * dx + beside * dy, -5 * dy - beside * dx);
          way.run(_along(way.last, goal, max(0, min(_fastest * (stops - reacts), _far(way.last, goal)))), reacts, stops + 0.8);
        } else if (boundary > 0) {
          final far = max(0.0, min(_fastest * (stops - reacts), _far(way.last, end) - 4));
          way.run(_along(way.last, end, far), reacts, stops + 0.8);
        } else if (!lost || role == Role.field) {
          // Beside the ball, so that it is in front of the hands.
          final beside = _along(end, way.last, min(0.5, _far(end, way.last)));
          way.run(beside, role == Role.keep && _missed && turned == null ? meets * 0.4 : reacts, stops - 0.05);
          final z = (turned == null ? _hit.at(stops - meets, 0) : _ballAt(stops)).z;
          player.does(Act.take, stops - 0.3, stops, caught ? 1.4 : z.clamp(0.1, 1.2));
        }
        if (how == 'stumped') {
          way.go(Offset(0.25 * way.last.dx.sign, -0.75), stops, stops + 0.4, 0.15, 0.1);
          player.does(Act.take, stops, stops + 0.4, 0.7);
        }
      } else if (p.id == lapsed) {
        final at = _nearestTo(way.last, reacts + 0.2), ball = _ballAt(at), to = _ground(ball);
        _lapses.add((id: p.id, did: fielding['dropped'] == p.id ? Did.dropped : Did.misfielded, at: at));
        way.run(_along(way.last, to, max(0, min(_far(way.last, to) - 0.4, _fastest * (at - reacts)))), reacts, at);
        player.does(Act.take, at - 0.3, at + 0.1, ball.z.clamp(0.1, 2));
      } else if (!_missed && role == Role.field && slipped.isEmpty) {
        final near = _far(way.last, end);
        way.run(_along(way.last, end, near < 32 ? min(6, 0.3 * near) : 1.8), reacts + 0.15, stops + 1.2, 4);
      }
      if (astray != null && p.id == astray.id) lets(astray, max(way.last == p.at ? reacts : stops, _throws));
      _players.add(player);
    }
    _lapses.sort((a, c) => a.at.compareTo(c.at));

    // ---- Whoever waits for the throw

    final waits = _along(target, end, -0.7);
    if (back.isFinite) {
      final near = _players.where((p) => p != _hunter).toList()
        ..sort((a, c) => _far(a.way.home, target).compareTo(_far(c.way.home, target)));
      _taker = alone ? _hunter : near.where((p) => hunts == usual || p.id == usual).firstOrNull;
      bool slipped(_Player? p) => _lapses.any((s) => s.id == p?.id);
      if (!alone && slipped(_taker)) {
        // Someone else, and bowler and keeper leave their places only when nobody can be there in time.
        final others = near.where((p) => !slipped(p));
        _taker =
            others.where((p) => p.role == Role.field && p.way.there(waits, meets + 0.3) <= back - 0.1).firstOrNull ??
            others.where((p) => p.role != Role.field).firstOrNull ??
            _taker;
      }
    }

    // ---- Whom it slipped goes after it a few steps and down on a knee, until someone else has it

    for (final (i, s) in _lapses.indexed) {
      final p = _players.where((p) => p.id == s.id).firstOrNull;
      if (p == null || p == _hunter || p == _taker) continue;
      final last = p.way.last, before = s.at < stops, until = before ? stops : quiet;
      final next = before ? _ground(_ballAt(min(stops, i + 1 < _lapses.length ? _lapses[i + 1].at : stops))) : last;
      final most = (3.5 * (until - s.at - 0.7)).clamp(0.0, 2.5), goal = _along(last, next, (_far(last, next) - 1.2).clamp(0, most));
      final starts = s.at + 0.3, steps = _far(last, goal) > 0.3;
      final downs = steps ? p.way.there(goal, starts, 3.5) : s.at + 0.6;
      if (steps) {
        p.way.run(goal, starts, until, 3.5);
      } else {
        p.does(Act.take, s.at + 0.15, downs, 0.1);
      }
      if (until - downs > 0.6) p.does(Act.down, downs, until + 0.15);
    }

    if (back.isFinite) {
      final hunter = _hunter, taker = _taker, others = _players.where((p) => p != hunter);
      taker?.way.run(waits, taker == hunter ? stops + 0.1 : meets + 0.3, back - 0.1);
      if (taker != hunter) {
        hunter?.does(Act.throws, _throws - 0.25, _throws + 0.35);
        taker?.does(Act.take, back - 0.35, back, 0.9);
      }
      if (_rolls > 3 && hunter != null) {
        final lies = _along(target, hunter.way.at(_throws), -_rolls), rest = others.where((p) => p != taker);
        final fetcher = _fetcher = rest.isEmpty ? null : rest.reduce((a, c) => _far(a.way.last, lies) <= _far(c.way.last, lies) ? a : c);
        fetcher?.way.run(_along(lies, fetcher.way.last, 0.5), back + 0.2, dead - 0.05);
        fetcher?.does(Act.take, dead - 0.3, dead, 0.1);
      }
    }

    // ---- The batters

    final guard = Offset(-0.85 * side, _home + 0.3);
    final striker = _Player(b.batter, Role.bat, _Way(guard), left: scene.leftHanded, faces: side * pi / 2);
    striker.way.go(guard + Offset((side * b.track('batX')).clamp(-0.6, 0.6), 0), meets - 0.4, meets - 0.05);
    striker.does(strokes.firstWhere((s) => s.name == b.shot, orElse: () => Act.defend), meets - 0.32, meets + 0.32);
    final partner = _Player(b.nonStriker ?? 'partner', Role.bat, _Way(Offset(-2.3 * lane, _away)));
    partner.way.go(Offset(-2.3 * lane, _away - 1.6), -0.2, meets + 0.1);
    final leaves = meets + 0.4, last = max(dead, leaves + 2.2 * laps);
    for (final p in [striker, partner]) {
      final first = p == striker, x = first ? 1.5 * lane : -1.9 * lane;
      for (var n = 1; n <= laps; n++) {
        final late = runOut && n == laps && out?['batter'] == p.id;
        final from = leaves + (last - leaves) * (n - 1) / laps, by = late ? breaks + 0.3 : leaves + (last - leaves) * n / laps;
        final down = n.isOdd == first;
        // Out at the wicket this lap began at: sent back, and too late.
        if (late && broke?.striker == down) {
          final half = (from + breaks) / 2, near = down ? _home : _away, there = down ? _away : _home;
          p.way
            ..go(Offset(x, _mix(near, there, min(0.35, 5 * (half - from) / (_away - _home)))), from, half, 0.2, 0.3)
            ..go(Offset(x, near), half, by, 0.3, 0.1);
          continue;
        }
        p.way.go(Offset(x, down ? _away : _home), from, by, n == 1 ? 0.2 : 0.1, n == laps ? 0.12 : 0.1);
      }
      if (laps == 0 && !first) p.way.walk(Offset(-2.3 * lane, _away), stops + 0.3, 2);
    }
    if (b.nonStriker != null) _players.add(partner);
    _players.add(striker);

    // ---- The umpires, clear of the bowler and of who stands at square leg

    bool taken(Offset at) => field.any((p) => _far(p.at, at) < 5);
    var square = Offset(-side * 22, 0.8);
    if (taken(square)) square = taken(Offset(-square.dx, 0.8)) ? Offset(square.dx * 0.7, 0.8) : Offset(-square.dx, 0.8);
    final sign = how != null && !_bowled && !runOut
        ? Act.out
        : boundary == 6
        ? Act.six
        : boundary == 4
        ? Act.four
        : count('wides') > 0
        ? Act.wide
        : null;
    final main = _Player('umpire', Role.umpire, _Way(Offset(-1.3 * lane, pitchLength + 2.8)), faces: pi);
    // Out of the way of the runs and of a throw, on the side where the ball is not.
    if (!_bowled && _far(end, _middle) > 16) main.way.run(Offset(end.dx < 0 ? 9 : -9, pitchLength + 2), meets + 0.15, _never, 4);
    final other = _Player('square umpire', Role.umpire, _Way(square));
    // Whoever stands at that end sees a run out.
    if (sign != null || runOut) (runOut && strikers ? other : main).does(sign ?? Act.out, settles, settles + 0.5);
    _players.addAll([main, other]);

    // ---- What comes after

    final hero = _hunter?.way.last ?? _players.where((p) => p.role == Role.bowl).firstOrNull?.way.last ?? target;
    for (final (i, p) in _players.indexed) {
      final way = p.way, bowls = p.role == Role.bowl;
      if (lost && (bowls || p.role == Role.keep)) p.does(Act.appeal, meets + 0.35, meets + 0.8);
      if (p.role == Role.umpire) continue;
      if (p.role == Role.bat) {
        if (p.id == out?['batter']) way.walk(Offset(-side * 16, 8), joy + 0.3, 1.4);
      } else if (joy < _never) {
        final away = _far(way.last, hero), wait = joy + (i % 4) * 0.1;
        if (away > 4 && away < 45) way.run(_along(hero, way.last, 2.5 + (i % 3) * 0.8), wait, _never, 4.5);
        p.does(Act.cheer, joy + (i % 4) * 0.12, joy + 0.5 + (i % 4) * 0.12);
      } else {
        way.walk(bowls ? Offset(_from.x * 3, pitchLength + 5) : way.home, quiet + 0.5 + (i % 4) * 0.15);
      }
    }
  }

  final Scene scene;

  /// When nobody moves any more.
  late final double rests = [
    quiet + 2,
    scene.ends,
    for (final p in _players) ...[p.way._free, for (final a in p.acts) a.to + _signs + _sinksIn],
  ].where((t) => t.isFinite).reduce(max);

  /// All that a review of this ball finds in the end.
  late final List<Mark> found = _review(scene.ends - 0.7)?.marks ?? const [];

  /// Where the ball is stopped, or goes over the rope.
  Offset get stop => _end;

  /// When the ball bounces, or 0; when it is at the bat, at the stumps if nothing stopped it, and where it is stopped.
  late final double bounces, meets, passes, stops;

  /// When all that happens in this ball has happened.
  late final double quiet;

  late final int _side;
  late final At _from, _bat, _bounce, _stumps;
  late final Offset _end, _target;

  /// The ball's last way, and when it set off on it.
  late final _Hit _hit;
  late double _off;

  /// Its ways one after the other, when it slipped someone before it was stopped.
  final _ways = <({double from, At Function(double since) at})>[];
  late final List<_Slip> _slips;

  /// The throw that slipped someone after that.
  late final _Slip? _astray;
  final _lapses = <({String id, Did did, double at})>[];

  /// The throw missed, and rolls so many metres on.
  late final bool _wild;
  late final double _rolls;
  late final bool _missed, _bowled;
  late double _throws;
  late final double _back;
  late final (double, double) _broken;
  final _players = <_Player>[];

  /// The last one fetches a throw that missed.
  _Player? _hunter, _taker, _fetcher;

  /// The moment after [from] in which the hit ball is nearest to someone.
  double _nearestTo(Offset who, double from) {
    var best = from;
    for (var t = from; t < stops; t += 0.05) {
      if (_far(_ground(_ballAt(t)), who) < _far(_ground(_ballAt(best)), who)) best = t;
    }
    return best;
  }

  // ---- The ball

  /// Into the sea.
  bool get _sinks => scene.ball.boundary == 6 && _hit.out > scene.wide / 2 + sand;

  At _ballAt(double t) {
    final bends = _side * scene.ball.track('swing');
    if (t < meets) {
      if (bounces == 0) return _flown(_from, _bat, t / meets, meets, bends);
      if (t < bounces) return _flown(_from, _bounce, t / bounces, bounces, bends);
      return _flown(_bounce, _bat, (t - bounces) / (meets - bounces), meets - bounces);
    }
    if (_bowled) {
      if (t < passes) {
        final into = (x: _stumps.x.clamp(-0.12, 0.12), y: _stumps.y, z: _stumps.z.clamp(0.1, 0.7));
        return _flown(_bat, into, (t - meets) / (passes - meets), passes - meets);
      }
      final u = 1 - exp(-2 * (t - passes));
      return (x: _stumps.x + 0.5 * _side * u, y: -2.6 * u, z: max(0, 0.4 - 1.6 * (t - passes)));
    }
    if (_ways.isNotEmpty) {
      final way = _ways.where((w) => t >= w.from).lastOrNull;
      return way == null ? _flown(_bat, _stumps, (t - meets) / (passes - meets), passes - meets) : way.at(t - way.from);
    }
    if (_missed) {
      // Before the stumps when the keeper takes it there.
      final behind = _end.dy < 0;
      if (t < passes && behind) return _flown(_bat, _stumps, (t - meets) / (passes - meets), passes - meets);
      final begins = behind ? passes : meets, takes = max(0.05, stops - begins);
      if (stops - begins < 1.2) return _flown(behind ? _stumps : _bat, _up(_end, 0.8), _part((t - begins) / takes), takes);
    }
    final p = _hit.at(t - (_missed ? passes : meets), scene.ball.boundary);
    // Into the hands and not at the feet.
    return scene.ball.out?['how'] == 'caught' ? (x: p.x, y: p.y, z: max(p.z, 1.4 * _soft((t - stops) / 0.4 + 1))) : p;
  }

  /// And who holds it.
  (At?, String?) _ball(double t) {
    final b = scene.ball, hunter = _hunter, taker = _taker, direct = b.fielding['direct'] == true;
    if (t < 0) return (_up(_players.where((p) => p.id == b.bowler).firstOrNull?.way.at(t) ?? _ground(_from), _hand), b.bowler);
    if (_sinks && t > _off + _hit.lands) return (null, null);
    final loose = b.boundary > 0 || (b.contact == 'pad' && b.j['appeal'] != null && hunter?.role != Role.field);
    if (t <= stops || loose || hunter == null) return (_ballAt(t), null);
    (At, String) has(_Player p) => (_up(p.way.at(t), 1.1), p.id);
    if (t < _throws || taker == hunter) return has(hunter);
    final from = _up(hunter.way.at(_throws), 1.8), takes = _back - _throws;
    if (t < _back) return (_flown(from, _up(_target, direct ? 0.5 : 0.9), (t - _throws) / takes, takes), null);
    if (!direct && taker != null && !_wild) return has(taker);
    if (_fetcher case final fetcher? when t >= b.track('dead')) return has(fetcher);
    final z = max(0.0, 0.4 - 1.5 * (t - _back));
    if (_astray case (:final at, :final spot, id: _, did: _)) {
      final to = _ground(spot);
      if (t < at) return (_up(_between(_target, to, (t - _back) / (at - _back)), z), null);
      return (_up(_along(to, _target, -3 * (1 - exp(-2 * (t - at)))), z), null);
    }
    // Past the stumps or off them, and rolling out.
    return (_up(_along(_target, _ground(from), -_rolls * (1 - exp(-6 / _rolls * (t - _back)))), z), null);
  }

  // ---- The people

  static const _signs = 2.2, _sinksIn = 0.4;

  Someone _person(_Player p, double t, At? ball) {
    final at = p.way.at(t), was = p.way.at(t - 0.04), next = p.way.at(t + 0.04), pace = _far(was, next) / 0.08;
    final now = p.acts.where((a) => t >= a.from && t <= a.to).lastOrNull;
    final kept = p.acts.where((a) => a.act == Act.cheer || a.act == Act.appeal || p.role == Role.umpire).lastOrNull;
    final looks = ball != null && _far(_ground(ball), at) > 0.8
        ? _towards(at, _ground(ball))
        : p.role == Role.bowl
        ? pi
        : _towards(at, _middle);
    Someone does(Act act, double turn, double part) =>
        Someone(p.id, p.role, at.dx, at.dy, turn: turn, act: act, part: part, pace: pace, left: p.left, high: now?.high ?? 0);
    if (now?.act == Act.down) {
      return does(Act.down, ball == null ? looks : _towards(at, _ground(ball)), _part(min(t - now!.from, now.to - t) / 0.35));
    }
    if (now != null) {
      final turn = strokes.contains(now.act)
          ? p.faces ?? 0
          : now.act == Act.bowl
          ? pi
          : looks;
      return does(now.act, turn, (t - now.from) / (now.to - now.from));
    }
    if (pace > 0.6) return does(Act.run, _towards(was, next), p.way.walked(t) / 3);
    // Arms stay up for a while and come down again.
    final up = kept == null ? 0.0 : 1 - _part((t - kept.to - _signs) / _sinksIn);
    if (kept != null && t > kept.to && up > 0) return does(kept.act, p.faces ?? looks, up);
    // In guard until the ball was played.
    final guard = p.role == Role.umpire || t < meets;
    return does(Act.stand, guard ? p.faces ?? looks : looks, 0);
  }

  // ---- The review, in shares of the time the server gives it

  Review? _review(double t) {
    final b = scene.ball, settles = scene.settles, ends = scene.ends, begins = quiet + 0.3, said = b.review;
    final String? asked = b.j['appeal']?['for'];
    if (said == null || asked == null || settles - begins < 1 || t <= begins || t >= ends - 0.2) return null;
    final u = scene.calm ? 1.0 : (t - begins) / (settles - begins), lbw = asked == 'lbw', out = said['out'] == true;
    final met = Offset(lbw ? _side * b.track('padX') : _bat.x, _contact), bounce = _ground(_bounce);
    final lands = bounces > 0
        ? bounces
        : b.j['tracking']?['pitched'] == true
        ? meets
        : 0.0;
    Offset at(double v) {
      final s = v * meets;
      if (bounces > 0 && s > bounces) return _between(bounce, met, (s - bounces) / (meets - bounces));
      return s < meets ? _ground(_ballAt(s)) : met;
    }

    final v = _part((u - 0.1) / 0.38), w = lbw ? _part((u - 0.56) / 0.18) : 0.0;
    final stumps = Offset(_side * b.track('stumpX'), 0), now = w > 0 ? _between(met, stumps, w) : at(v);
    final height = asked == 'wide' && b.wideLine?.by == 'over' ? b.wideLine?.line : null;
    Mark mark(Finding of, Offset at, double from, _Judged found) =>
        (of: of, at: at, text: found.$1, against: found.$2, shows: _part((u - from) / 0.03), z: height == null ? 0 : b.track('batZ'));
    final List<Mark> marks;
    if (lbw) {
      final (pitched, hit, would) = _judged(b);
      marks = [
        if (lands > 0) mark(Finding.pitched, bounce, 0.1 + 0.38 * lands / meets, pitched),
        mark(Finding.hit, met, 0.5, hit),
        mark(Finding.stumps, stumps, 0.76, would),
      ];
    } else if (asked == 'edge') {
      marks = [mark(Finding.edge, met, 0.55, out ? ('Edge', true) : ('No edge', false))];
    } else {
      marks = [mark(Finding.wide, met, 0.55, out ? ('Wide', false) : ('Not wide', true))];
    }
    return Review(
      shows: min(_soft(u / 0.08), _soft((ends - 0.2 - t) / 0.4)),
      ball: now,
      way: [for (var i = 0; i < 17; i++) at(v * i / 16)],
      on: [
        if (w > 0) ...[met, now],
      ],
      line: switch (asked == 'wide' ? b.wideLine : null) {
        (by: 'over', line: _) => null,
        (by: _, :final line) => _side * line,
        null => asked == 'wide' && b.track('padX') > 0 ? _side * _wide : null,
      },
      height: height,
      marks: marks.where((m) => m.shows > 0).toList(),
    );
  }

  // ---- The picture

  static Eye _move(Eye a, Eye b, double part) {
    final u = _soft(part);
    return (x: _mix(a.x, b.x, u), y: _mix(a.y, b.y, u), wide: _mix(a.wide, b.wide, u));
  }

  Eye _eye(double t) {
    final starts = scene.starts, wide = scene.wide, whole = (x: _middle.dx, y: _middle.dy, wide: wide);
    if (scene.calm) return whole;
    if (t < meets + 0.05) return _move(whole, _close, (t - starts) / (-starts).clamp(0.1, 0.7));
    // As far as the ball needs, with room round it. Half way it is highest, and what is high is seen further up.
    final six = scene.ball.boundary == 6, last = six ? _hit.lies : _end, high = last.dy / 2 - 0.7 * scene.ball.track('peak') - 3;
    final all = [
      last,
      for (final s in _slips) _ground(s.spot),
      if (_astray case final s?) _ground(s.spot),
      ?_fetcher?.way.at(scene.ball.track('dead')),
    ];
    final top = [-6.0, high, for (final p in all) p.dy - 7].reduce(min);
    final low = [pitchLength + 3, for (final p in all) p.dy + 6].reduce(max);
    final left = [-7.0, for (final p in all) p.dx - 7].reduce(min), right = [7.0, for (final p in all) p.dx + 7].reduce(max);
    // The view is an oval, which has no corners.
    final needs = 1.2 * max(low - top, right - left);
    final after = _bowled || needs <= _close.wide + 6
        ? _close
        : needs < wide
        ? (x: (left + right) / 2, y: (top + low) / 2, wide: needs)
        : (x: whole.x, y: whole.y, wide: six ? max(wide, 2 * (_hit.out + 6)) : wide);
    return _move(_move(_close, after, (t - meets - 0.05) / 0.5), whole, (t - scene.ends + 0.6) / 0.6);
  }

  /// No words into the way back to the whole ground.
  bool _told(double t) => t <= scene.ends - 0.6;

  (String, Did, Offset)? _word(double t) {
    final b = scene.ball, hunter = _hunter;
    final lapse = _lapses.where((s) => t > s.at).lastOrNull;
    if (lapse != null && (t < stops || (_told(t) && lapse.at >= stops))) {
      return (lapse.id, lapse.did, _players.where((p) => p.id == lapse.id).first.way.at(t));
    }
    if (!_told(t) || hunter == null || t < stops || b.boundary > 0 || !hunter.acts.any((a) => a.act == Act.take)) return null;
    return (hunter.id, Did.took, hunter.way.at(t));
  }

  Places at(double t) {
    final (ball, held) = _ball(t);
    final b = scene.ball, landed = _off + _hit.lands;
    final over = b.boundary == 6
        ? landed
        : b.boundary > 0
        ? stops + 0.6
        : stops;
    final from = t > meets && !_missed ? meets : max(0.0, t - 0.12), until = min(t, over), review = _review(t);
    double since(double at) => at.isFinite ? t - at : -1;
    return Places(
      eye: review == null ? _eye(t) : _move(_eye(t), _wicket, review.shows),
      trail: 1 - _part((t - over - 0.5) / 0.7),
      review: review,
      ball: ball,
      held: held,
      way: [
        if (t > 0 && until > from)
          for (var i = 0; i < 41; i++) _ballAt(from + (until - from) * i / 40),
      ],
      people: [for (final p in _players) _person(p, t, ball)],
      wickets: (since(_broken.$1), since(_broken.$2)),
      rope: b.boundary == 4 ? t - stops : -1,
      word: _word(t),
      six: _told(t) && b.boundary == 6 && t >= landed
          ? (at: _hit.lies, metres: b.track('carry').round(), since: t - landed, sea: _sinks)
          : null,
    );
  }
}
