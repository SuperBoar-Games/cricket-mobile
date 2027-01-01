/// One match as it is on the screen: each ball at the server's time, states held back until their ball was seen, and what the
/// manager does in it. Nothing here waits for a drawing.
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'answers.dart';
import 'api.dart';
import 'as_it_was.dart';
import 'game.dart';
import 'link.dart';
import 'models.dart';

/// The event's freeHit flag belongs to the delivery following it.
bool freeHitFor(Event event, List<Event> events) {
  for (final previous in events.reversed) {
    final ball = previous.ball;
    if (previous.number < event.number && ball != null) {
      return previous.innings == event.innings && ball.freeHit;
    }
  }
  return false;
}

/// When the parts of a ball are shown, in milliseconds from its start.
class Film {
  Film(this.event) {
    final takes = event.takes;
    runUp = min(1000, takes * 15 ~/ 100);
    final int room = takes - runUp - min(1500, takes * 23 ~/ 100);
    final b = event.ball!, beat = min(b.boundary > 0 || b.out != null ? 500 : 150, room ~/ 8);
    // The server counts `end` from the bat and `dead` from the hand, and sends no `dead` when nobody ran.
    final dead = max(hit(b) + max(0.15, b.track('end')), b.track('dead')) * 1000;
    pace = min(1, (room - beat) / dead);
    played = runUp + (dead * pace).round();
    // A decision that was reviewed is not known before the review is over.
    settles = b.review == null ? played + beat : runUp + room;
  }
  final Event event;
  late final int runUp, played, settles;

  /// At a dot or a boundary, show the next guard once the shot is over.
  int? get recoverAt {
    final ball = event.ball!;
    if (ball.crossings > 0 || ball.out != null || ball.review != null) return null;
    if ((ball.legal && ball.runs == 0) || ball.boundary == 4 || ball.boundary == 6) {
      return event.at + max(settles, played + 350);
    }
    return null;
  }

  /// The time of the match, or less of it when a long ball does not fit.
  late final double pace;

  /// Seconds from the hand to the bat.
  static double hit(Ball b) => 18 / max(12, b.track('speed'));

  /// Seconds since the bowler let the ball go; below 0 in the run-up.
  double seconds(int now) => (now - event.at - runUp) / 1000 / pace;
}

class MatchRoom extends ChangeNotifier implements Watcher, Rests {
  MatchRoom(this.api, this.link, this.id, {this.code, this.cup, this.invite}) {
    film.addListener(replay);
    link.watch(this);
  }

  final Api api;
  final Link link;
  @override
  String get kind => 'match';
  @override
  final int id;

  /// Of the watch link, for someone outside the cup.
  final String? code;
  final int? cup;

  /// Of an invitation by link, for whoever opened it.
  final String? invite;

  Game? _game;
  Game get game => _game!;
  bool get loaded => _game != null;

  /// Why the match cannot be shown.
  @override
  String? error;

  /// Whether that stays so.
  bool gone = false;

  /// What was shown so far, oldest first; the start is missing until [history] was asked for.
  final events = <Event>[];
  bool whole = false;

  /// Another one once anything has changed that scores, cards and words about the play are made of. A ball that begins or an
  /// order that is taken changes none of it.
  Object get figures => (game.j['play'], events.length, whole, timeouts, again, game.stop, game.status);

  /// The ball in the air or the last one seen, and whether its outcome may be shown.
  final film = ValueNotifier<Film?>(null);
  bool settled = true;

  /// The ball in the picture: [film], or an earlier one that is watched [again].
  final shown = ValueNotifier<Film?>(null);
  Film? again;

  /// What is watched right after [again], so that its picture can be prepared.
  Film? then;
  Timer? _ends;

  /// The match with the ball in the picture: for one that is watched again, as it went on from there.
  Game get gameShown => again == null ? game : watchedAgain(game, again!.event, events);

  /// Shows a ball once more from its start, and without one the match as it is. The next ball of the match ends it. With one that
  /// comes [next], the caller goes on to it.
  void replay([Event? e, Event? next]) {
    _ends?.cancel();
    final before = again;
    again = e == null ? null : Film(Event({...e.j, 'at': DateTime.fromMillisecondsSinceEpoch(link.now, isUtc: true).toIso8601String()}));
    then = next == null ? null : Film(next);
    if (e != null && next == null) _ends = Timer(Duration(milliseconds: e.takes), replay);
    shown.value = again ?? film.value;
    if (again != before) notifyListeners();
  }

