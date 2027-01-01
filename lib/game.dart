/// Names for the fields of a match's JSON, and the words for what happened in it.
library;

import 'dart:ui';

import 'models.dart';
import 'oval.dart';

List<T> _list<T>(Object? value) => (value as List? ?? const []).cast<T>();
DateTime? _time(Object? value) => value == null ? null : DateTime.parse(value as String);

/// Overs as they are said: 13 balls are "2.1".
String oversText(int balls) => balls % 6 == 0 ? '${balls ~/ 6}' : '${balls ~/ 6}.${balls % 6}';
String countOvers(int balls) => '${oversText(balls)} ${balls == 6 ? 'over' : 'overs'}';

extension type const Game(Json j) implements Object {
  int get turn => j['turn'];
  String get status => j['status'];
  int? get cup => j['cup'];
  int? get fixture => j['fixture'];

  /// That of its fixture: league, q1, elim, q2 or final. Null in a friendly match and where the server does not say it.
  String? get stage => j['stage'];
  List<Side> get teams => _list(j['teams']);
  Json? get day => j['day'];
  List<num> get edge => _list(day?['ground']?['edge']);
  int? get tossWinner => j['toss']?['winner'];
  String? get tossChoice => j['toss']?['choice'];
  List<bool> get ready => _list(j['ready']);
  List<bool> get assistant => _list(j['assistant']);
  DateTime? get endsAt => _time(j['endsAt']);
  String? get stop => j['break']?['kind'];
  DateTime? get stopFrom => _time(j['break']?['from']);
  int get event => j['event'] ?? 0;
  String? get reason => j['reason'];
  Play? get play => j['play'];
  Own? get you => j['you'];

  /// The number of the side the person manages, or null for someone who only watches.
  int? get own => you?.side;
  String name(int side) => teams[side].name;

  /// The hour of the day in an [over]: play goes on into the evening, about four minutes an over. In quarters, as new light means
  /// a ground painted anew.
  double hourIn(int over) {
    final num start = day?['start'] ?? 19.5;
    return ((start + (over + (play?.cards.length ?? 1) * 20 - 20) * 4 / 60) * 4).round() / 4;
  }
}

extension type const Side(Json j) implements Object {
  /// Its number in a cup.
  int? get id => j['id'];
  String get name => j['name'];
  String? get manager => j['manager'];
  bool get computer => j['computer'] ?? false;

  /// Who manages it; a computer team need not have a name for that.
  String get runner => !computer ? manager ?? '' : (manager?.isEmpty ?? true ? 'Computer' : '$manager, computer');
  String get jersey => j['jersey'];
  String? get emblem => j['emblem'];
  List<String> get squad => _list(j['squad']);

  /// How its players look and move, by id.
  Json get styles => j['styles'] ?? const <String, dynamic>{};
}

extension type const Play(Json j) implements Object {
  Crease get now => j['now'];
  List<Innings> get cards => _list(j['cards']);
  bool get superOver => cards.length > 2;
  Outcome? get result => j['result'];

  /// While one is on: `over` of `of`. A Power Surge counts for itself, with `surge`.
  Json? get powerplay => j['powerplay'];

  /// Whether each side has a timeout of its own: not in a Super Over or a shortened innings.
  bool get timeouts => !superOver && (cards.lastOrNull?.limit ?? 120) >= 120;
  Json side(int i) => j['sides'][i];
  List<String> eleven(int i) => _list(side(i)['eleven']);
}

/// Who is in the middle, and where the over is.
extension type const Crease(Json j) implements Object {
  int get batting => j['batting'];
  String? get striker => j['striker'];
  String? get nonStriker => j['nonStriker'];
  String? get nextBatter => j['nextBatter'];
  String? get bowler => j['bowler'];
  String? get nextBowler => j['nextBowler'];
  int get over => j['over'];
  int get number => j['number'];
  bool get freeHit => j['freeHit'] ?? false;
  int get phase => j['phase'];
  int get fieldPhase => j['fieldPhase'] ?? phase;
  double get pressure => (j['pressure'] as num? ?? 0).toDouble();
}

