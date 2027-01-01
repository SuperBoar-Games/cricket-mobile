/// The analysis of a finished match: how it was won, how the pitch played, the worm, the overs, phases with verdicts and
/// plans, what could have been done better, and who did well against whom. The server sends numbers and codes, the words
/// are made here.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'game.dart';
import 'live.dart';
import 'match_room.dart';
import 'models.dart';
import 'oval.dart';
import 'plan.dart';
import 'scene.dart';
import 'sections.dart';
import 'scorecard.dart';
import 'story.dart';
import 'theme.dart';
import 'versus.dart' show PhaseBars;
import 'widgets.dart';

List<Json> _rows(Object? list) => (list as List? ?? const []).cast();

Color get _red => Shade.night ? const Color(0xffe0606b) : Tone.dangerFill;
const _during = ['the powerplay', 'the middle overs', 'the death overs'];

/// A bowling plan in a sentence, where "Their own" would belong to nobody.
String _bowled(int plan) => plan == 255 ? 'Each bowler’s own' : bowling[plan]!.$1;

String _count(num n, String word) => '$n $word${n == 1 ? '' : 's'}';
String _one(Object? n) => (n as num).toStringAsFixed(1);
String _figure(Json of) => '${of['runs']}/${of['wickets']}';

/// The codes of the server as sentences.
class _Words {
  _Words(this.game, this.found, this.who) : innings = _rows(found['innings']).take(2).toList();
  final Game game;
  final Json found;
  final List<Json> innings;
  final String Function(String id) who;

  Json? _phase(int batting, Object? phase) {
    final one = innings.where((i) => i['batting'] == batting).firstOrNull;
    return _rows(one?['phases']).where((p) => p['phase'] == phase).firstOrNull;
  }

  String? decider(Json story) {
    final Json? d = story['decider'];
    final int? side = story['result']['winner'];
    if (d == null || side == null) return null;
    final won = _phase(side, d['phase']), lost = _phase(1 - side, d['phase']);
    if (won == null || lost == null) return null;
    final winners = game.name(side), losers = game.name(1 - side);
    String at(Json p) => '${_figure(p)} at ${_one(p['rate'])} an over';
    String fell(Json p) => '${_count(p['wickets'], 'wicket')} for ${p['runs']}';
    return switch (d['kind']) {
      'big start' => '$winners won it with a big powerplay: ${at(won)}, against ${at(lost)} for $losers.',
      'collapse' => '$losers collapsed at the death and lost ${fell(lost)}, while $winners made ${at(won)}.',
      'wickets' => 'The middle overs decided it: $losers lost ${fell(lost)}, $winners ${fell(won)}.',
      _ => '${_during[d['phase']].replaceFirst('t', 'T')} decided it: $winners made ${at(won)}, $losers ${at(lost)}.',
    };
  }

  String? turning(Json story) {
    final Json? t = story['turning'];
    if (t == null) return null;
    final team = game.name(innings[t['innings']]['batting']);
    final Json from = t['from'], to = t['to'], chance = t['chance'];
    final int target = t['target'], limit = t['limit'];
    String needing(Json s) => '${target - s['runs']} off ${limit - s['balls']}';
    String percent(String when) => '${((chance[when] as num) * 100).round()}%';
    final String what;
    if (t['kind'] == 'stand') {
      what =
          'The turning point was the stand of ${t['runs']} off ${_count(t['balls'], 'ball')} between '
          '${(t['batters'] as List).map((id) => who(id as String)).join(' and ')} for $team, from ${_figure(from)} to ${_figure(to)}.';
    } else {
      final runs = _count(t['runs'], 'run'), over = t['over'] + 1;
      final took = t['wickets'] == 0 ? runs : '${_count(t['wickets'], 'wicket')} for $runs';
      final end = to['runs'] >= target
          ? 'got there'
          : to['wickets'] >= 10
          ? 'were all out'
          : to['balls'] >= limit
          ? 'ran out of balls'
          : null;
      what = target == 0
          ? 'The turning point was over $over for $team, bowled by ${who(t['bowler'])}: $took, from ${_figure(from)} to ${_figure(to)}.'
          : '${end != null && over * 6 >= limit ? 'It came down to the last over' : 'The turning point was over $over of the chase'}, '
                'bowled by ${who(t['bowler'])}: $took. '
                '${end == null ? '$team went from needing ${needing(from)} to ${needing(to)}.' : '$team needed ${needing(from)} and $end.'}';
    }
    return '$what By an estimate, the chance of ${game.name(chance['side'])} to win went from ${percent('before')} to ${percent('after')}.';
  }

