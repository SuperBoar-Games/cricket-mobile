/// What belongs to this person: their franchise, their cups, followed live, and their matches. The home page and the matches
/// share it.
library;

import 'package:flutter/widgets.dart';

import 'api.dart';
import 'game.dart';
import 'models.dart';
import 'room.dart';
import 'session.dart';

typedef Runs = ({int runs, int wickets, int balls, bool out});

/// How a match that is on stands: each side that has batted, 0 being the hosts, and who bats, which is nobody before the start.
typedef Stand = ({Map<int, Runs> sides, int? batting, int? target, List<String> names, List<String> jerseys});

class Mine extends ChangeNotifier {
  Mine(this.session) {
    session.api.held.changed.addListener(_changed);
  }

  /// Something may have changed since it was asked for. Whoever shows it asks again.
  bool due = false;
  void _changed() => due = true;

  final Session session;
  static const _followed = 6, _shown = 3;

  /// Null until the server has answered.
  List<CupSummary>? cups;

  /// The latest ones with their own page, the friendly ones among them.
  List<Json> matches = const [];

  /// The match that was open last and was still on then, when it is none of yours.
  int? watching;

  /// Your auctions that are on.
  List<({int id, String name})> get auctions => {
    for (final t in career?.running ?? const <Tournament>[])
      if (t.status == 'auction') t.cup: (id: t.cup, name: t.name),
    for (final c in yours)
      if (c.status == 'auction') c.id: (id: c.id, name: c.name),
  }.values.toList();

  List<Json> get playing => [...matches.where(isOn)];

  /// How much you take part in that is on now.
  int get live => playing.length + auctions.length + (watching == null ? 0 : 1);

  /// How those stand that are being played, as last asked. They are not followed: to the server, whoever watches a match leads
  /// their team there, and the assistant would not take over.
  Map<int, Stand> scores = const {};

  static bool isOn(Json match) => match['result'] == null && !const ['invited', 'finished', 'closed'].contains(match['status']);

  /// In all your cups, the next one first. Null until the server has answered.
  List<MyFixture>? toPlay;

  /// The latest ones of all your cups.
  List<MyFixture> results = const [];

  /// Those with matches of yours, the finished ones too.
  List<({int id, String name, String? competition})> playedIn = const [];

  /// Your franchise in the Gullyverse and its tournaments, known as soon as [cups] is.
  Career? career;
  World? world;
  String? error;
  int _asked = 0;
  bool _over = false;

  /// Your running cups, so that a bid or a trade shows at once and a cup opens without waiting.
  final rooms = <int, Room>{};

  /// Goes up with a bid in one of [rooms], which tells the listeners of all this nothing.
  final bids = ValueNotifier(0);

