/// A finished match in figures and bars: how it was won, a team phase by phase, the pitch, and the two captains.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'game.dart';
import 'live.dart';
import 'models.dart';
import 'report.dart';
import 'scene.dart';
import 'theme.dart';
import 'widgets.dart';

List<Json> _rows(Object? list) => (list as List? ?? const []).cast();

/// The bars of a rate, and of what was gained.
Color get barFill => Shade.night ? const Color(0xff4fa9bf) : const Color(0xff1f7389);
Color get _quietFill => Shade.night ? const Color(0xff8d8296) : const Color(0xff8a7d72);

TextStyle get small => sandText.copyWith(fontSize: 14, height: 1.35);
TextStyle get _name => TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w600, color: Shade.ink);

const phaseNames = ['Powerplay', 'Middle overs', 'Death overs'];

/// Overs count from 0, and a Power Surge leaves holes: "1 to 4, 7 to 8".
String oversIn(List<int> overs) {
  final runs = <(int, int)>[];
  for (final o in overs) {
    runs.isNotEmpty && runs.last.$2 == o - 1 ? runs.last = (runs.last.$1, o) : runs.add((o, o));
  }
  return runs.map((r) => r.$1 == r.$2 ? '${r.$1 + 1}' : '${r.$1 + 1}–${r.$2 + 1}').join(', ');
}

/// A bar that is filled to [share], with a mark across it at [mark].
class _Bar extends StatelessWidget {
  const _Bar(this.share, {this.mark, this.color, this.gained});
  final double share;
  final double? mark;
  final Color? color;

  /// What came on top, in the colour of the bars, behind the rest in ink.
  final double? gained;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 20,
      child: CustomPaint(size: Size.infinite, painter: _BarPaint(share, mark, gained, color ?? barFill, Shade.ink, Shade.line)),
    ),
  );
}

class _BarPaint extends CustomPainter {
  const _BarPaint(this.share, this.mark, this.gained, this.fill, this.ink, this.track);
  final double share;
  final double? mark, gained;
  final Color fill, ink, track;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint(), top = size.height / 2 - 5, all = Rect.fromLTWH(0, top, size.width, 10);
    void part(double of, Color color) => canvas.drawRect(Rect.fromLTWH(0, top, size.width * of.clamp(0, 1), 10), paint..color = color);
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(all, const Radius.circular(5)));
    part(1, track);
    if (gained case final gained?) part(gained, fill);
    part(share, gained == null ? fill : ink);
    canvas.restore();
    if (mark case final mark?) {
      final at = (size.width * mark).clamp(1.5, size.width - 1.5);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(at - 1.5, 0, 3, size.height), const Radius.circular(2)), paint..color = ink);
    }
  }

  @override
  bool shouldRepaint(_BarPaint old) =>
      old.share != share || old.mark != mark || old.gained != gained || old.fill != fill || old.ink != ink || old.track != track;
}

/// The score of a [phase] with its runs an over as a bar, so that several below each other compare at a glance.
class RunRate extends StatelessWidget {
  const RunRate(this.phase, this.most, {super.key, this.usual, this.quiet = false});
  final Json phase;