  String figures(Json best) {
    final bat = best['balls'] > 0 && (best['runs'] >= 15 || best['bowled'] == 0);
    return [
      if (bat) '${best['runs']} off ${_count(best['balls'], 'ball')}',
      if (best['bowled'] > 0 && (best['wickets'] > 0 || !bat)) '${best['wickets']} for ${best['conceded']} in ${oversText(best['bowled'])}',
    ].join(' and ');
  }

  List<String> pitch(Json pitch) {
    final Json pace = pitch['pace'], spin = pitch['spin'];
    final [before, after] = pitch['turn'] as List;
    String took(Json k) => '${_count(k['wickets'], 'wicket')} for ${k['runs']} in ${countOvers(k['balls'])}';
    return [
      [
        if (pace['balls'] > 0) 'Pace took ${took(pace)}',
        if (spin['balls'] > 0) 'spin ${pace['balls'] > 0 ? '' : 'took '}${took(spin)}',
      ].join(', '),
      switch (pitch['change']) {
        'rain' => 'Rain cut the match short',
        'dew' => 'Dew came down in the second innings and wet the ball for the bowlers',
        'wear' when before != null && after != null =>
          'The pitch wore: the ball turned ${_one(before)} cm in the first innings and ${_one(after)} cm in the second',
        'wear' => 'The pitch wore, and the ball turned more in the second innings',
        'lights' => 'The lights came on for the second innings',
        _ => 'Little changed between the innings',
      },
    ].where((s) => s.isNotEmpty).map((s) => '${s[0].toUpperCase()}${s.substring(1)}.').toList();
  }

  String? better(int side, Json b) {
    final int? phase = b['phase'], plan = b['plan'], instead = b['try'];
    // What it might have been worth, or nothing where it rounds to nothing.
    String saved(num? runs) => runs == null || runs.round() < 1 ? '' : ' might have saved about ${_count(runs.round(), 'run')}';
    switch (b['kind']) {
      case 'pace or spin' || 'bowler' || 'death bowler':
        String name(String id) => b['kind'] == 'pace or spin' ? id : who(id);
        final more = '${_count(b['overs'], 'more over').replaceFirst('1 more', 'One more')} of ${name(b['bowl'])}${saved(b['runs'])}.';
        final went =
            '${name(b['bowl'])} went at ${_one(b['rate'])} an over, '
            '${name(b['insteadOf'])} at ${_one(b['insteadRate'])}${b['kind'] == 'death bowler' ? ' at the death' : ''}. $more';
        return '${went[0].toUpperCase()}${went.substring(1)}';
      case 'bowling plan':
        final line = _phase(1 - side, phase), save = saved(b['tryRuns']);
        if (line == null) return null;
        return '${_bowled(plan!)} in ${_during[phase!]} went for ${_one(line['rate'])} an over, against ${_one(line['average'])} for both teams.'
            '${save.isEmpty ? '' : ' ${_bowled(instead!)}$save.'}';
      case 'batting plan':
        final line = _phase(side, phase);
        if (line == null) return null;
        return instead! < plan!
            ? '${batting[plan]} in ${_during[phase!]} lost ${_count(line['wickets'], 'wicket')} for ${line['runs']}. '
                  '${batting[instead]} might have kept more wickets.'
            : '${batting[plan]} in ${_during[phase!]} made ${_figure(line)}, ${_one(line['rate'])} an over against ${_one(line['average'])} '
                  'for both teams. ${batting[instead]} might have brought more runs.';
      case 'fielder':
        final place = places[b['place']]?.$1.toLowerCase();
        final runs = b['runs'];
        if (place == null || phase == null || runs is! num || runs.round() < 1) return null;
        return 'Posting a fielder at $place in ${_during[phase]} could have saved about ${_count(runs.round(), 'run')}.';
    }
    return null;
  }
}