  @override
  void dispose() {
    _over = true;
    session.api.held.changed.removeListener(_changed);
    for (final r in rooms.values) {
      r.dispose();
    }
    bids.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      await ask(again: false);
    } on Exception catch (e) {
      if (_over) return;
      error = '$e';
      notifyListeners();
    }
  }

  /// Changes something in the Gullyverse, which answers with the whole career.
  Future<Career> act(String method, String path, [Json? body]) async {
    final now = Career(await session.api.call(method, '/v1/gullyverse/$path', body: body));
    if (_over) return now;
    career = now;
    notifyListeners();
    load().ignore();
    return now;
  }

  Future<void> ask({bool again = true}) async {
    due = false;
    final asked = ++_asked;
    Future<Json?> maybe(String path, {required bool again}) async {
      try {
        return await session.api.get(path, again: again);
      } on Exception {
        return null;
      }
    }

    final more = Future.wait([
      for (final path in ['matches', 'me/fixtures', 'me/results', if (world == null) 'gullyverse/world']) maybe('/v1/$path', again: again),
    ]);
    final [Json answer, Json career] = await Future.wait<dynamic>([
      session.api.get('/v1/cups?limit=50', again: again),
      session.api.get('/v1/gullyverse', again: again),
    ]);
    final [played, coming, results, ...rest] = await more;
    if (_over || asked != _asked || session.user == null) return;
    cups = [for (final c in answer['cups'] as List) CupSummary(c)];
    this.career = Career(career);
    if (rest.firstOrNull case final got?) world = World(got);
    for (final id in [..._tournaments, ...yours.where((c) => c.status != 'finished').take(_followed).map((c) => c.id)]) {
      final known = rooms[id];
      if (known == null) {
        final room = rooms[id] = Room(session.api, session.link, id, me: session.user!.id);
        var turn = room.turn;
        room.addListener(() {
          room.turn == turn ? bids.value++ : notifyListeners();
          turn = room.turn;
        });
      } else if (again) {
        session.link.catchUp(known);
      }
    }
    matches = (played?['matches'] as List?)?.cast() ?? matches;
    if (coming != null) {
      toPlay = (coming['fixtures'] as List).cast();
      playedIn = [for (final c in (coming['cups'] as List).cast<Json>()) (id: c['id'], name: c['name'], competition: c['competition'])];
    }
    this.results = (results?['results'] as List?)?.cast() ?? this.results;
    error = null;
    notifyListeners();
    await askScores();
  }

  static const _on = {'toss', 'teams', 'playing'};

  /// A match was left. While it is on and none of yours, the inbox leads back to it.
  Future<void> leave(int match) async {
    if (matches.any((m) => m['id'] == match)) return;
    watching = match;
    await askScores();
  }

  /// Whether the other matches are asked for again when one of them has ended.
  bool _ended = false;

  Future<void> askScores() async {
    final asked = _asked, on = [for (final m in playing.take(_shown)) m['id'] as int, ?watching];
    if (on.isEmpty && scores.isEmpty) return;
    Future<Object?> ask(int id) async {
      try {
        return await session.api.get('/v1/matches/$id', again: true);
      } on Refused catch (e) {
        return e.gone ? false : null;
      } on Exception {
        return null;
      }
    }

    final states = await Future.wait([for (final id in on) ask(id)]);
    if (_over || asked != _asked) return;
    final now = <int, Stand>{};
    var ended = false;
    for (final (i, state) in states.indexed) {
      final id = on[i];
      if (state == null) {
        if (scores[id] case final known?) now[id] = known;
      } else if (state is Json && _on.contains(Game(state).status)) {
        now[id] = _stand(Game(state));
      } else if (id == watching) {
        watching = null;
      } else {
        ended = true;
      }
    }
    scores = now;
    notifyListeners();
    // Once for each, as the list of matches may be a moment behind.
    if (ended && !_ended) load().ignore();
    _ended = ended;
  }

  /// Two innings belong together, those of a super over too.
  static Stand _stand(Game g) {
    final all = g.play?.cards ?? const [], cards = all.skip(all.length - (all.isEmpty ? 0 : (all.length.isOdd ? 1 : 2))).toList();
    final last = cards.lastOrNull, target = last?.target ?? 0;
    return (
      sides: {for (final c in cards) c.batting: (runs: c.runs, wickets: c.wickets, balls: c.balls, out: c.wickets == 10)},
      batting: last?.batting,
      target: target > 0 ? target : null,
      names: [for (final t in g.teams) t.name.isEmpty ? t.runner : t.name],
      jerseys: [for (final t in g.teams) t.jersey],
    );
  }

  /// Those of your franchise under way, which the list of cups leaves out.
  List<int> get _tournaments => [
    for (final t in career?.running ?? const <Tournament>[])
      if (!t.over) t.cup,
  ];

  List<CupSummary> get yours => [...?cups?.where((c) => c.yours)];

  /// Cups of others with a free place, the one closest to full first.
  List<CupSummary> get free =>
      [...?cups?.where((c) => !c.yours && c.status == 'open' && c.managers < c.size)]
        ..sort((a, b) => (a.size - a.managers) - (b.size - b.managers));

  List<Room> get followed => [
    for (final id in [..._tournaments, ...yours.map((c) => c.id)])
      if (rooms[id] case final r? when r.loaded && session.knows(r.cup)) r,
  ];
}
