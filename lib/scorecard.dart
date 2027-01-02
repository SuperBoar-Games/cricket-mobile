/// What happened in a match: the scorecards, the commentary, and where the balls went.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'analysis.dart' show SoFar;
import 'ball_view.dart';
import 'cup.dart' show pitches;
import 'game.dart';
import 'ground.dart' show Numbers;
import 'live.dart';
import 'match_room.dart';
import 'motion.dart';
import 'oval.dart';
import 'players.dart';
import 'scene.dart';
import 'sections.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

/// Chooses an innings, the present one first.
class _Innings extends StatefulWidget {
  const _Innings(this.room, this.builder, {this.totals = true});
  final MatchRoom room;
  final Widget Function(BuildContext context, int innings, Widget picker) builder;

  /// Whether both totals are the buttons, or only the names, where the totals stand above them already.
  final bool totals;

  @override
  State<_Innings> createState() => _InningsState();
}

class _InningsState extends State<_Innings> with AutomaticKeepAliveClientMixin {
  int? _chosen;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final g = widget.room.game, cards = g.play?.cards ?? const <Innings>[];
    if (cards.isEmpty) {
      return _ground(widget.room, EmptyList(const Nothing('No balls bowled yet', null), padding: _inside(context)));
    }
    // Once it is over, the first of two is where a scorecard begins.
    final at = min(_chosen ?? (g.status == 'finished' ? 0 : cards.length - 1), cards.length - 1);
    return widget.builder(
      context,
      at,
      cards.length < 2
          ? const SizedBox()
          : cards.length == 2 && widget.totals
          ? _Totals(g, cards, at, (i) => setState(() => _chosen = i))
          : cards.length == 2
          ? Segments([for (final c in cards) g.name(c.batting)], {at}, (i) => setState(() => _chosen = i))
          : Pick<int>(at, {
              for (final (i, c) in cards.indexed) i: '${i > 1 ? 'Super Over, ' : ''}${g.name(c.batting)}',
            }, (i) => setState(() => _chosen = i)),
    );
  }
}