/// The scorecard of one innings.
extension type const Innings(Json j) implements Object {
  int get batting => j['batting'];
  int get runs => j['runs'];
  int get wickets => j['wickets'];
  int get balls => j['balls'];
  int get limit => j['limit'];
  int get target => j['target'] ?? 0;
  bool get ended => j['ended'];
  int get deliveries => j['deliveries'];
  int get standRuns => j['standRuns'];
  int get standBalls => j['standBalls'];
  int extra(String kind) => j[kind] ?? 0;
  int get extras => ['wides', 'noBalls', 'byes', 'legByes', 'penalty'].fold(0, (sum, k) => sum + extra(k));
  List<Batted> get bat => _list(j['bat']);
  List<Bowled> get bowl => _list(j['bowl']);
  Batted? batter(String? id) => bat.where((b) => b.player == id).firstOrNull;
  Bowled? bowler(String? id) => bowl.where((b) => b.player == id).firstOrNull;
  bool get allOut => j['end'] == 'all out' || wickets == 10;
  String get score => at(runs, wickets);

  /// The score at some point of the innings: "120/7", or once all are out "125 all out", and "125" where there is little room.
  String at(int runs, int wickets, {bool tight = false}) => !allOut || wickets < this.wickets
      ? '$runs/$wickets'
      : tight
      ? '$runs'
      : '$runs all out';
}

extension type const Batted(Json j) implements Object {
  String get player => j['player'];
  int get runs => j['runs'];
  int get balls => j['balls'];
  int get fours => j['fours'];
  int get sixes => j['sixes'];

  /// In metres.
  int? get longestSix => j['longestSix'];
  String? get how => j['how'];
  String? get bowler => j['bowler'];
  String? get fielder => j['fielder'];
}

extension type const Bowled(Json j) implements Object {
  String get player => j['player'];
  int get balls => j['balls'];
  int get runs => j['runs'];
  int get wickets => j['wickets'];
  int get dots => j['dots'];
  String get figures => '$wickets/$runs (${oversText(balls)})';
}

/// What the person can do, and what they have asked for.
extension type const Own(Json j) implements Object {
  int get side => j['side'];
  bool may(String what) => _list<String>(j['may']).contains(what);
  bool orders(String what) => _list<String>(j['orders']).contains(what);
  Json? get sheet => j['sheet'];

  /// Orders that the server keeps until the end of the over.
  Iterable<Json> get waiting => _list<List>(j['waiting']).expand((all) => all.cast<Json>());
  List<Json> get notTaken => _list(j['notTaken']);
  Squad? get team => j['team'];
}

extension type const Squad(Json j) implements Object {
  bool may(String what) => _list<String>(j['may']).contains(what);
  bool decides(String what) => _list<String>(j['decide']).contains(what);
  List<String> ids(String key) => _list(j[key]);
  Json? get surge => j['surge'];
  Json? get impact => j['impact'];
  Json get inForce => j['inForce'];
  Json? man(String id) => _list<Json>(j['players']).where((p) => p['player'] == id).firstOrNull;
}

extension type const Outcome(Json j) implements Object {
  String get kind => j['kind'];
  int? get winner => j['winner'];

  String text(Game g) => switch (kind) {
    'tied' => 'Match tied',
    'no result' => 'No result',
    _ => '${g.name(winner!)} $how',
  };

  /// "won by 9 wickets", of a match with a winner.
  String get how {
    final Json by = j['margin'] ?? const <String, dynamic>{};
    final int runs = by['runs'] ?? 0, wickets = by['wickets'] ?? 0;
    if (by['by'] == 'super over' || kind == 'won in a super over') return 'won in the Super Over';
    if (by['by'] == 'runs') return 'won by $runs ${runs == 1 ? 'run' : 'runs'}';
    return 'won by $wickets ${wickets == 1 ? 'wicket' : 'wickets'}';
  }
}

extension type const Event(Json j) implements Object {
  int get number => j['number'];
  int get at => _time(j['at'])!.millisecondsSinceEpoch;
  int get takes => j['takes'];
  String get kind => j['kind'];
  int get innings => j['innings'];
  Ball? get ball => j['ball'];
  Json? part(String name) => j[name];