  /// The rate that fills the whole bar, and what both teams made there.
  final num most;
  final num? usual;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final num rate = phase['rate'];
    return MergeSemantics(
      child: Semantics(
        label:
            '${phase['runs']}/${phase['wickets']}, ${rate.toStringAsFixed(1)} an over${usual == null ? '' : ', both teams ${usual!.toStringAsFixed(1)}'}',
        child: ExcludeSemantics(
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.35,
            child: Row(
              spacing: 12,
              children: [
                SizedBox(
                  width: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35).scale(56),
                  child: Text('${phase['runs']}/${phase['wickets']}', maxLines: 1, softWrap: false, style: big(21, color: Shade.ink)),
                ),
                Expanded(
                  child: _Bar(rate / most, mark: usual == null ? null : usual! / most, color: quiet ? _quietFill : null),
                ),
                SizedBox(
                  width: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35).scale(34),
                  child: Text(rate.toStringAsFixed(1), textAlign: TextAlign.end, style: _name),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A part of a card below a line, with its name and a sign at the end of it.
class CardPart extends StatelessWidget {
  const CardPart(this.title, this.rows, {super.key, this.aside, this.first = false});
  final String title;
  final List<Widget> rows;
  final Widget? aside;
  final bool first;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.only(top: first ? 0 : 14, bottom: 2),
    margin: EdgeInsets.only(top: first ? 0 : 14),
    decoration: first
        ? null
        : BoxDecoration(
            border: Border(top: BorderSide(color: Shade.line, width: 1.5)),
          ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          spacing: 10,
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: bold.copyWith(fontSize: 17, color: Shade.ink)),
              ),
            ),
            ?aside,
          ],
        ),
        ...rows,
      ],
    ),
  );
}

/// How a finished match was won: the result, the phase that decided it, the turning point and the best of both sides.
class Story extends StatelessWidget {
  const Story(this.game, this.found, this.most, {super.key});
  final Game game;
  final Json found;
  final num most;

  static const _why = {'big start': 'Big start', 'wickets': 'Wickets', 'collapse': 'Collapse', 'runs': 'Runs'};

