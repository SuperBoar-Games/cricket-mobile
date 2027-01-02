/// Both sides of a match against each other, for its page: before it the best of each on the day and what speaks for whom,
/// after it who did best and the way to the result.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'analysis.dart';
import 'fixtures.dart';
import 'game.dart';
import 'grades.dart';
import 'models.dart';
import 'motion.dart';
import 'players.dart';
import 'report.dart' show teamOf;
import 'room.dart';
import 'scene.dart';
import 'session.dart';
import 'table.dart' show LastResults;
import 'theme.dart';
import 'widgets.dart';

/// What a player is here for: "81*" and "off 44". The [star] is the player of the match.
typedef Feat = ({String player, String figure, String about, bool star});

/// The best of both sides in their shirts, a card for each side.
class BestOfBoth extends StatelessWidget {
  const BestOfBoth(this.title, this.sides, this.feats, {super.key});

  /// None where another heading stands above them.
  final String? title;
  final List<Shirts> sides;

  /// Of each side, or null while nobody knows.
  final List<List<Feat>>? feats;

  @override
  Widget build(BuildContext context) {
    final large = largeText(context);
    final cards = [
      for (final (i, side) in sides.indexed)
        Semantics(
          container: true,
          label: 'Best of ${side.team.name}',
          child: DecoratedBox(
            decoration: SandCard.ground,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: feats == null
                  ? const SizedBox(height: 172)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // As high as those beside them.
                        for (final f in feats![i])
                          large
                              ? _Feat(f, side.jersey, narrow: title == null)
                              : Expanded(child: _Feat(f, side.jersey, narrow: title == null)),
                      ],
                    ),
            ),
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) SandHead(title!),
        if (large)
          ...cards.expand((c) => [c, if (c != cards.last) const SizedBox(height: 10)])
        else
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [for (final c in cards) Expanded(child: c)],
            ),
          ),
      ],
    );
  }
}

class _Feat extends StatelessWidget {
  const _Feat(this.feat, this.jersey, {required this.narrow});
  final Feat feat;
  final String jersey;