/// How a finished match was won, on its page in the cup: both totals with the turning point, what was said of it, and the
/// phases. The rest of the analysis is with the scorecard.
class HowWon extends StatelessWidget {
  const HowWon(this.game, this.found, {super.key, this.named});
  final Game game;
  final Json found;

  /// Where the page says elsewhere how it was won.
  final String? named;

  static const title = 'How it was won', went = 'How it went';

  @override
  Widget build(BuildContext context) {
    final words = _Words(game, found, context.who);
    final innings = [
      for (final one in words.innings)
        if (_rows(one['overs']).isNotEmpty) one,
    ];
    if (innings.isEmpty) return const SizedBox.shrink();
    final Json? story = found['story'];
    final said = story == null ? const <String>[] : [?words.decider(story), ?words.turning(story)];
    final turned = story?['turning'] != null;
    return SandPart(named ?? (story?['result']?['winner'] == null ? went : title), [
      _WormChart(innings, turning: story?['turning'], height: 160),
      const SizedBox(height: 6),
      Wrap(
        spacing: 14,
        runSpacing: 4,
        children: [
          for (final (i, one) in innings.indexed) Swatch(Analysis._colours[i], game.name(one['batting'])),
          if (turned) const Swatch(Shade.gold, 'Turning point'),
        ],
      ),
      for (final text in said) ...[const SizedBox(height: 10), Text(text, style: sandText)],
      const SizedBox(height: 14),
      PhaseBars(game, innings, Analysis._colours),
    ]);
  }
}

/// How a match being played went so far, below its scorecard: both totals over by over, and the partnerships of one innings.
/// Read again after each over.
class SoFar extends StatefulWidget {
  const SoFar(this.room, this.innings, {super.key});
  final MatchRoom room;
  final int innings;

  @override
  State<SoFar> createState() => _SoFarState();
}

class _SoFarState extends State<SoFar> with AutomaticKeepAliveClientMixin {
  late Json? _found = widget.room.had('analysis');
  bool _lost = false;
  String? _asOf;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(SoFar old) {
    super.didUpdateWidget(old);
    _read();
  }

  Future<void> _read() async {
    final play = widget.room.game.play!;
    if (!play.cards.any((c) => c.balls > 0)) return;
    final asOf = '${play.cards.length} ${play.now.over}';
    if (asOf == _asOf) return;
    final again = _asOf != null;
    _asOf = asOf;
    Json? found;
    try {
      found = await widget.room.read('analysis', again: again);
    } on Exception catch (_) {}
    if (!mounted || asOf != _asOf) return;
    setState(() {
      _found = found ?? _found;
      _lost = found == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final found = _found;
    if (found == null) {
      return _lost
          ? const Padding(padding: EdgeInsets.only(top: 20), child: Notice('The course of the match could not be loaded.', warn: true))
          : const SizedBox.shrink();
    }
    final innings = _rows(found['innings']), main = innings.take(2).where((i) => _rows(i['overs']).isNotEmpty).toList();
    final one = innings.elementAtOrNull(widget.innings);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (main.isNotEmpty) _wormPart(widget.room.game, main),
        if (one != null && _rows(one['stands']).isNotEmpty) SandPart('Partnerships', [Partnerships(one)]),
      ],
    );
  }
}

Widget _wormPart(Game game, List<Json> innings) => _Part('Worm', [
  _WormChart(innings, height: 180),
  const SizedBox(height: 8),
  Wrap(
    spacing: 14,
    runSpacing: 4,
    children: [for (final (i, one) in innings.indexed) Swatch(Analysis._colours[i], game.name(one['batting']))],
  ),
  const SizedBox(height: 4),
  Text('A dot is a wicket.', style: _note),
]);

/// The partnerships of an innings as bars, each divided into what its two batters and the extras made, with the total at which
/// it ended.
class Partnerships extends StatelessWidget {
  const Partnerships(this.innings, {super.key, this.best});
  final Json innings;

  /// Only so many, those with the most runs first.
  final int? best;

  static List<Color> get _colours => [Shade.ink, Shade.night ? const Color(0xff4fa9bf) : const Color(0xff1f7389), const Color(0xffa8957b)];