  static String _ordinal(int n) =>
      '$n${switch (n) {
        1 => 'st',
        2 => 'nd',
        3 => 'rd',
        _ => 'th',
      }}';

  /// Its figure, and where the innings stood before and after it.
  static (String, String) turned(Json t) {
    final Json from = t['from'], to = t['to'];
    final int target = t['target'], limit = t['limit'];
    final moved = '${from['runs']}/${from['wickets']} to ${to['runs']}/${to['wickets']}';
    if (t['kind'] == 'stand') return ('${t['runs']} off ${t['balls']}', '${_ordinal(t['wicket'] ?? 1)}-wicket stand, from $moved');
    final figure = t['wickets'] > 0 ? '${t['wickets']} for ${t['runs']}' : count(t['runs'], 'run');
    final over = 'Over ${(t['over'] as int) + 1}';
    if (target == 0) return (figure, '$over, from $moved');
    String need(Json s) => '${target - s['runs']} off ${limit - s['balls']}';
    final end = to['runs'] >= target
        ? 'got there'
        : to['wickets'] < 10 && to['balls'] < limit
        ? null
        : to['runs'] == target - 1
        ? 'tied the scores'
        : to['wickets'] >= 10
        ? 'were all out'
        : 'fell ${count(target - 1 - (to['runs'] as int), 'run')} short';
    return (figure, '$over of the chase. Needed ${need(from)}, ${end == null ? 'then ${need(to)}' : 'and $end'}');
  }

  static String _best(Json b) {
    final bat = b['balls'] > 0 && (b['runs'] >= 15 || b['bowled'] == 0);
    final said = [
      if (bat) '${b['runs']} off ${count(b['balls'], 'ball')}',
      if (b['bowled'] > 0 && (b['wickets'] > 0 || !bat)) '${b['wickets']} for ${b['conceded']} in ${countOvers(b['bowled'])}',
    ].join(' and ');
    return said.isEmpty && b['points'] != null ? count((b['points'] as num).round(), 'point') : said;
  }

  /// What the winner of a chase had left.
  String _spare(Outcome? result, List<Innings> cards) {
    if (result?.winner == null || cards.length != 2 || cards[1].deliveries == 0 || result!.winner != cards[1].batting) return '';
    final left = cards[1].limit - cards[1].balls;
    return left > 0 ? '${count(left, 'ball')} to spare' : 'Off the last ball';
  }

  String _made(Innings c, Innings? first) => [
    if (c.wickets >= 10) 'All out',
    countOvers(c.balls),
    if (first != null && c.target > 0 && c.target != first.runs + 1) 'Duckworth-Lewis target ${c.target} in ${countOvers(c.limit)}',
  ].join(', ');

  Widget _shirt(int side) => ExcludeSemantics(child: Shirt(game.teams[side].jersey, null, size: 36));

  Widget _line(Widget lead, String title, String about, [Widget? end]) => Row(
    spacing: 12,
    children: [
      lead,
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: _name),
            Text(about, style: small),
          ],
        ),
      ),
      ?end,
    ],
  );

  @override
  Widget build(BuildContext context) {
    final Json story = found['story'];
    final cards = game.play?.cards ?? const <Innings>[], result = game.play?.result;
    final main = cards.take(2).toList(), spare = _spare(result, cards);
    final Json? decider = story['decider'], turning = story['turning'];
    final winner = result?.winner;
    final sides = [
      for (final one in _rows(found['innings']).take(2))
        for (final p in _rows(one['phases']))
          if (decider != null && p['phase'] == decider['phase']) (side: one['batting'] as int, phase: p),
    ]..sort((a, b) => (b.side == winner ? 1 : 0) - (a.side == winner ? 1 : 0));
    final Json? gained = turning?['chance'];
    final best = [
      for (final (side, b) in _rows(
        story['best'] == null ? null : [for (final b in story['best'] as List) b ?? <String, dynamic>{}],
      ).indexed)
        if (b.isNotEmpty) (side, b),
    ];
    String percent(num of) => '${(of * 100).round()}%';
    return SandPart(winner == null ? 'How it went' : 'How it was won', [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 6,
        children: [
          Text(result?.text(game) ?? 'The match is over', style: big(20, color: Shade.ink)),
          if (spare.isNotEmpty) Tag(spare, color: Shade.pick, ink: Shade.pickInk),
        ],
      ),
      for (final (i, c) in main.indexed)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: _line(
            _shirt(c.batting),
            game.name(c.batting),
            _made(c, i == 1 ? main[0] : null),
            Text(c.at(c.runs, c.wickets, tight: true), style: big(26, color: Shade.ink)),
          ),
        ),
      if (sides.length == 2)
        CardPart(phaseNames[decider!['phase']], aside: Tag(_why[decider['kind']] ?? 'Runs'), [
          for (final (i, s) in sides.indexed)
            Semantics(
              label: game.name(s.side),
              child: Row(
                spacing: 12,
                children: [
                  _shirt(s.side),
                  Expanded(child: RunRate(s.phase, most, quiet: i == 1)),
                ],
              ),
            ),
          Text('Runs an over', textAlign: TextAlign.end, style: small),
        ]),
      if (turning != null)
        CardPart('Turning point', [
          if (turned(turning) case (final figure, final about))
            _line(
              DecoratedBox(
                decoration: BoxDecoration(color: Shade.pick, borderRadius: BorderRadius.circular(13)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  child: Text(figure, style: big(20, color: Shade.pickInk)),
                ),
              ),
              [
                for (final id in (turning['batters'] as List?) ?? [?turning['bowler']]) context.who(id as String),
              ].join(' and '),
              about,
            ),
          if (gained != null)
            MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 4),
                  Text.rich(
                    TextSpan(
                      text: 'Chance of ${game.name(gained['side'])} to win: ',
                      children: [
                        TextSpan(
                          text: '${percent(gained['before'])} to ${percent(gained['after'])}',
                          style: bold.copyWith(color: Shade.ink, fontSize: 14),
                        ),
                      ],
                    ),
                    style: small,
                  ),
                  _Bar(
                    min(gained['before'] as num, gained['after'] as num).toDouble(),
                    gained: max(gained['before'] as num, gained['after'] as num).toDouble(),
                  ),
                ],
              ),
            ),
        ]),
      if (best.isNotEmpty)
        CardPart('Best players', [for (final (side, b) in best) _line(_shirt(side), context.who(b['player']), _best(b))]),
    ]);
  }
}