  /// Whether the third umpire looks at the ball now. Not before it is dead: that it was reviewed would give the appeal away.
  bool checking = false;

  /// The last event that was seen at its own time, for what is celebrated.
  final moment = ValueNotifier<Event?>(null);

  /// What the server has told already of the time to come: the next event and the next stop. It must not be shown.
  final ahead = ValueNotifier<(Event?, Json?)>((null, null));

  final _coming = <Event>[];
  final _held = <Json>[];
  int _known = 0, _shown = 0, _turn = -1;
  Timer? _timer;

  /// Later than this, a ball is shown as it ended.
  static const _late = 1200;

  @override
  Json get request => {'type': 'watch', 'match': id, 'code': ?(code ?? invite), if (loaded) 'after': _known};

  @override
  void receive(Json message) {
    switch (message['type']) {
      case 'match' || 'turn':
        _state(message);
      case 'event':
        _hear([Event(message)]);
      case 'events':
        _hear([for (final e in message['events'] as List) Event(e)]);
      case 'timeouts':
        judge(again: true);
      case 'error':
        error = message['error']['message'];
        gone = Watcher.lasting(message);
        notifyListeners();
    }
  }

  // ---------- The states ----------

  void _state(Json m) {
    if (m['turn'] < _turn) return;
    if (m['turn'] >= _wanted) _heard?.complete();
    if (m['turn'] >= _wanted) _heard = null;
    if (!loaded) {
      if (m['type'] != 'match') return;
      // Sent before the ball that led to it is over, the stop has to wait for that
      final early = (Game(m).stopFrom?.millisecondsSinceEpoch ?? 0) > link.now;
      _game = Game(early ? {...m, 'break': null, 'endsAt': null} : m);
      _known = _shown = game.event;
      _turn = game.turn;
      error = null;
      if (early) _held.add(m);
      if (game.play != null) _recent().ignore();
      _go();
      return notifyListeners();
    }
    if (m['status'] != game.status) api.held.forgetAfter();
    error = null;
    // A stop would give away the ball that led to it, and so would the end of the match.
    if (m['break'] == null && m['status'] == 'playing') _outer(m, early: true);
    _held.add(m);
    _go();
    notifyListeners();
  }

  void _outer(Json m, {bool early = false}) {
    _turn = m['turn'];
    final before = game.j;
    _game = Game({
      for (final key in ['teams', 'day', 'toss']) key: before[key],
      ...m,
      'play': before['play'],
      // Who can bat next would give a wicket away.
      if (early && m['you']?['team'] != null && before['you']?['team'] != null) 'you': {...m['you'] as Json, 'team': before['you']['team']},
    });
  }

  void _apply(Json m) {
    final Json? play = m['play'], had = game.j['play'];
    if (m['turn'] >= _turn) _outer(m);
    if (play == null || (had != null && (m['event'] ?? 0) < _shown)) return;
    if (m['type'] == 'turn' && had != null) {
      final cards = [...had['cards'] as List];
      for (final Json card in play['cards']) {
        final next = cards.isEmpty || (cards.last['ended'] && card['deliveries'] < cards.last['deliveries']);
        next ? cards.add(card) : cards.last = card;
      }
      play['cards'] = cards;
    }
    game.j['play'] = play;
  }

  // ---------- The events ----------

  void _hear(List<Event> all) {
    if (!loaded) return;
    for (final e in all) {
      if (e.number <= _known) continue;
      if (e.number > _known + 1) return link.catchUp(this);
      _known = e.number;
      _coming.add(e);
    }
    _go();
  }