/// Both totals, each the button for its innings.
class _Totals extends StatelessWidget {
  const _Totals(this.game, this.cards, this.at, this.choose);
  final Game game;
  final List<Innings> cards;
  final int at;
  final void Function(int innings) choose;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.3,
    child: DecoratedBox(
      decoration: nameGround,
      child: Material(
        type: MaterialType.transparency,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final (i, card) in cards.indexed) Expanded(child: _one(i, card, i == at))],
          ),
        ),
      ),
    ),
  );

  Widget _one(int i, Innings card, bool on) {
    final ink = on ? Shade.pickInk : Shade.ink, begun = card.deliveries > 0;
    return Semantics(
      button: true,
      selected: on,
      inMutuallyExclusiveGroup: true,
      child: InkWell(
        onTap: () => choose(i),
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: Motion.still ? Duration.zero : Motion.short,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(color: on ? Shade.pick : Shade.pick.withValues(alpha: 0), borderRadius: BorderRadius.circular(14)),
          child: Row(
            spacing: 8,
            children: [
              Shirt(game.teams[card.batting].jersey, null, size: 42),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Whole(
                      card.batting == game.own ? '${game.name(card.batting)} (you)' : game.name(card.batting),
                      lines: 2,
                      style: TextStyle(fontSize: 13, height: 1.15, fontWeight: FontWeight.w600, color: ink),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text.rich(
                        TextSpan(
                          text: begun ? card.at(card.runs, card.wickets, tight: true) : 'Bats next',
                          children: [
                            if (begun)
                              TextSpan(
                                text: ' in ${oversText(card.balls)}',
                                style: sandText.copyWith(height: 1, color: on ? Shade.pickSoft : Shade.onSand),
                              ),
                          ],
                        ),
                        style: big(24, color: ink, height: 1.2),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The sand below the score of a match being played, or below the sky once it is over.
Widget _ground(MatchRoom room, Widget child) => room.game.status == 'finished' ? Beach(child: child) : Strand(child: child);

EdgeInsets _inside(BuildContext context) => EdgeInsets.fromLTRB(16, 10, 16, 24 + MediaQuery.paddingOf(context).bottom);

/// After bold words in the same line.
TextStyle get _said => sandText.copyWith(fontWeight: FontWeight.w400);

class CardTab extends StatelessWidget {
  const CardTab(this.room, {super.key, this.scene, this.said = const []});
  final MatchRoom room;

  /// Stands above the card once the match is over, and what is [said] of the result just below it.
  final Widget? scene;
  final List<Widget> said;

  static const Columns _bat = [('Runs', 48), ('Balls', 40), ('4s', 26), ('6s', 26), ('Longest', 56), ('Rate', 40)];
  static const Columns _skills = [('Timing', 54), ('Power', 50), ('v pace', 50), ('v spin', 50)];
  static const Columns _bowl = [('Overs', 40), ('Runs', 36), ('Wickets', 56), ('Dots', 36), ('Rate', 42)];

  @override
  Widget build(BuildContext context) => _Innings(room, (context, i, picker) {
    final play = room.game.play!, card = play.cards[i];
    final falls = [
      for (final e in room.events)
        if (e.innings == i && e.ball?.out != null) e.ball!,
    ];
    final yet = [
      for (final id in play.eleven(card.batting))
        if (card.batter(id) == null) id,
    ];
    final far = card.bat
        .where((b) => b.longestSix != null)
        .fold<Batted?>(null, (a, b) => a == null || b.longestSix! > a.longestSix! ? b : a);
    final more = [
      if (far != null) Fact('Longest six', '${context.who(far.player)}, ${far.longestSix} m'),
      // While it is played they stand with the partnerships.
      if (falls.isNotEmpty && room.whole && scene != null)
        Fact(
          'Fall of wickets',
          [for (final b in falls) '${card.at(b.score, b.wickets, tight: true)} ${context.who(b.out!['batter'])} (${oversText(b.balls)})']
              .join(', '),
        ),
    ];
    final players = context.session.players;
    final rows = <Widget>[
      if (card.deliveries == 0)
        FigureTable('Batting order', _skills, [
          for (final id in play.eleven(card.batting))
            if (players[id] case final p?)
              FigureLine(id, roleText(p), [
                for (final skill in ['timing', 'power', 'pace', 'spin']) '${p.bat[skill]}',
              ], _skills),
        ])
      else
        FigureTable('Batting', _bat, [
          for (final b in card.bat)
            FigureLine(
              b.player,
              b.how == null ? 'not out' : howOut(b.how!, b.bowler, b.fielder, context.who),
              [
                '${b.runs}',
                '${b.balls}',
                '${b.fours}',
                '${b.sixes}',
                b.longestSix == null ? '–' : '${b.longestSix} m',
                b.balls == 0 ? '0' : '${(b.runs * 100 / b.balls).round()}',
              ],
              _bat,
              tag: _tag(play, card.batting, b.player),
            ),
          for (final id in yet)
            FigureLine(
              id,
              [card.ended ? 'did not bat' : 'yet to bat', if (players[id] case final p?) roleText(p).toLowerCase()].join(', '),
              // The words have the whole row.
              const [],
              const [],
              tag: _tag(play, card.batting, id),
            ),
          FigureRow('Extras', _bat, ['${card.extras}', '', '', '', '', ''], main: 0),
          FigureRow('Total', _bat, [card.score, '', '', '', '', ''], main: 0, about: countOvers(card.balls), last: more.isNotEmpty),
          ...more,
          if (more.isNotEmpty) const SizedBox(height: 10),
        ]),
      if (card.bowl.isNotEmpty)
        FigureTable('Bowling', _bowl, [
          for (final b in card.bowl)
            FigureLine(
              b.player,
              null,
              [
                oversText(b.balls),
                '${b.runs}',
                '${b.wickets}',
                '${b.dots}',
                b.balls == 0 ? '0' : (b.runs * 6 / b.balls).toStringAsFixed(1),
              ],
              _bowl,
              main: 2,
            ),
        ]),
      if (scene == null) SoFar(room, i),
    ];
    if (scene case final scene?) return Coast('card', refresh: null, scene: (_, _) => scene, sand: [...said, picker], rest: rows);
    return Strand(
      child: ListView.builder(padding: _inside(context), itemCount: rows.length + 1, itemBuilder: (_, i) => i == 0 ? picker : rows[i - 1]),
    );
  }, totals: scene == null);

  static String _tag(Play play, int side, String id) =>
      [if (play.side(side)['leader'] == id) '(c)', if (play.side(side)['keeper'] == id) '(wk)'].join(' ');
}

/// A player and their figures, of which the [main] one is large.
class FigureLine extends StatelessWidget {
  const FigureLine(this.who, this.about, this.figures, this.columns, {super.key, this.main = 0, this.tag = ''});
  final String who, tag;
  final String? about;
  final List<String> figures;
  final Columns columns;
  final int main;

  @override
  Widget build(BuildContext context) {
    final p = context.session.players[who];
    return FigureRow(
      '${context.who(who)} $tag'.trim(),
      columns,
      figures,
      main: main,
      about: about,
      lines: 2,
      onTap: p == null ? null : () => showPlayer(context, p),
    );
  }
}

class Fact extends StatelessWidget {
  const Fact(this.label, this.text, {super.key});
  final String label, text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Text.rich(
      TextSpan(
        text: '$label  ',
        style: bold.copyWith(fontSize: 15, color: Shade.ink),
        children: [TextSpan(text: text, style: _said)],
      ),
    ),
  );
}

// ---------- Commentary ----------

class CommentaryTab extends StatefulWidget {
  const CommentaryTab(this.room, {super.key});
  final MatchRoom room;

  @override
  State<CommentaryTab> createState() => _CommentaryTabState();
}

class _CommentaryTabState extends State<CommentaryTab> {
  /// How many overs a match being played shows until all are asked for.
  static const _latest = 4;
  bool _whole = false;

  @override
  void initState() {
    super.initState();
    widget.room.history().ignore();
  }

  @override
  Widget build(BuildContext context) => _Innings(widget.room, (context, innings, picker) {
    // An over and what was said after it, or first what came after the last ball.
    final cards = <(Widget? head, List<Widget Function(BuildContext)> rows)>[];
    final oval = Oval(widget.room.game.edge, false), far = Oval(widget.room.game.edge, true);
    int? over;
    final all = told([
      for (final e in widget.room.events)
        if (e.innings == innings) e,
    ]);
    for (final e in all.reversed) {
      if (e.ball case final b?) {
        if (b.over != over) {
          over = b.over;
          final last = all.lastWhere((e) => e.ball?.over == over).ball!;
          final runs = all.where((e) => e.ball?.over == over).fold(0, (sum, e) => sum + e.ball!.runs);
          cards.add((
            SandHead(
              'Over ${b.over + 1}, ${context.who(b.bowler)}',
              aside: Text('${count(runs, 'run')}, ${widget.room.game.play!.cards[innings].at(last.score, last.wickets, tight: true)}'),
            ),
            [if (b.legal && b.number == 5) (context) => _overSum(context, e, b)],
          ));
        }
        cards.last.$2.add((context) => _ball(context, e, b, b.over.isOdd ? far : oval));
      } else if (_other(context, e) case final text?) {
        if (cards.isEmpty) cards.add((null, []));
        cards.last.$2.add((_) => Text(text, style: sandText));
      }
    }
    final shown = _whole || widget.room.game.status == 'finished' ? cards.length : min(cards.length, _latest);
    final end = shown < cards.length
        ? Padding(
            padding: const EdgeInsets.only(top: 18),
            child: FilledButton(style: secondOnSand, onPressed: () => setState(() => _whole = true), child: const Text('Earlier overs')),
          )
        : innings == 0
        ? _Opening(widget.room.game)
        : const SizedBox.shrink();
    return _ground(
      widget.room,
      ListView.builder(
        padding: _inside(context),
        itemCount: shown + 2,
        itemBuilder: (context, i) {
          if (i == 0) return picker;
          if (i > shown) return end;
          final (head, rows) = cards[i - 1];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              head ?? const SizedBox(height: 14),
              RowCard([for (final (i, row) in rows.indexed) SandLine(last: i == rows.length - 1, child: row(context))]),
            ],
          );
        },
      ),
    );
  });

  Widget _overSum(BuildContext context, Event e, Ball b) => Text.rich(
    TextSpan(
      text: 'After ${count(b.over + 1, 'over')}, run rate ${(b.score * 6 / b.balls).toStringAsFixed(2)}. ',
      style: bold,
      children: [
        TextSpan(
          text: [
            for (final l in e.bat)
              if (l.player != b.out?['batter']) '${context.who(l.player)} ${l.runs} (${l.balls}).',
            if (e.bowl case final l?) '${context.who(l.player)} ${l.wickets}/${l.runs} in ${oversText(l.balls)}.',
          ].join(' '),
          style: _said,
        ),
      ],
    ),
  );

  Widget _ball(BuildContext context, Event e, Ball b, Oval oval) => Row(
    spacing: 10,
    children: [
      SizedBox(
        width: 36,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text('${b.over}.${b.number + 1}', style: figures.copyWith(fontSize: 14, color: Shade.onSand)),
        ),
      ),
      BallDot(b),
      Expanded(
        child: Text.rich(
          TextSpan(
            text: '${context.who(b.batter)}: ${b.result}. ',
            style: bold,
            children: [
              TextSpan(
                text:
                    '${ballText(b, oval, context.who)}'
                    '${b.out == null ? '' : ' ${outText(b, context.who)}.'}',
                style: _said,
              ),
              if (e.reached case (:final mark, :final runs, :final balls)?)
                TextSpan(
                  text: ' ${mark == 100 ? 'Century' : 'Half-century'} for ${context.who(b.batter)}, $runs from $balls balls.',
                  style: bold,
                ),
            ],
          ),
        ),
      ),
    ],
  );

  String? _other(BuildContext context, Event e) {
    final g = widget.room.game;
    String who(Object? id) => context.who(id as String?);
    if (e.arrival case final id?) return '${who(id)} comes in.';
    if (e.part('timeout') case final t?) {
      final b = e.after, need = b == null || b.target == 0 ? '' : ' and need ${b.target - b.score} more';
      return '${t['side'] == null ? 'Drinks break.' : 'Strategic timeout, ${g.name(t['side'])}.'}'
          '${b == null ? '' : ' ${g.name(b.batting)} are ${b.score}/${b.wickets} after ${countOvers(b.balls)}$need.'}';
    }
    if (e.part('result') != null) return '${Outcome(e.part('result')!).text(g)}.';
    if (e.part('injury') case final i?) {
      final hurt = i['hurt'];
      if (hurt == null) return i['backFrom'] == null ? null : '${who(i['player'])} is back.';
      return '${who(i['player'])} is hurt: ${(hurt['name'] as String).toLowerCase()}.'
          '${i['sub'] == null ? '' : ' ${who(i['sub'])} fields instead.'}';
    }
    if (e.part('impact') case final i?) return 'Impact Player for ${g.name(i['side'])}: ${who(i['in'])} replaces ${who(i['out'])}.';
    if (e.part('retired') case final r?) return '${who(r['player'])} retires, ${who(r['in'])} comes in.';
    if (e.part('replacement') case final r?) return '${who(r['in'])} replaces ${who(r['out'])}.';
    if (e.part('stoppage') case final s?) {
      return 'Rain. ${(s['seconds'] as int) ~/ 60} minutes lost, ${oversText(s['limit'])} overs a side.'
          '${s['target'] == null ? '' : ' The target is ${s['target']}.'}';
    }
    if (e.part('inningsEnd') case final i?) {
      final best = [
        if (e.bestBat case final b?) '${who(b.player)} made ${b.runs} from ${count(b.balls, 'ball')}',
        if (e.bestBowl case final b?) '${who(b.player)} took ${b.wickets} for ${b.runs}',
      ].join(', ');
      return '${g.name(i['batting'])} end on ${g.play!.cards[e.innings].at(i['runs'], i['wickets'])}.'
          '${best.isEmpty ? '' : ' $best.'}${i['target'] == null ? '' : ' The target is ${i['target']}.'}';
    }
    if (e.part('fieldMove') case final f?) return '${who(f['fielder'])} moves ${f['deep'] == true ? 'back to the rope' : 'in'}.';
    return null;
  }
}

/// Where the commentary begins: the toss, the pitch and who plays.
class _Opening extends StatelessWidget {
  const _Opening(this.game);
  final Game game;

  @override
  Widget build(BuildContext context) {
    final play = game.play!, first = play.cards.first.batting, winner = game.tossWinner, pitch = pitches[game.day?['pitch']];
    final columns = [
      for (final side in [first, 1 - first])
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              spacing: 6,
              children: [
                Shirt(game.teams[side].jersey, null, size: 34),
                Expanded(
                  child: Text(game.name(side), style: bold.copyWith(height: 1.2, color: Shade.ink)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(play.eleven(side).map(context.who).join('\n'), style: sandText),
          ],
        ),
    ];
    return SandPart('Before the first ball', [
      Text(
        [
          if (winner != null && game.tossChoice != null)
            '${game.name(winner)} won the toss and chose to ${game.tossChoice == 'bat' ? 'bat' : 'bowl'}.',
          if (pitch != null) '${pitch.$1}. ${pitch.$2}',
        ].join(' '),
        style: sandText,
      ),
      const SizedBox(height: 12),
      if (largeText(context))
        ...columns.expand((c) => [c, if (c != columns.last) const SizedBox(height: 12)])
      else
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 14,
          children: [for (final c in columns) Expanded(child: c)],
        ),
    ]);
  }
}

// ---------- Where the balls went ----------

class ShotsTab extends StatefulWidget {
  const ShotsTab(this.room, {super.key});
  final MatchRoom room;

  @override
  State<ShotsTab> createState() => _ShotsTabState();
}

class _ShotsTabState extends State<ShotsTab> {
  static const _kinds = [
    (ShotMap.six, 'Six'),
    (ShotMap.four, 'Four'),
    (ShotMap.runs, 'Runs'),
    (ShotMap.none, 'No run'),
    (ShotMap.out, 'Out'),
  ];

  /// What a colour on the ground means, and how many balls went that way as a bar beside it.
  static Widget _count(String name, Color colour, int many, int most) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        spacing: 10,
        children: [
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(fit: BoxFit.scaleDown, child: Swatch(colour, name)),
            ),
          ),
          Expanded(
            flex: 5,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: many / most,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colour,
                    border: Border.all(color: Shade.ink),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: SizedBox(height: many == 0 ? 0 : 12),
                ),
              ),
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('$many', style: figures.copyWith(fontSize: 15, color: Shade.ink)),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  String _batter = '';
  late final _oval = Oval(widget.room.game.edge, false);

  @override
  void initState() {
    super.initState();
    widget.room.history().ignore();
  }

  @override
  Widget build(BuildContext context) => _Innings(widget.room, (context, innings, picker) {
    final card = widget.room.game.play!.cards[innings];
    final batter = card.batter(_batter) == null ? '' : _batter;
    final balls = [
      for (final e in widget.room.events)
        if (e.innings == innings && (batter.isEmpty || e.ball?.batter == batter)) ?e.ball,
    ];
    final tracked = balls.where(wasFilmed).toList();
    int runs(bool Function(Ball) which) => balls.where(which).fold(0, (sum, b) => sum + b.bat);
    final faced = balls.where((b) => b.wides == 0).length, many = <Color, int>{};
    for (final b in balls) {
      many.update(ShotMap.colour(b), (n) => n + 1, ifAbsent: () => 1);
    }
    final most = many.values.fold(1, max);
    return _ground(
      widget.room,
      ListView(
        padding: _inside(context),
        children: [
          picker,
          const SizedBox(height: 10),
          Pick<String>(
            batter,
            {'': 'Every batter', for (final b in card.bat) b.player: '${context.who(b.player)}, ${b.runs} from ${b.balls}'},
            (id) => setState(() => _batter = id),
            label: 'Batter',
          ),
          const SizedBox(height: 14),
          SandCard([
            if (balls.isNotEmpty && tracked.isEmpty)
              Text('Shot directions were not recorded for these deliveries.', style: sandText)
            else
              Center(
                child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: ShotMap(_oval, tracked)),
              ),
            const SizedBox(height: 8),
            for (final (colour, name) in _kinds) _count(name, colour, many[colour] ?? 0, most),
            const SizedBox(height: 14),
            Numbers([
              ('Off the bat', '${runs((_) => true)}'),
              ('Balls', '$faced'),
              ('Strike rate', faced == 0 ? '0' : '${(runs((_) => true) * 100 / faced).round()}'),
              if (tracked.length == balls.length) ...[
                ('Off side', '${runs((b) => b.end.dx > 0)}'),
                ('Leg side', '${runs((b) => b.end.dx <= 0)}'),
              ],
              ('In boundaries', '${runs((b) => b.boundary > 0)}'),
            ]),
            const SizedBox(height: 10),
            Text(
              'Seen from behind the bowler, the off side on the left for everyone. Balls not hit are counted but not drawn.',
              style: sandText,
            ),
          ]),
        ],
      ),
    );
  });
}

class Swatch extends StatelessWidget {
  const Swatch(this.color, this.text, {super.key});
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Shade.ink),
        ),
        child: const SizedBox.square(dimension: 12),
      ),
      Flexible(child: Text(text, style: sandText.copyWith(fontSize: 13))),
    ],
  );
}
