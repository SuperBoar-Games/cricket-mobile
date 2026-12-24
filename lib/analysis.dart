/// The analysis of a finished match: how it was won, how the pitch played, the worm, the overs, phases with verdicts and
/// plans, what could have been done better, and who did well against whom. The server sends numbers and codes, the words
/// are made here.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'cup.dart';
import 'game.dart';
import 'ground.dart';
import 'live.dart';
import 'models.dart';
import 'oval.dart';
import 'plan.dart';
import 'report.dart';
import 'scene.dart';
import 'scorecard.dart';
import 'theme.dart';
import 'widgets.dart';

List<Json> _rows(Object? list) => (list as List? ?? const []).cast();

const _red = Tone.dangerFill;
const _during = ['the powerplay', 'the middle overs', 'the death overs'];
const _phases = ['Powerplay', 'Middle overs', 'Death overs'];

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
    String took(Json k) => '${_count(k['wickets'], 'wicket')} for ${k['runs']} in ${oversText(k['balls'])} overs';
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
        final gap = innings
            .where((i) => i['batting'] != side)
            .expand((i) => _rows(i['gaps']))
            .where((g) => g['place'] == b['place'] && g['phase'] == phase)
            .firstOrNull;
        final place = places[b['place']]?.$1.toLowerCase();
        if (gap == null || place == null) return null;
        return '${gap['boundaries']} boundaries (${gap['runs']} runs) went towards $place in ${_during[phase!]}, with nobody out there. '
            'A fielder at $place might have stopped some.';
    }
    return null;
  }
}

class _Won extends StatelessWidget {
  const _Won(this.words, this.story);
  final _Words words;
  final Json story;

  @override
  Widget build(BuildContext context) {
    final said = [?words.decider(story), ?words.turning(story)];
    final best = [
      for (final (side, b) in (story['best'] as List).indexed)
        if (b != null) (side, b as Json),
    ];
    if (said.isEmpty && best.isEmpty) return const SizedBox.shrink();
    return _Part('How it was won', [
      for (final s in said) _Said(s),
      for (final (side, b) in best) Fact(context.who(b['player']), 'best for ${words.game.name(side)}, ${words.figures(b)}'),
    ]);
  }
}

class _Pitch extends StatelessWidget {
  const _Pitch(this.words, this.pitch);
  final _Words words;
  final Json pitch;

  @override
  Widget build(BuildContext context) {
    String percent(num of) => '${(of * 100).round()}%';
    final Json bounce = pitch['bounce'], pace = pitch['pace'], spin = pitch['spin'];
    final rows = [
      if (pitch['score'] case final Json score) ('First innings', '${score['value'].round()}', '${score['usual'].round()}'),
      if (pace['rate'] != null) ('Pace, runs an over', _one(pace['rate']), _one(pace['usualRate'])),
      if (spin['rate'] != null) ('Spin, runs an over', _one(spin['rate']), _one(spin['usualRate'])),
      if (pace['moved'] != null) ('Swing and seam, cm', _one(pace['moved']), _one(pace['usualMoved'])),
      if (spin['moved'] != null) ('Turn, cm', _one(spin['moved']), _one(spin['usualMoved'])),
      ('Bounce', percent(bounce['value']), percent(bounce['usual'])),
    ];
    return _Part('How the pitch played', [
      _Figures(Text('${pitches[pitch['pitch']]!.$1}, ${soils[pitch['soil']]!.$1.toLowerCase()} soil', style: _note), const [
        'Match',
        'Usual',
      ], _note),
      for (final (name, here, usual) in rows)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: _Figures(Text(name, style: bold), [here, usual], big(18)),
        ),
      const SizedBox(height: 10),
      for (final s in words.pitch(pitch)) _Said(s),
      Text('A bounce of 100% is that of an ordinary pitch.', style: _note),
    ]);
  }
}

class _Better extends StatelessWidget {
  const _Better(this.words, this.better);
  final _Words words;
  final List better;

  @override
  Widget build(BuildContext context) => _Part('Could have been done better', [
    for (final (side, list) in better.indexed) ...[
      Padding(
        padding: EdgeInsets.only(top: side == 0 ? 0 : 6, bottom: 4),
        child: Text(words.game.name(side), style: bold),
      ),
      ...switch ([for (final b in _rows(list)) ?words.better(side, b)]) {
        [] => const [_Said('Nothing in the numbers points to a clear change.')],
        final said => said.map(_Said.new),
      },
    ],
  ]);
}

/// Notes beside figures, and the names of columns.
final _note = sandText.copyWith(fontSize: 13, height: 1.3);

class _Part extends StatelessWidget {
  const _Part(this.title, this.children);
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [SandHead(title), ...children]);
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

class Analysis extends StatelessWidget {
  const Analysis(this.game, this.found, {super.key});
  final Game game;
  final Json found;

  static const _colours = [Shade.dark, _red];