  /// The figures after this ball: both batters, and who bowled.
  List<Batted> get bat => _list(j['bat']);
  Bowled? get bowl => j['bowl'];

  /// The fifty or hundred the batter reached with this ball.
  ({int mark, int runs, int balls})? get reached {
    final b = ball, own = bat.where((l) => l.player == b?.batter).firstOrNull;
    if (b == null || own == null) return null;
    final mark = const [100, 50].where((n) => own.runs >= n && own.runs - b.bat < n).firstOrNull;
    return mark == null ? null : (mark: mark, runs: own.runs, balls: own.balls);
  }

  // The rest is added by [told].
  String? get arrival => j['arrival'];
  Ball? get after => j['after'];
  Batted? get bestBat => j['bestBat'];
  Bowled? get bestBowl => j['bestBowl'];
}

/// The events of one innings with what the commentary says besides: who comes in, how a side stands at a timeout, and who did best.
List<Event> told(List<Event> events) {
  final said = <Event>[], bats = <String, Batted?>{}, bowls = <String, Bowled>{};
  Ball? last;
  final first = events.where((e) => e.ball != null).firstOrNull?.ball;
  final whole = first?.over == 0 && first?.number == 0;
  for (final e in events) {
    if (e.ball case final b?) {
      for (final line in e.bat) {
        if (last != null && !bats.containsKey(line.player)) {
          said.add(Event({'number': e.number, 'innings': e.innings, 'arrival': line.player}));
        }
        bats[line.player] = line;
      }
      if (e.bowl case final line?) bowls[line.player] = line;
      last = b;
    }
    // Who comes in for somebody retired is named with it.
    if (e.part('retired') case final r?) bats.putIfAbsent(r['in'], () => null);
    if (e.part('timeout') != null) {
      said.add(Event({...e.j, 'after': last}));
    } else if (e.part('inningsEnd') != null && whole) {
      final bat = bats.values.nonNulls
          .where((b) => b.runs > 0)
          .fold<Batted?>(null, (a, b) => a == null || b.runs > a.runs || b.runs == a.runs && b.balls < a.balls ? b : a);
      final bowl = bowls.values
          .where((b) => b.wickets > 0)
          .fold<Bowled?>(null, (a, b) => a == null || b.wickets > a.wickets || b.wickets == a.wickets && b.runs < a.runs ? b : a);
      said.add(Event({...e.j, 'bestBat': bat, 'bestBowl': bowl}));
    } else {
      said.add(e);
    }
  }
  return said;
}

typedef Happened = ({double x, double y, double z, double seconds});
typedef AtWicket = ({bool striker, double seconds});

extension type const Ball(Json j) implements Object {
  /// From 0.
  int get over => j['over'];

  /// Legal balls of the over before this one.
  int get number => j['number'];
  int get batting => j['batting'];
  String get batter => j['batter'];
  String? get nonStriker => j['nonStriker'];
  String get bowler => j['bowler'];
  String get shot => j['shot'];
  String get contact => j['contact'];
  bool get legal => j['legal'];
  int get runs => j['runs'];
  int get bat => j['bat'];
  int get wides => j['wides'];
  int get noBalls => j['noBalls'];
  int get byes => j['byes'];
  int get legByes => j['legByes'];
  int get boundary => j['boundary'];
  int get crossings => j['crossings'];
  bool get swapped => j['swapped'];
  bool get freeHit => j['freeHit'] == true;
  int get score => j['score'];
  int get wickets => j['wickets'];
  int get balls => j['balls'];

  /// 0 when setting one.
  int get target => j['target'] ?? 0;
  Json? get out => j['dismissal'];
  Json? get review => j['review'];
  Json get fielding => j['fielding'] ?? const <String, dynamic>{};
  List<Json> get field => _list(j['field']);
  double track(String key) => ((j['tracking']?[key] ?? 0) as num).toDouble();

