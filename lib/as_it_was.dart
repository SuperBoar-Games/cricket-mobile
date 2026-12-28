/// A match as it was with one of its balls. What came later, or a player's card of today, must not change the picture of it.
library;

import 'dart:ui' show Offset;

import 'game.dart';
import 'models.dart';
import 'oval.dart';

/// The engine records the keeper directly before the bowler, behind the striker's stumps.
String? keeperAt(Ball ball, Game game) {
  final field = ball.field;
  if (field.length > 1 && field.last['player'] == ball.bowler) {
    final keeper = field[field.length - 2];
    if (keeper['x'] == 0 && (keeper['y'] as num) <= 0) return keeper['player'];
  }
  return game.play?.side(1 - ball.batting)['keeper'];
}

/// Whether there is a ball to show. Of matches from the old game only the result of each ball is known.
bool wasFilmed(Ball ball) => ball.track('speed') > 0;

/// Matches from before the server kept the scene of each ball have only the ground as it is now.
Game asItWas(Game game, Event event) {
  final play = game.play, ball = event.ball, scene = event.part('scene');
  if (play == null || ball == null) return game;
  final fields = 1 - ball.batting;
  final sides = [
    for (final (i, side) in (play.j['sides'] as List).cast<Json>().indexed) i == fields ? {...side, 'keeper': keeperAt(ball, game)} : side,
  ];
  if (scene == null) {
    return Game({
      ...game.j,
      'play': {...play.j, 'sides': sides},
    });
  }
  final cards = [
    for (final (i, card) in play.cards.take(event.innings + 1).indexed)
      i < event.innings ? card.j : {...card.j, 'overs': (card.j['overs'] as List?)?.take(ball.over + 1).toList()},
  ];
  return Game({
    ...game.j,
    'play': {...play.j, ...scene, 'cards': cards, 'sides': sides},
  });
}

/// For a ball that is watched again: those in the middle after it are those of the ball that followed.
Game watchedAgain(Game game, Event event, Iterable<Event> events) {
  final play = game.play, ball = event.ball;
  if (play == null || ball == null) return game;
  final next = events.where((e) => e.number > event.number && e.innings == event.innings && e.ball != null).firstOrNull?.ball ?? ball;
  return Game({
    ...game.j,
    'play': {
      ...play.j,
      'now': {
        ...?(play.j['now'] as Json?),
        'batting': next.batting,
        'over': next.over,
        'striker': next.batter,
        'nonStriker': next.nonStriker,
      },
    },
  });
}

/// The player as the match knew them. A style without a name is from before it was kept, and says only how they look.
Json? _known(Game game, String id) =>
    game.teams.map((t) => t.styles[id] as Json?).where((style) => style?.containsKey('name') ?? false).firstOrNull;

bool leftHanded(Game game, Map<String, Player> players, String id) => switch (_known(game, id)) {
  final style? => style['bats'] == 'left',
  null => players[id]?.leftHanded ?? false,
};

bool spins(Game game, Map<String, Player> players, Ball ball) {
  final String? kind = _known(game, ball.bowler)?['bowls']?['kind'];
  return kind == null ? players[ball.bowler]?.spins ?? ball.track('speed') < 27 : !kind.startsWith('fast');
}

const _spare = ['point', 'cover', 'extraCover', 'midOff', 'midOn', 'midwicket', 'squareLeg', 'shortThird', 'fineLeg'];

/// The ball with a place for everybody. Matches brought over from the old game have all of them on the striker's stumps.
Ball placed(Ball ball, Game game) {
  final keeper = keeperAt(ball, game);
  double at(Json p, String way) => (p[way] as num? ?? 0).toDouble();
  bool lost(Json p) {
    final x = at(p, 'x'), y = at(p, 'y');
    if (x == 0 && y == 0) return true;
    return p['player'] != keeper && p['player'] != ball.bowler && x.abs() < 1.6 && y >= -1 && y <= pitchLength;
  }

  if (!ball.field.any(lost)) return ball;
  final edge = game.day == null ? const <num>[] : game.edge;
  final oval = Oval(edge.isEmpty ? List.filled(40, 68) : edge, ball.over.isOdd), free = [for (final name in _spare) oval.spot(name)];
  final taken = [
    for (final p in ball.field)
      if (!lost(p)) Offset(at(p, 'x'), at(p, 'y')),
  ];
  Json place(Json p) {
    if (!lost(p)) return p;
    if (p['player'] == ball.bowler) return {...p, 'x': 0.55, 'y': 18.4};
    if (p['player'] == keeper) return {...p, 'x': 0, 'y': ball.track('speed') < 27 ? -2 : -15};
    if (free.isEmpty) return p;
    final i = free.indexWhere((to) => taken.every((other) => (to - other).distance >= 3)), to = free.removeAt(i < 0 ? 0 : i);
    taken.add(to);
    return {...p, 'x': to.dx, 'y': to.dy};
  }

  return Ball({
    ...ball.j,
    'field': [for (final p in ball.field) place(p)],
  });
}
