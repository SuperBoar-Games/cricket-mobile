/// What happened in a match: the scorecards, the commentary, and where the balls went.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'ball_view.dart';
import 'game.dart';
import 'ground.dart' show Numbers;
import 'live.dart';
import 'match_room.dart';
import 'oval.dart';
import 'players.dart';
import 'scene.dart';
import 'sections.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

/// Chooses an innings, the present one first.
class _Innings extends StatefulWidget {
  const _Innings(this.room, this.builder);
  final MatchRoom room;
  final Widget Function(BuildContext context, int innings, Widget picker) builder;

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
          : cards.length == 2
          ? Segments([for (final c in cards) g.name(c.batting)], {at}, (i) => setState(() => _chosen = i))
          : Pick<int>(at, {
              for (final (i, c) in cards.indexed) i: '${i > 1 ? 'Super Over, ' : ''}${g.name(c.batting)}',
            }, (i) => setState(() => _chosen = i)),
    );
  }
}

/// The sand below the score of a match being played, or below the sky once it is over.
Widget _ground(MatchRoom room, Widget child) => room.game.status == 'finished' ? Beach(child: child) : Strand(child: child);

EdgeInsets _inside(BuildContext context) => EdgeInsets.fromLTRB(16, 10, 16, 24 + MediaQuery.paddingOf(context).bottom);

/// After bold words in the same line.
final _said = sandText.copyWith(fontWeight: FontWeight.w400);

class CardTab extends StatelessWidget {
  const CardTab(this.room, {super.key, this.scene, this.said = const []});
  final MatchRoom room;

  /// Stands above the card once the match is over, and what is [said] of the result just below it.
  final Widget? scene;
  final List<Widget> said;

  static const Columns _bat = [('Runs', 54), ('Balls', 42), ('4s', 28), ('6s', 28), ('Rate', 42)];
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
      if (yet.isNotEmpty && !card.ended) Fact('Yet to bat', yet.map(context.who).join(', ')),
      if (falls.isNotEmpty && room.whole)
        Fact(
          'Fall of wickets',
          [for (final b in falls) '${card.at(b.score, b.wickets, tight: true)} ${context.who(b.out!['batter'])} (${oversText(b.balls)})']
              .join(', '),
        ),
    ];
    final rows = <Widget>[
      FigureTable('Batting', _bat, [
        for (final b in card.bat)
          FigureLine(
            b.player,
            b.how == null ? 'not out' : howOut(b.how!, b.bowler, b.fielder, context.who),
            ['${b.runs}', '${b.balls}', '${b.fours}', '${b.sixes}', b.balls == 0 ? '0' : '${(b.runs * 100 / b.balls).round()}'],
            _bat,
            tag: _tag(play, card.batting, b.player),
          ),
        FigureRow('Extras', _bat, ['${card.extras}', '', '', '', ''], main: 0),
        FigureRow('Total', _bat, [card.score, '', '', '', ''], main: 0, about: '${oversText(card.balls)} overs', last: more.isNotEmpty),
        ...more,
        if (more.isNotEmpty) const SizedBox(height: 10),
      ]),
      FigureTable('Bowling', _bowl, [
        for (final b in card.bowl)
          FigureLine(
            b.player,
            null,
            [oversText(b.balls), '${b.runs}', '${b.wickets}', '${b.dots}', b.balls == 0 ? '0' : (b.runs * 6 / b.balls).toStringAsFixed(1)],
            _bowl,
            main: 2,
          ),
      ]),
    ];
    if (scene case final scene?) return Coast('card', refresh: null, scene: (_, _) => scene, sand: [...said, picker], rest: rows);
    return Strand(
      child: ListView.builder(padding: _inside(context), itemCount: rows.length + 1, itemBuilder: (_, i) => i == 0 ? picker : rows[i - 1]),
    );
  });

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
        style: bold.copyWith(fontSize: 15, color: Shade.dark),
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
    final all = [
      for (final e in widget.room.events)
        if (e.innings == innings) e,
    ];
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
            [],
          ));
        }
        cards.last.$2.add((context) => _ball(context, b, b.over.isOdd ? far : oval));
      } else if (_other(context, e) case final text?) {
        if (cards.isEmpty) cards.add((null, []));
        cards.last.$2.add((_) => Text(text, style: sandText));
      }
    }
    return _ground(
      widget.room,
      ListView.builder(
        padding: _inside(context),
        itemCount: cards.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) return picker;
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

  Widget _ball(BuildContext context, Ball b, Oval oval) => Row(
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
            ],
          ),
        ),
      ),
    ],
  );

  String? _other(BuildContext context, Event e) {
    final g = widget.room.game;
    String who(Object? id) => context.who(id as String?);
    if (e.part('timeout') case final t?) return t['side'] == null ? 'Drinks break.' : 'Strategic timeout, ${g.name(t['side'])}.';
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
      return '${g.name(i['batting'])} end on ${g.play!.cards[e.innings].at(i['runs'], i['wickets'])}.${i['target'] == null ? '' : ' The target is ${i['target']}.'}';
    }
    if (e.part('fieldMove') case final f?) return '${who(f['fielder'])} moves ${f['deep'] == true ? 'back to the rope' : 'in'}.';
    return null;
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
    int runs(bool Function(Ball) which) => balls.where(which).fold(0, (sum, b) => sum + b.bat);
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
            Center(
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: ShotMap(_oval, balls)),
            ),
            const SizedBox(height: 8),
            const Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                Swatch(ShotMap.runs, 'Runs'),
                Swatch(ShotMap.four, 'Four'),
                Swatch(ShotMap.six, 'Six'),
                Swatch(ShotMap.out, 'Out'),
                Swatch(ShotMap.none, 'No run'),
              ],
            ),
            const SizedBox(height: 14),
            Numbers([
              ('Off side', '${runs((b) => b.end.dx > 0)}'),
              ('Leg side', '${runs((b) => b.end.dx <= 0)}'),
              ('In boundaries', '${runs((b) => b.boundary > 0)}'),
            ]),
            const SizedBox(height: 10),
            const Text('Seen from behind the bowler, the off side on the left for everyone.', style: sandText),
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
          border: Border.all(color: Shade.dark),
        ),
        child: const SizedBox.square(dimension: 12),
      ),
      Text(text, style: sandText.copyWith(fontSize: 13)),
    ],
  );
}