  @override
  Widget build(BuildContext context) {
    final all = _rows(innings['stands']), falls = _rows(innings['falls']);
    final stands = best == null ? all : (all.toList()..sort((a, b) => b['runs'] - a['runs'])).take(best!);
    final most = stands.fold(1, (n, s) => max(n, s['runs'] as int));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [for (final s in stands) _stand(context, s, falls, most)],
    );
  }

  Widget _stand(BuildContext context, Json stand, List<Json> falls, int most) {
    final int runs = stand['runs'], wicket = stand['wicket'];
    final made = [for (final n in stand['batterRuns'] as List) n as int];
    final parts = [...made, max(0, runs - made.fold<int>(0, (a, b) => a + b))];
    final fall = falls.where((f) => f['wicket'] == wicket).firstOrNull;
    final soft = sandText.copyWith(height: 1.25);
    return MergeSemantics(
      child: Column(
        spacing: 3,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 12,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 14,
                  children: [
                    for (final (i, id) in (stand['batters'] as List).indexed)
                      Text.rich(
                        TextSpan(
                          text: context.who(id),
                          children: [TextSpan(text: ' ${made.elementAtOrNull(i) ?? 0}', style: soft)],
                        ),
                        style: bold.copyWith(height: 1.25, color: Shade.ink),
                      ),
                  ],
                ),
              ),
              Text.rich(
                TextSpan(
                  text: '$runs',
                  children: [TextSpan(text: ' (${stand['balls']})', style: soft)],
                ),
                style: big(19, color: Shade.ink),
              ),
            ],
          ),
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: ExcludeSemantics(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: max(0.015, runs / most),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: SizedBox(
                          height: 12,
                          child: runs == 0
                              ? ColoredBox(color: Shade.ink)
                              : Row(
                                  spacing: 2,
                                  children: [
                                    for (final (i, n) in parts.indexed)
                                      if (n > 0)
                                        Expanded(
                                          flex: n,
                                          child: ColoredBox(color: _colours[min(i, 2)], child: const SizedBox.expand()),
                                        ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Text(fall == null ? 'not out' : '${fall['score']}/$wicket', style: soft),
            ],
          ),
        ],
      ),
    );
  }
}

class _WormChart extends StatelessWidget {
  const _WormChart(this.innings, {this.turning, required this.height});
  final List<Json> innings;
  final Json? turning;
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'The total of both teams, over by over',
    child: SizedBox(
      height: height,
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _Worm(innings, Analysis._colours, DefaultTextStyle.of(context).style.merge(_note), turning),
        ),
      ),
    ),
  );
}

/// Notes beside figures, and the names of columns.
TextStyle get _note => sandText.copyWith(fontSize: 13, height: 1.3);

class _Part extends StatelessWidget {
  const _Part(this.title, this.children);
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [SandHead(title), SandCard(children)]);
}

class _Said extends StatelessWidget {
  const _Said(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: sandText),
  );
}

class Analysis extends StatefulWidget {
  const Analysis(this.game, this.found, {super.key});
  final Game game;
  final Json found;

  static List<Color> get _colours => [Shade.ink, _red];

  @override
  State<Analysis> createState() => _AnalysisState();
}

class _AnalysisState extends State<Analysis> {
  late int _side = widget.game.own ?? 0;