  /// Too little room for a name beside the shirt.
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final player = context.session.players[feat.player], name = player?.name ?? '';
    final named = Text(
      name,
      style: TextStyle(fontSize: 14.5, height: 1.2, fontWeight: FontWeight.w600, color: Shade.ink),
    );
    return MergeSemantics(
      child: Semantics(
        button: player != null,
        child: Give(
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: player == null ? null : () => showPlayer(context, player),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 5,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      ExcludeSemantics(
                        child: ShirtBack(jersey, size: narrow ? 50 : 62, name: lastName(name), number: player?.shirt),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text.rich(
                                TextSpan(
                                  text: feat.figure,
                                  children: [TextSpan(text: ' ${feat.about}', style: sandText.copyWith(height: 1))],
                                ),
                                style: big(25, color: Shade.ink),
                              ),
                            ),
                            if (!narrow) named,
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (narrow) named,
                  if (feat.star) const FittedBox(fit: BoxFit.scaleDown, child: Sign('Player of the match', gold: true)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------- Before the match ----------

/// Who is good and in form on the day, and both teams beside each other.
class Before extends StatelessWidget {
  const Before(this.room, this.preparation, {super.key});
  final Room room;
  final Preparation preparation;

  @override
  Widget build(BuildContext context) {
    final sides = kitsOf(room.cup, preparation.fixture);
    final fit = [
      for (final s in sides)
        [
          for (final c in preparation.teams)
            if (c.team == s.team.id) ...c.players.where((p) => p.plays && context.session.players[p.player] != null),
        ],
    ];
    Feat best(List<Fitness> of, String about, num Function(Fitness) skill) {
      final one = of.reduce((a, b) => skill(b) > skill(a) ? b : a);
      return (player: one.player, figure: '${skill(one).round()}', about: about, star: false);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sides.length == 2 && fit.every((f) => f.isNotEmpty))
          BestOfBoth('Best on the day', sides, [
            for (final f in fit) [best(f, 'batting', (p) => p.batting), best(f, 'bowling', (p) => p.bowling)],
          ]),
        if (sides.length == 2) WithGrades(room, (context, grades) => SandPart('Both teams', [_Compared(room, preparation, sides, grades)])),
      ],
    );
  }
}

/// The names of the server for what it grades in a squad, and those here.
const _graded = {
  'Batting strength and depth': 'Batting',
  'Bowling strength and variety': 'Bowling',
  'Fielding and wicketkeeping': 'Fielding',
  'Experience and leadership': 'Experience',
};

class _Compared extends StatelessWidget {
  const _Compared(this.room, this.preparation, this.sides, this.grades);
  final Room room;
  final Preparation preparation;
  final List<Shirts> sides;
  final Grades grades;

  @override
  Widget build(BuildContext context) {
    final ids = [for (final s in sides) s.team.id];
    final [home, away] = ids;
    Condition? state(int team) => preparation.teams.where((t) => t.team == team).firstOrNull;
    (num, num)? both(num? Function(int team) of) => switch ((of(home), of(away))) {
      (final a?, final b?) => (a, b),
      _ => null,
    };
    final bars = [
      ('Squad', both((t) => grades.of[t]?.rating)),
      for (final MapEntry(:key, :value) in _graded.entries)
        (value, both((t) => grades.of[t]?.parts.where((p) => p.name == key).firstOrNull?.score)),
      ('Morale', both((t) => state(t)?.morale)),
    ];
    Widget said(String text) => Text(text, style: sandText.copyWith(color: Shade.ink, height: 1.25));
    Widget form(int team) => switch (room.cup.table.where((s) => s.team == team).firstOrNull?.form) {
      final f? when f.isNotEmpty => LastResults(f.length > 5 ? f.sublist(f.length - 5) : f),
      _ => said('None yet'),
    };
    final words = [
      ('Table', [for (final t in ids) said(placeOf(room.cup, t) ?? 'Not played yet')]),
      ('Last five', [for (final t in ids) form(t)]),
      (
        'Extra help',
        [
          for (final t in ids)
            said(switch (state(t)?.lifts) {
              final l? when l.isNotEmpty => inWords(l),
              _ => 'None',
            }),
        ],
      ),
      ('Injuries', [for (final t in ids) said('${state(t)?.players.where((p) => p.injury != null).length ?? 0}')]),
    ];
    return _Facing(
      names: [for (final s in sides) s.team.name],
      rows: [
        for (final (name, values) in bars)
          if (values case (final a, final b)?)
            (name, [_strength(a, less: a.round() < b.round(), end: false), _strength(b, less: b.round() < a.round(), end: true)]),
        ...words,
      ],
    );
  }

  /// Out of 100: the figure at the outer side, and the bar grows from the middle.
  static Widget _strength(num value, {required bool less, required bool end}) {
    final parts = [
      SizedBox(
        width: 32,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: end ? Alignment.centerRight : Alignment.centerLeft,
          child: Text('${value.round()}', style: big(19, color: Shade.ink)),
        ),
      ),
      Expanded(child: _Share(value / 100, less ? _pale : Shade.ink, right: !end)),
    ];
    return Row(spacing: 4, children: end ? parts.reversed.toList() : parts);
  }

  static Color get _pale => Color.lerp(SandCard.ground.color, Shade.ink, 0.42)!;
}

class _Share extends StatelessWidget {
  const _Share(this.share, this.color, {required this.right});
  final double share;
  final Color color;

  /// It lies at the right end of its room.
  final bool right;

  @override
  Widget build(BuildContext context) => Align(
    alignment: right ? Alignment.centerRight : Alignment.centerLeft,
    child: FractionallySizedBox(
      widthFactor: share.clamp(0, 1).toDouble(),
      child: DecoratedBox(
        decoration: BoxDecoration(color: color, borderRadius: const BorderRadius.all(Radius.circular(99))),
        child: const SizedBox(height: 13),
      ),
    ),
  );
}

/// Rows with their name in the middle and what belongs to each side beside it.
class _Facing extends StatelessWidget {
  const _Facing({required this.names, required this.rows, this.ruled = true});
  final List<String> names;
  final List<(String, List<Widget>)> rows;
  final bool ruled;

  @override
  Widget build(BuildContext context) {
    // Larger letters would leave the bars no room.
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4);
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: scaler),
      child: Column(
        children: [
          if (ruled)
            Row(
              spacing: 16,
              children: [
                for (final (i, name) in names.indexed)
                  Expanded(
                    child: Text(
                      name,
                      textAlign: i == 0 ? TextAlign.start : TextAlign.end,
                      style: bold.copyWith(color: Shade.ink),
                    ),
                  ),
              ],
            ),
          for (final row in rows)
            CustomPaint(
              foregroundPainter: ruled && row != rows.last ? const SandRule() : null,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: ruled ? 36 : 0),
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: ruled ? 5 : 4),
                  child: MergeSemantics(
                    child: Row(
                      crossAxisAlignment: ruled ? CrossAxisAlignment.center : CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Semantics(
                            label: '${row.$1}, ${names[0]}',
                            child: Align(alignment: Alignment.centerLeft, heightFactor: 1, child: row.$2[0]),
                          ),
                        ),
                        SizedBox(
                          width: scaler.scale(76) + 14,
                          child: ExcludeSemantics(
                            child: Text(row.$1, textAlign: TextAlign.center, style: sandText.copyWith(height: 1.2)),
                          ),
                        ),
                        Expanded(
                          child: Semantics(
                            label: names[1],
                            child: DefaultTextStyle.merge(
                              textAlign: TextAlign.end,
                              child: Align(alignment: Alignment.centerRight, heightFactor: 1, child: row.$2[1]),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------- After the match ----------

/// The best of both sides and how it was won. Without a ball, or when the match is not kept any more, there is nothing.
class Played extends StatelessWidget {
  const Played(this.room, this.fixture, {super.key});
  final Room room;
  final Fixture fixture;

  static const _best = 'Best of both sides';

  @override
  Widget build(BuildContext context) {
    final match = fixture.match, sides = kitsOf(room.cup, fixture);
    if (match == null || sides.length < 2) return const SizedBox.shrink();
    final game = Game({
      'teams': [
        for (final s in sides) {'id': s.team.id, 'name': s.team.name, 'jersey': s.jersey},
      ],
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Fetch(
          '/v1/matches/$match/report',
          instead: (context, error) => error == null ? BestOfBoth(_best, sides, null) : _lost(_best, error),
          missing: const SizedBox.shrink(),
          (context, answer, _) => _feats(context, sides, game, (answer['cards'] as List).cast<Innings>().take(2)),
        ),
        Fetch(
          '/v1/matches/$match/analysis',
          instead: (context, error) => error == null
              ? const SandPart(HowWon.title, [SizedBox(height: 240, child: Loading.rows('Loading the analysis'))])
              : _lost(HowWon.title, error),
          missing: const SizedBox.shrink(),
          (context, answer, _) => HowWon(game, answer),
        ),
      ],
    );
  }

  static Widget _lost(String title, String error) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [SandHead(title), Notice(error, warn: true)]);

  Widget _feats(BuildContext context, List<Shirts> sides, Game game, Iterable<Innings> cards) {
    if (cards.isEmpty) return const SizedBox.shrink();
    Widget best(Json? answer) {
      final star = answer?['awards']?['playerOfTheMatch'], side = teamOf(game, answer?['awards']?['teams']?['playerOfTheMatch']);
      return BestOfBoth(_best, sides, [
        for (final i in [0, 1]) bestOf(cards, i, star: side == null || side.id == sides[i].team.id ? star : null),
      ]);
    }

    // Who was the player of the match only adds a sign.
    return Fetch('/v1/cups/${room.id}/fixtures/${fixture.id}/statistics', instead: (_, _) => best(null), (_, answer, _) => best(answer));
  }

  /// The [most] with the most runs, and as many with the most wickets and the lower rate.
  static List<Feat> bestOf(Iterable<Innings> cards, int side, {Object? star, int most = 2}) {
    final bat = [
      for (final c in cards)
        if (c.batting == side) ...c.bat.where((b) => b.balls > 0),
    ]..sort((a, b) => a.runs != b.runs ? b.runs - a.runs : a.balls - b.balls);
    final bowl = [
      for (final c in cards)
        if (c.batting != side) ...c.bowl.where((b) => b.balls > 0),
    ]..sort((a, b) => a.wickets != b.wickets ? b.wickets - a.wickets : (a.runs / a.balls).compareTo(b.runs / b.balls));
    return [
      for (final b in bat.take(most))
        (player: b.player, figure: '${b.runs}${b.how == null ? '*' : ''}', about: 'off ${b.balls}', star: b.player == star),
      for (final b in bowl.take(most))
        (
          player: b.player,
          figure: '${b.wickets}/${b.runs}',
          about: 'in ${oversText(b.balls)}',
          star: b.player == star && !bat.take(most).any((a) => a.player == star),
        ),
    ];
  }
}

/// The rate of both sides in each phase as bars that face each other, the first side on the left.
class PhaseBars extends StatelessWidget {
  const PhaseBars(this.game, this.innings, this.colours, {super.key});
  final Game game;
  final List<Json> innings;

  /// By innings.
  final List<Color> colours;

  static const _names = ['Powerplay', 'Middle', 'Death'];

  @override
  Widget build(BuildContext context) {
    final most = innings.expand((i) => i['phases'] as List).fold<num>(1, (n, p) => max(n, p['rate'] as num));
    Widget side(int batting, int phase) {
      final at = innings.indexWhere((i) => i['batting'] == batting);
      final Json? p = at < 0 ? null : (innings[at]['phases'] as List).cast<Json>().where((p) => p['phase'] == phase).firstOrNull;
      final right = batting == 0;
      if (p == null) return Text('Not reached', style: sandText);
      return Column(
        crossAxisAlignment: right ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        spacing: 2,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(
                text: '${p['runs']}/${p['wickets']}',
                children: [TextSpan(text: ' at ${(p['rate'] as num).toStringAsFixed(1)}', style: sandText.copyWith(height: 1))],
              ),
              style: big(19, color: Shade.ink),
            ),
          ),
          _Share((p['rate'] as num) / most, colours[at], right: right),
        ],
      );
    }

    return Column(
      children: [
        Text(
          'Runs an over in each phase',
          textAlign: TextAlign.center,
          style: bold.copyWith(color: Shade.ink),
        ),
        _Facing(
          ruled: false,
          names: [game.name(0), game.name(1)],
          rows: [
            for (final (phase, name) in _names.indexed)
              if (innings.any((i) => (i['phases'] as List).any((p) => p['phase'] == phase))) (name, [side(0, phase), side(1, phase)]),
          ],
        ),
      ],
    );
  }
}