  /// The way of the ball as a replay shows it. For a clean bowled, older matches can have where it would have passed the wicket
  /// and not where it hit: the limits are those of its middle, so that it can still clip an outside stump or the bails.
  Json get flight {
    final Json way = j['tracking'] ?? const <String, dynamic>{};
    if (way.isEmpty || out?['how'] != 'bowled' || contact != 'none') return way;
    double within(String key, double least, double most) => ((way[key] ?? 0) as num).toDouble().clamp(least, most);
    return {...way, 'stumpX': within('stumpX', -0.15, 0.15), 'stumpZ': within('stumpZ', 0.036, 0.747), 'batZ': within('batZ', 0.036, 1.05)};
  }

  Offset get end => Offset(track('endX'), track('endY'));

  /// Where and when a catch was put down, and where and when it was let through on the ground, which may be after `end`. These and
  /// the ones below are null in balls stored before the server sent them. Seconds count from the bat, like `end`.
  Happened? get dropped => _happened(fielding['droppedAt']);
  Happened? get misfielded => _happened(fielding['misfieldedAt']);

  /// Whose wicket was broken for a run out, or missed by the throw. The ends are those of when the ball was bowled.
  AtWicket? get broken => _atWicket(out?['brokenAt']);
  AtWicket? get missed => _atWicket(fielding['missedRunOutAt']);

  /// What a wide was judged by: `off` or `leg` with the line's x at the bat, or `over` with the height.
  ({String by, double line})? get wideLine => switch (j['tracking']?['wide']) {
    {'by': final String by, 'x': final num at} || {'by': final String by, 'z': final num at} => (by: by, line: at.toDouble()),
    _ => null,
  };

  static Happened? _happened(Object? at) => switch (at) {
    {'x': final num x, 'y': final num y, 'z': final num z, 'seconds': final num seconds} => (
      x: x.toDouble(),
      y: y.toDouble(),
      z: z.toDouble(),
      seconds: seconds.toDouble(),
    ),
    _ => null,
  };
  static AtWicket? _atWicket(Object? at) => switch (at) {
    {'end': final String end, 'seconds': final num seconds} => (striker: end == 'striker', seconds: seconds.toDouble()),
    _ => null,
  };

  /// As the over's dots show it: "4", "W", "1wd".
  String get mark {
    if (out != null) return 'W';
    if (wides > 0) return wides > 1 ? '${wides}wd' : 'wd';
    if (noBalls > 0) return bat > 0 ? '${bat}nb' : 'nb';
    if (byes > 0) return '${byes}b';
    if (legByes > 0) return '${legByes}lb';
    return '$bat';
  }

  String get result {
    String some(int n, String one) => n == 1 ? '1 $one' : '$n ${one}s';
    if (out != null) return 'Out';
    if (wides > 0) return wides > 1 ? '$wides wides' : 'Wide';
    if (noBalls > 0) return bat > 0 ? 'No-ball, ${some(bat, 'run')}' : 'No-ball';
    if (byes > 0) return some(byes, 'bye');
    if (legByes > 0) return some(legByes, 'leg bye');
    if (boundary == 6) return 'Six';
    if (boundary == 4) return 'Four';
    return bat == 0 ? 'No run' : some(bat, 'run');
  }
}

/// Whether there is a ball to show. Of matches from the old game only the result of each ball is known.
bool wasFilmed(Ball ball) => ball.track('speed') > 0;

const _hit = {
  'defend': 'Defended',
  'work': 'Worked',
  'drive': 'Driven',
  'cut': 'Cut',
  'pull': 'Pulled',
  'sweep': 'Swept',
  'loft': 'Lofted',
};