  /// Shows everything whose time has come, and sets the clock for the next.
  void _go() {
    _timer?.cancel();
    final now = link.now;
    var changed = false;
    int? next;
    while (next == null) {
      final i = _held.indexWhere((m) => m['event'] <= _shown);
      if (i >= 0) {
        final from = Game(_held[i]).stopFrom?.millisecondsSinceEpoch ?? 0;
        if (from <= now) {
          _apply(_held.removeAt(i));
          changed = true;
          continue;
        }
        next = from;
      }
      final e = _coming.firstOrNull;
      if (e == null) break;
      if (e.at > now) {
        next = min(next ?? e.at, e.at);
        break;
      }
      final late = now - e.at > _late && film.value?.event != e;
      if (e.ball != null && !late) {
        final f = film.value?.event == e ? film.value! : Film(e);
        if (film.value != f) {
          settled = false;
          film.value = f;
          changed = true;
        }
        final end = e.at + f.settles;
        if (end > now) {
          final dead = e.at + f.played, reviewed = e.ball!.review != null;
          if (checking != (reviewed && dead <= now)) {
            checking = !checking;
            changed = true;
          }
          final then = reviewed && !checking ? dead : end;
          next = min(next ?? then, then);
          break;
        }
      }
      _coming.removeAt(0);
      _settle(e, late);
      next = null;
      changed = true;
    }
    ahead.value = (_coming.where((e) => e.at > now).firstOrNull, _held.map((m) => m['break'] as Json?).nonNulls.firstOrNull);
    if (next != null) _timer = Timer(Duration(milliseconds: max(1, next - now)), _go);
    if (changed) notifyListeners();
  }

  void _settle(Event e, bool late) {
    _shown = e.number;
    events.add(e);
    if (e.ball != null) {
      if (late) film.value = Film(e);
      settled = true;
      checking = false;
    }
    if (game.play != null) _advance(e);
    if (!late) moment.value = e;
  }

  /// Brings the figures up to [e], until the next state has them all.
  void _advance(Event e) {
    final play = game.play!, cards = play.cards;
    if (e.part('result') case final result?) play.j['result'] = result;
    if (e.innings >= cards.length) return;
    final card = cards[e.innings];
    if (e.part('inningsEnd') != null) card.j['ended'] = true;
    final b = e.ball;
    if (b == null) return;
    card.j.addAll({'runs': b.score, 'wickets': b.wickets, 'balls': b.balls, 'deliveries': card.deliveries + 1});
    for (final kind in ['wides', 'noBalls', 'byes', 'legByes', 'penalty']) {
      card.j[kind] = card.extra(kind) + (b.j[kind] as int? ?? 0);
    }
    if (e.part('stand') case final stand?) card.j.addAll({'standRuns': stand['runs'], 'standBalls': stand['balls']});
    for (final Json line in e.j['bat'] ?? const <Json>[]) {
      _put(card.j['bat'] ??= <dynamic>[], line);
    }
    if (e.part('bowl') case final line?) _put(card.j['bowl'] ??= <dynamic>[], line);
    if (b.out case final out?) card.batter(out['batter'])?.j.addAll({'how': out['how'], 'bowler': b.bowler, 'fielder': ?out['fielder']});
    final done = b.number + (b.legal ? 1 : 0), ends = done >= 6;
    final change = b.swapped != ends;
    play.now.j.addAll({
      'batting': b.batting,
      'over': b.over + (ends ? 1 : 0),
      'number': ends ? 0 : done,
      'striker': change ? b.nonStriker : b.batter,
      'nonStriker': change ? b.batter : b.nonStriker,
      'bowler': b.bowler,
      'freeHit': b.freeHit,
    });
  }

  static void _put(List lines, Json line) {
    final i = lines.indexWhere((l) => l['player'] == line['player']);
    i < 0 ? lines.add(line) : (lines[i] as Json).addAll(line);
  }

  // ---------- What was before ----------

  String get _path => code == null ? '/v1/matches/$id' : '/v1/watch/matches/$id';
  String get _key => code == null ? '' : 'cup=$cup&code=$code';

  String _at(String what) => '$_path/$what${_key.isEmpty ? '' : '${what.contains('?') ? '&' : '?'}$_key'}';

  Future<dynamic> read(String what, {bool again = false}) => api.get(_at(what), again: again);

  /// What [read] answered last.
  dynamic had(String what) => api.held.last(_at(what));

  /// Where the awards are; only matches of a cup have them.
  String? get awards => switch (game.j['fixture']) {
    null => null,
    final fixture when code == null => '/v1/cups/${game.cup}/fixtures/$fixture/statistics',
    final fixture => '/v1/watch/fixtures/$fixture/statistics?$_key',
  };