  @override
  Widget build(BuildContext context) {
    final innings = [
      for (final one in _rows(found['innings']))
        if (_rows(one['overs']).isNotEmpty) one,
    ];
    if (innings.isEmpty) return const SizedBox.shrink();
    final main = innings.take(2).toList(), words = _Words(game, found, context.who);
    String team(Json one) => game.name(one['batting']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (found['story'] case final Json story) _Won(words, story),
        if (found['pitch'] case final Json pitch) _Pitch(words, pitch),
        _Part('Worm', [
          SizedBox(
            height: 180,
            child: CustomPaint(size: Size.infinite, painter: _Worm(main, _colours, DefaultTextStyle.of(context).style.merge(_note))),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 14, runSpacing: 4, children: [for (final (i, one) in main.indexed) Swatch(_colours[i], team(one))]),
          const SizedBox(height: 4),
          Text('A dot is a wicket.', style: _note),
        ]),
        for (final (i, one) in innings.indexed) ...[
          _Part('${i > 1 ? 'Super Over, ' : ''}${team(one)} by over', [
            SizedBox(
              height: 120,
              child: CustomPaint(size: Size.infinite, painter: _Overs(_rows(one['overs']))),
            ),
            const SizedBox(height: 6),
            Text('Runs in each over. A dot is a wicket.', style: _note),
            for (final s in (_rows(one['stands']).toList()..sort((a, b) => b['runs'] - a['runs'])).take(3))
              Fact('${s['runs']} from ${s['balls']}', (s['batters'] as List).map((id) => context.who(id as String)).join(' and ')),
          ]),
          if (_rows(one['phases']) case final phases when phases.isNotEmpty)
            _Part('${team(one)} by phase', [
              if (one['afterSix'] case final Json six)
                Padding(padding: const EdgeInsets.only(bottom: 10), child: Fact('${six['runs']}/${six['wickets']}', 'after 6 overs')),
              _Figures(Text('Phase', style: _note), const ['Score', 'Rate', 'Both'], _note),
              for (final p in phases) _Phase(p),
              const SizedBox(height: 10),
              Text('Both is the rate of both teams. Bowling is that of ${game.name(1 - (one['batting'] as int))}.', style: _note),
            ]),
        ],
        if (found['better'] case final List better) _Better(words, better),
        _MatchUps(innings),
      ],
    );
  }
}

/// A name and a few figures.
class _Figures extends StatelessWidget {
  const _Figures(this.name, this.figures, this.style);
  final Widget name;
  final List<String> figures;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: name),
      for (final f in figures)
        SizedBox(
          width: 52,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(f, style: style),
          ),
        ),
    ],
  );
}

class _Phase extends StatelessWidget {
  const _Phase(this.phase);
  final Json phase;

  /// Overs count from 0, and a Power Surge leaves holes: "1 to 4, 7 to 8".
  static String _overs(List<int> overs) {
    final runs = <(int, int)>[];
    for (final o in overs) {
      runs.isNotEmpty && runs.last.$2 == o - 1 ? runs.last = (runs.last.$1, o) : runs.add((o, o));
    }
    return '${overs.length == 1 ? 'Over' : 'Overs'} ${runs.map((r) => r.$1 == r.$2 ? '${r.$1 + 1}' : '${r.$1 + 1} to ${r.$2 + 1}').join(', ')}';
  }

  /// In the order they were used.
  static String _plans(Json use, String Function(int) name) {
    final [first, ...others] = [for (final n in use['used'] as List) name(n)];
    return [first, for (final n in others) n.toLowerCase()].join(', then ');
  }

  static Widget? _verdict(String side, Object? verdict) => switch (verdict) {
    'worked' => Judged('$side worked', good: true),
    'cost runs' => Judged('$side cost runs', good: false),
    'neutral' => Judged('$side neutral'),
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    String rate(String what) => (phase[what] as num).toStringAsFixed(1);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          _Figures(Text(phase['surge'] == true ? 'Powerplay and Power Surge' : _phases[phase['phase']], style: bold), [
            '${phase['runs']}/${phase['wickets']}',
            rate('rate'),
            rate('average'),
          ], big(18)),
          Text(
            '${_overs((phase['overs'] as List).cast())}${phase['needed'] == null ? '' : ', ${rate('needed')} an over needed'}',
            style: _note,
          ),
          if (phase['plans'] case final Json plans)
            Text('Bat: ${_plans(plans['bat'], (n) => batting[n])}. Ball: ${_plans(plans['bowl'], _bowled)}.', style: _note),
          Wrap(spacing: 6, runSpacing: 6, children: [?_verdict('Batting', phase['batting']), ?_verdict('Bowling', phase['bowling'])]),
        ],
      ),
    );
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
    return _Part('Batter against bowler', [
      Pick<(int, String)>((at, batter), batters, (chosen) => setState(() => _chosen = chosen)),
      const FigureHead('Bowlers', _columns),
      for (final m in _rows(widget.innings[at]['matchUps']))
        if (m['batter'] == batter)
          FigureLine(m['bowler'], null, [
            for (final what in ['runs', 'balls', 'dots', 'fours', 'sixes', 'outs']) '${m[what]}',
          ], _columns),
    ]);
  }

  static const Columns _columns = [('Runs', 40), ('Balls', 40), ('Dots', 36), ('4s', 26), ('6s', 26), ('Out', 34)];
}

class _Worm extends CustomPainter {
  _Worm(this.innings, this.colours, this.style);
  final List<Json> innings;
  final List<Color> colours;
  final TextStyle style;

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
          ..drawCircle(p, 5, Paint()..color = Shade.sand)
          ..drawCircle(p, 3.5, Paint()..color = colours[i]);
      }
    }
  }

  @override
  bool shouldRepaint(_Worm old) => old.innings != innings || old.style != style;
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
        fill..color = Shade.dark,
      );
      for (var w = 0; w < (o['wickets'] as int); w++) {
        canvas.drawCircle(Offset((i + 0.5) * width, max(4, size.height - height - 7 - w * 8)), 3, fill..color = _red);
      }
    }
  }

  @override
  bool shouldRepaint(_Overs old) => old.overs != overs;
}