/// What the ball did, in one sentence; [name] gives a player's name.
String ballText(Ball b, Oval oval, String Function(String? id) name) {
  if (!wasFilmed(b)) return '';
  final said = <String>[];
  if (b.contact == 'bat') {
    final near = b.end.distance < 8 ? 'close to the bat' : 'towards ${places[oval.nearest(b.end)]!.$1.toLowerCase()}';
    said.add('${_hit[b.shot] ?? 'Played'} $near');
  } else if (b.contact == 'edge') {
    said.add('Edged');
  } else if (b.contact == 'pad') {
    said.add('Hit on the pad');
  } else if (b.wides == 0) {
    said.add(b.shot == 'leave' ? 'Left alone' : 'Beaten');
  }
  final f = b.fielding;
  if (f['dropped'] != null) said.add('dropped by ${name(f['dropped'])}');
  if (f['misfielded'] != null) said.add('misfield by ${name(f['misfielded'])}');
  if (f['missedRunOut'] != null) said.add('a run out missed');
  final r = b.review;
  if (r != null) said.add(r['out'] == true ? 'out on review' : 'not out on review');
  return said.isEmpty ? '' : '${said.join(', ')}.';
}

/// Faster than this, in metres a second, is pace; a slower ball of a quick bowler too.
const _pace = 29;

/// Up to how many metres from the batter each length pitches, for pace and for spin.
const _lengths = [('Yorker', 2.5, 1.5), ('Full ball', 5.0, 3.8), ('Length ball', 7.2, 5.8), ('Back of a length', 9.0, 7.0)];

/// How it came to the batter, in the words of the web: "Length ball outside off, turning away".
String deliveryText(Ball b) {
  final quick = b.track('speed') > _pace, length = b.track('length'), x = b.track('stumpX'), wide = x.abs();
  final what = b.j['tracking']?['pitched'] != true
      ? 'Full toss'
      : _lengths.where((l) => length < (quick ? l.$2 : l.$3)).firstOrNull?.$1 ?? 'Short ball';
  final line = wide < 0.13
      ? 'at the stumps'
      : wide < 0.45
      ? (x > 0 ? 'outside off' : 'at the pads')
      : (x > 0 ? 'wide of off' : 'wide down leg');
  final deviation = b.track('deviation'), swing = b.track('swing');
  final (how, moves) = deviation.abs() > 0.07
      ? (quick ? 'seaming' : 'turning', deviation)
      : swing.abs() > 0.07
      ? ('swinging', swing)
      : ('', 0.0);
  return [
    '$what $line',
    if (b.j['plan'] == 'change of pace') 'with a change of pace',
    if (moves != 0) '$how ${moves > 0 ? 'away' : 'in'}',
  ].join(', ');
}

/// "c Fenwick b Thornbury".
String howOut(String how, String? bowler, String? fielder, String Function(String? id) name) => switch (how) {
  'caught' => bowler == fielder ? 'c & b ${name(bowler)}' : 'c ${name(fielder)} b ${name(bowler)}',
  'stumped' => 'st ${name(fielder)} b ${name(bowler)}',
  'run out' => fielder == null ? 'run out' : 'run out (${name(fielder)})',
  'bowled' => 'b ${name(bowler)}',
  'lbw' || 'hit wicket' => '$how b ${name(bowler)}',
  _ => how,
};

/// "Velakoor c Fenwick b Thornbury", or nothing when nobody was out.
String outText(Ball b, String Function(String? id) name) => switch (b.out) {
  final out? => '${name(out['batter'])} ${howOut(out['how'], b.bowler, out['fielder'], name)}',
  null => '',
};

/// The name of a player without the first names.
String shortName(String name) => name.contains(' ') ? name.substring(name.indexOf(' ') + 1) : name;

/// Only the last word of the name, for where the short name has no room.
String lastName(String name) => name.substring(name.lastIndexOf(' ') + 1);

/// What to call players who meet, by id: "Naik", "D Naik" where there are more of them, and in full where that is not enough.
Map<String, String> callNames(Map<String, String> full) {
  final called = <String, String>{};
  final ways = <String Function(String)>[shortName, (n) => n.contains(' ') ? '${n[0]} ${shortName(n)}' : n, (n) => n];
  for (final way in ways) {
    final left = {
      for (final MapEntry(:key, :value) in full.entries)
        if (!called.containsKey(key)) key: way(value),
    };
    final times = <String, int>{};
    for (final name in left.values) {
      times[name] = (times[name] ?? 0) + 1;
    }
    called.addAll({
      for (final MapEntry(:key, :value) in left.entries)
        if (times[value] == 1 || way == ways.last) key: value,
    });
  }
  return called;
}