  /// What the person's own time-outs were worth, once the match is over and the server has judged them.
  Json? timeouts;

  Future<void> judge({bool again = false}) async {
    if (code != null) return;
    try {
      // Refused when it was the match of others.
      timeouts = await read('timeouts', again: again);
      if (!_gone) notifyListeners();
    } on Exception catch (_) {}
  }

  Future<void> _recent() => _before(max(0, _shown - 14));

  /// Every ball of the match, for the commentary and where the balls went.
  Future<void> history() async {
    if (whole) return;
    await _before(0);
    whole = true;
    if (!_gone) notifyListeners();
  }

  Future<void> _before(int after) async {
    // Kept here, where the balls that follow are added.
    final List got = (await api.call('GET', _at('events?after=$after')))['events'];
    if (_gone) return;
    final first = events.firstOrNull?.number ?? _shown + 1;
    events.insertAll(0, [
      for (final e in got.cast<Json>().map(Event.new))
        if (e.number < first) e,
    ]);
    if (film.value == null) {
      final last = events.lastWhere((e) => e.ball != null, orElse: () => const Event({}));
      if (last.j.isNotEmpty) film.value = Film(last);
    }
    notifyListeners();
  }

  // ---------- What the person does ----------

  /// The actions on their way: the kind, or the kind of the command, with what was sent.
  final sending = <String, Json>{};

  /// The latest [command] of the person that does not count yet, and whether the server has it.
  (Json, bool)? asked(String command) {
    if (sending[command] case final now?) return (now, false);
    final taken = loaded ? game.you?.waiting.where((c) => c['kind'] == command).lastOrNull : null;
    return taken == null ? null : (taken, true);
  }

  Future<void> order(Json command) => _act(command['kind'], command, 'orders', {
    'commands': [command],
  });

  Future<void> orders(List<Json> commands, {bool keepTurn = false}) =>
      _act('plans', const {}, 'orders', {'commands': commands}, turn: keepTurn ? _turn : null);

  Future<void> act(String kind, [Json more = const {}]) => _act(kind, more, kind, more);

  Future<void> _act(String key, Json shown, String kind, Json more, {int? turn}) async {
    if (sending.containsKey(key)) return;
    sending[key] = shown;
    notifyListeners();
    // A break may begin or end while an order is chosen. The order means the same in the next turn, and the server checks it.
    try {
      try {
        await _send(kind, more, turn);
      } on Refused catch (e) {
        if (turn != null || e.code != 'moved_on' || !const {'orders', 'finish', 'back'}.contains(kind) || _gone) rethrow;
        await _send(kind, more, e.current?['turn']);
      }
    } finally {
      sending.remove(key);
      if (!_gone) notifyListeners();
    }
  }

  Future<void> _send(String kind, Json more, [int? now]) async {
    final turn = now ?? _turn, heard = _heard ??= Completer<void>();
    _wanted = turn;
    try {
      final Json answer = await api.surely('/v1/matches/$id/actions', {
        'id': newId(),
        'turn': turn,
        'kind': kind,
        ...more,
      }, () => _turn <= turn);
      _wanted = max(_wanted, answer['turn']);
      // The state with the action in it may be here before the answer. Its stop may still have to wait for a ball.
      await heard.future.timeout(const Duration(seconds: 2), onTimeout: () => _gone ? null : link.catchUp(this));
    } on Refused catch (e) {
      if (e.current case final now? when !_gone) receive({'type': 'turn', ...now});
      rethrow;
    }
  }

  Completer<void>? _heard;
  int _wanted = 0;
  bool _gone = false;

  @override
  void wake() {
    link.watch(this);
    if (loaded) _go();
  }

  @override
  void rest() {
    link.unwatch(this);
    _timer?.cancel();
    again = null;
    replay();
    moment.value = null;
    // Or somebody who comes back would be shown the end of this ball as if it happened then.
    if (!settled) {
      settled = true;
      checking = false;
      film.value = null;
    }
  }

  @override
  void dispose() {
    _gone = true;
    _timer?.cancel();
    _ends?.cancel();
    link.unwatch(this);
    film.dispose();
    shown.dispose();
    moment.dispose();
    ahead.dispose();
    super.dispose();
  }
}