/// Each phase of an innings with its runs an over as a bar, and how the side did that [bowled] or batted.
class Phases extends StatelessWidget {
  const Phases(this.innings, this.most, this.plan, {super.key, this.bowled = false});
  final Json? innings;
  final num most;
  final String Function(int plan) plan;
  final bool bowled;

  @override
  Widget build(BuildContext context) {
    final phases = _rows(innings?['phases']), what = bowled ? 'bowling' : 'batting', side = bowled ? 'bowl' : 'bat';
    final Json? six = innings?['afterSix'];
    return SandPart(
      bowled ? 'Bowling' : 'Batting',
      aside: six == null || phases.isEmpty ? null : Text('${six['runs']}/${six['wickets']} after 6 overs'),
      [
        if (phases.isEmpty) Text('No overs to judge.', style: sandText),
        for (final (i, p) in phases.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 3,
              children: [
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          text: phaseNames[p['phase']],
                          children: [TextSpan(text: '  overs ${oversIn((p['overs'] as List).cast())}', style: small)],
                        ),
                        style: bold.copyWith(fontSize: 16, color: Shade.ink),
                      ),
                    ),
                    ?switch (p[what]) {
                      'worked' => const Judged('Strong', good: true),
                      'cost runs' => const Judged('Weak', good: false),
                      'neutral' => const Judged('Even'),
                      _ => null,
                    },
                  ],
                ),
                RunRate(p, most, usual: p['average']),
                if ([
                      if (p['surge'] == true) 'With the Power Surge',
                      if (p['plans'] case final Json plans) _plans(plans[side]),
                      if (p['needed'] case final num n when n < (p['average'] as num)) '${n.toStringAsFixed(1)} an over needed',
                    ]
                    case final said when said.isNotEmpty)
                  Text(said.join('. '), style: small),
              ],
            ),
          ),
        if (phases.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.only(top: 10),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: Shade.line, width: 1.5)),
            ),
            child: Row(
              spacing: 9,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(color: Shade.ink, borderRadius: BorderRadius.circular(2)),
                  child: const SizedBox(width: 3, height: 17),
                ),
                Expanded(child: Text('Runs an over of both teams', style: small)),
              ],
            ),
          ),
      ],
    );
  }

  /// In the order they were used.
  String _plans(Json use) => [for (final n in use['used'] as List) plan(n as int)].join(', then ');
}

/// How the pitch played, two figures in a row.
class PitchTiles extends StatelessWidget {
  const PitchTiles(this.pitch, this.cards, {super.key});
  final Json pitch;
  final List<Innings> cards;

  static String _one(num n) => n.toStringAsFixed(1);
  static String _bounce(num b) => b >= 1.05
      ? 'High'
      : b <= 0.94
      ? 'Low'
      : 'True';