  @override
  Widget build(BuildContext context) {
    final game = widget.game, found = widget.found;
    final innings = [
      for (final one in _rows(found['innings']))
        if (_rows(one['overs']).isNotEmpty) one,
    ];
    if (innings.isEmpty) return const SizedBox.shrink();
    final main = innings.take(2).toList(), words = _Words(game, found, context.who);
    // One scale for every bar, so that all of them compare.
    final most = main.expand((i) => _rows(i['phases'])).fold<num>(1, (n, p) => max(n, max(p['rate'] as num, p['average'] as num)));
    final better = found['better'] as List?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (found['story'] != null) Story(game, found, most),
        _wormPart(game, main),
        if (found['pitch'] case final Json pitch) PitchTiles(pitch, game.play?.cards ?? const []),
        Padding(
          padding: const EdgeInsets.only(top: 22),
          child: Segments([for (final t in game.teams) t.name], {_side}, (i) => setState(() => _side = i)),
        ),
        ..._team(words, main, most, better),
        _MatchUps(innings),
      ],
    );
  }

  /// The same parts for each team.
  List<Widget> _team(_Words words, List<Json> main, num most, List? better) {
    final batted = main.where((i) => i['batting'] == _side).firstOrNull, bowled = main.where((i) => i['batting'] != _side).firstOrNull;
    final said = better == null ? null : [for (final b in _rows(better.elementAtOrNull(_side))) ?words.better(_side, b)];
    return [
      _Part('Over by over', [
        if (batted == null)
          Text('They did not bat.', style: sandText)
        else ...[
          SizedBox(
            height: 120,
            child: CustomPaint(size: Size.infinite, painter: _Overs(_rows(batted['overs']))),
          ),
          const SizedBox(height: 6),
          Text('Runs in each over. A dot is a wicket.', style: _note),
        ],
      ]),
      if (batted != null && _rows(batted['stands']).isNotEmpty) _Part('Best partnerships', [Partnerships(batted, best: 3)]),
      Phases(batted, most, (n) => batting[n]),
      Phases(bowled, most, _bowled, bowled: true),
      if (bowled != null) _BowlingField(bowled),
      if (said != null)
        _Part('Could have been done better', [
          if (said.isEmpty) const _Said('Nothing in the numbers points to a clear change.'),
          for (final s in said) _Said(s),
        ]),
    ];
  }
}

class _BowlingField extends StatelessWidget {
  const _BowlingField(this.innings);
  final Json innings;

  @override
  Widget build(BuildContext context) {
    final death = _rows(innings['phases']).where((p) => p['phase'] == 2).expand((p) => _rows(p['bowlers']));
    final best = innings['bestBowler'], gaps = _rows(innings['gaps']);
    if (death.isEmpty && best == null && gaps.isEmpty) return const SizedBox.shrink();
    Widget spell(Json row) {
      final s = Bowled(row);
      return SandRow(
        context.who(s.player),
        about: [countOvers(s.balls), if (s.balls > 0) '${_one(s.runs * 6 / s.balls)} runs per over'].join(' · '),
        end: Text('${s.wickets}/${s.runs}', style: big(20, color: Shade.ink)),
        last: true,
      );
    }

    return SandPart('Bowlers and field', [
      if (death.isNotEmpty) CardPart('Death overs', [...death.map(spell)], first: true),
      if (best is Json) CardPart('Best bowler', [spell(best)], first: death.isEmpty),
      if (gaps.isNotEmpty)
        CardPart('Field gaps', first: death.isEmpty && best is! Json, [
          for (final g in gaps)
            SandRow(
              '${phaseNames[g['phase']]} · ${places[g['place']]?.$1.toLowerCase() ?? g['place']}',
              about: "${g['boundaries']} ${g['boundaries'] == 1 ? 'boundary' : 'boundaries'} for ${_count(g['runs'], 'run')}",
              last: true,
            ),
        ]),
    ]);
  }
}

/// One batter against each bowler they faced.
class _MatchUps extends StatefulWidget {
  const _MatchUps(this.innings);
  final List<Json> innings;

  @override
  State<_MatchUps> createState() => _MatchUpsState();
}

class _MatchUpsState extends State<_MatchUps> {
  (int, String)? _chosen;

  @override
  Widget build(BuildContext context) {
    final batters = {
      for (final (i, one) in widget.innings.indexed)
        for (final m in _rows(one['matchUps'])) (i, m['batter'] as String): '${context.who(m['batter'])}${i > 1 ? ', Super Over' : ''}',
    };
    if (batters.isEmpty) return const SizedBox.shrink();
    final (at, batter) = _chosen ?? batters.keys.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SandHead('Batter against bowler'),
        Pick<(int, String)>((at, batter), batters, (chosen) => setState(() => _chosen = chosen)),
        FigureTable('Bowlers', _columns, [
          for (final m in _rows(widget.innings[at]['matchUps']))
            if (m['batter'] == batter)
              FigureLine(m['bowler'], null, [
                for (final what in ['runs', 'balls', 'dots', 'fours', 'sixes', 'outs']) '${m[what]}',
              ], _columns),
        ]),
      ],
    );
  }

  static const Columns _columns = [('Runs', 40), ('Balls', 40), ('Dots', 36), ('4s', 26), ('6s', 26), ('Out', 34)];
}