  @override
  Widget build(BuildContext context) {
    final usual = 'Usual on a ${const {'dry': 'crumbling'}[pitch['pitch']] ?? pitch['pitch']} pitch:';
    final Json pace = pitch['pace'], spin = pitch['spin'], bounce = pitch['bounce'];
    (String, String, String) bowled(String label, Json k) => k['balls'] > 0
        ? (label, '${k['wickets']} for ${k['runs']}', k['rate'] == null ? '' : '${_one(k['rate'])} an over in ${countOvers(k['balls'])}')
        : (label, '–', 'None bowled');
    (String, String, String) moved(String label, Json k) =>
        (label, k['moved'] == null ? '–' : '${_one(k['moved'])} cm', k['usualMoved'] == null ? '' : '$usual ${_one(k['usualMoved'])} cm');
    final [num? before, num? after] = pitch['turn'] as List;
    final (value, note) = switch (pitch['change']) {
      'rain' => ('Rain', '${[for (final c in cards.take(2)) oversText(c.limit)].join(' and ')} overs'),
      'dew' => ('Dew', 'A wet ball for the bowlers'),
      'wear' => ('Wear', before != null && after != null ? 'Turn up from ${_one(before)} to ${_one(after)} cm' : 'The ball turned more'),
      'lights' => ('Lights', 'Day, then floodlights'),
      _ => ('Little change', 'No dew, rain or wear to speak of'),
    };
    final tiles = [
      bowled('Pace', pace),
      bowled('Spin', spin),
      moved('Swing and seam', pace),
      moved('Turn', spin),
      ('Bounce', _bounce(bounce['value']), '$usual ${_bounce(bounce['usual']).toLowerCase()}'),
      ('Second innings', value, note),
    ];
    Widget tile((String, String, String) t) => MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.$1, style: small),
          Text(t.$2, style: big(20, color: Shade.ink)),
          Text(t.$3, style: small),
        ],
      ),
    );
    final Json? score = pitch['score'];
    return SandPart('How the pitch played', [
      if (score != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'The first innings made ${(score['value'] as num).round()}; ${(score['usual'] as num).round()} is usual on such a pitch.',
            style: sandText.copyWith(color: Shade.ink),
          ),
        ),
      if (largeText(context))
        for (final t in tiles) Padding(padding: const EdgeInsets.only(bottom: 12), child: tile(t))
      else
        for (var i = 0; i < tiles.length; i += 2)
          Padding(
            padding: EdgeInsets.only(bottom: i + 2 < tiles.length ? 14 : 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 16,
              children: [
                Expanded(child: tile(tiles[i])),
                Expanded(child: tile(tiles[i + 1])),
              ],
            ),
          ),
    ]);
  }
}

/// The two captains facing each other, as the server's [report] counts them. What neither side had takes no row of its own.
class Captaincy extends StatelessWidget {
  const Captaincy(this.game, this.report, {super.key});
  final Game game;
  final Json report;

  static const _led = {
    'right': 'Reviews judged right',
    'wrong': 'Reviews judged wrong',
    'kept': 'Reviews kept',
    'avoided': 'Bad reviews avoided',
    'steadied': 'Balls a teammate was steadied',
    'drops': 'Dropped catches',
    'misfields': 'Misfields',
  };

  @override
  Widget build(BuildContext context) {
    final sent = (report['captains'] as List?) ?? const [];
    final own = [for (var i = 0; i < 2; i++) _rows(sent.elementAtOrNull(i)).firstOrNull];
    if (own.every((c) => c == null)) return const SizedBox.shrink();
    final some = [
      for (final key in _led.keys)
        if (own.any((c) => (c?[key] ?? 0) != 0)) key,
    ];
    final none = [
      for (final MapEntry(:key, :value) in _led.entries)
        if (!some.contains(key)) value.toLowerCase(),
    ];
    Widget captain(int side) {
      final id = game.play?.side(side)['leader'] as String?, end = side == 1;
      final words = Expanded(
        child: Column(
          crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Text(id == null ? '–' : context.who(id), textAlign: end ? TextAlign.end : TextAlign.start, style: _name),
            Text(game.name(side), textAlign: end ? TextAlign.end : TextAlign.start, style: small),
          ],
        ),
      );
      final shirt = ExcludeSemantics(child: Shirt(game.teams[side].jersey, null, size: 36));
      return Expanded(child: Row(spacing: 8, children: end ? [words, shirt] : [shirt, words]));
    }

    return SandPart('Captaincy', [
      Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [captain(0), captain(1)]),
      const SizedBox(height: 6),
      for (final key in some)
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                SizedBox(
                  width: 56,
                  child: Text('${own[0]?[key] ?? '–'}', style: big(20, color: Shade.ink)),
                ),
                Expanded(
                  child: Text(_led[key]!, textAlign: TextAlign.center, style: sandText),
                ),
                SizedBox(
                  width: 56,
                  child: Text(
                    '${own[1]?[key] ?? '–'}',
                    textAlign: TextAlign.end,
                    style: big(20, color: Shade.ink),
                  ),
                ),
              ],
            ),
          ),
        ),
      if (none.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('None on either side: ${none.join(', ')}.', style: small),
        ),
    ]);
  }
}