class _Worm extends CustomPainter {
  _Worm(this.innings, this.colours, this.style, this.turning);
  final List<Json> innings;
  final List<Color> colours;
  final TextStyle style;

  /// The stretch of one innings that is marked.
  final Json? turning;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 30.0, bottom = 18.0;
    final overs = [for (final one in innings) _rows(one['overs'])];
    final balls = overs.fold(120, (m, o) => max(m, o.last['balls'] as int));
    final most = (overs.fold(50, (m, o) => max(m, o.last['score'] as int)) / 50).ceil() * 50;
    Offset at(int ball, int score) =>
        Offset(left + (size.width - left - 6) * ball / balls, 8 + (size.height - bottom - 8) * (1 - score / most));
    void say(String text, Offset Function(Size) place) {
      final words = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      words
        ..paint(canvas, place(words.size))
        ..dispose();
    }

    final grid = Paint()..color = Shade.line;
    for (var score = 0; score <= most; score += most > 200 ? 100 : 50) {
      final y = at(0, score).dy;
      canvas.drawLine(Offset(left, y), Offset(size.width, y), grid);
      say('$score', (s) => Offset(left - 6 - s.width, y - s.height / 2));
    }
    for (var over = 5; over * 6 <= balls; over += 5) {
      say('$over', (s) => Offset(at(over * 6, 0).dx - s.width / 2, size.height - s.height));
    }
    for (final (i, one) in innings.indexed) {
      final falls = [for (final f in _rows(one['falls'])) at((f['over'] as int) * 6 + (f['ball'] as int), f['score'])];
      final points = [for (final o in overs[i]) at(o['balls'], o['score']), ...falls]
        ..sort((a, b) => a.dx == b.dx ? b.dy.compareTo(a.dy) : a.dx.compareTo(b.dx));
      final line = Path()..moveTo(at(0, 0).dx, at(0, 0).dy);
      for (final p in points) {
        line.lineTo(p.dx, p.dy);
      }
      if (turning case final Json t when t['innings'] == i) {
        final from = at(t['from']['balls'], 0).dx - 0.1, to = at(t['to']['balls'], 0).dx + 0.1;
        final part = [at(t['from']['balls'], t['from']['runs']), ...points.where((p) => p.dx > from && p.dx < to)];
        for (final (wide, color) in [(17.0, Shade.dark2), (14.0, Shade.gold)]) {
          canvas.drawPath(
            Path()..addPolygon(part, false),
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = wide
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
      }
      canvas.drawPath(
        line,
        Paint()
          ..color = colours[i]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round,
      );
      for (final p in falls) {
        canvas
          ..drawCircle(p, 5, Paint()..color = SandCard.ground.color!)
          ..drawCircle(p, 3.5, Paint()..color = colours[i]);
      }
    }
  }

  @override
  bool shouldRepaint(_Worm old) => old.innings != innings || old.style != style || old.turning != turning;
}

class _Overs extends CustomPainter {
  _Overs(this.overs);
  final List<Json> overs;

  @override
  void paint(Canvas canvas, Size size) {
    final most = overs.fold(12, (m, o) => max(m, o['runs'] as int)), slots = max(20, overs.length), width = size.width / slots;
    final fill = Paint();
    for (final (i, o) in overs.indexed) {
      final height = (size.height - 14) * (o['runs'] as int) / most;
      final bar = Rect.fromLTWH(i * width + 1.5, size.height - height, width - 3, height);
      canvas.drawRRect(
        RRect.fromRectAndCorners(bar, topLeft: const Radius.circular(3), topRight: const Radius.circular(3)),
        fill..color = Shade.ink,
      );
      for (var w = 0; w < (o['wickets'] as int); w++) {
        canvas.drawCircle(Offset((i + 0.5) * width, max(4, size.height - height - 7 - w * 8)), 3, fill..color = _red);
      }
    }
  }

  @override
  bool shouldRepaint(_Overs old) => old.overs != overs;
}
