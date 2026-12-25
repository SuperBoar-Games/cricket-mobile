/// What a player has done in this game: everything added up or one cup alone, then cup by cup and match by match.
library;

import 'package:material_ui/material_ui.dart';

import 'cup.dart';
import 'fixtures.dart';
import 'models.dart';
import 'players.dart';
import 'scene.dart';
import 'theme.dart';
import 'widgets.dart';

class CareerPage extends StatefulWidget {
  const CareerPage(this.player, {super.key});
  final Player player;

  @override
  State<CareerPage> createState() => _CareerPageState();
}

class _CareerPageState extends State<CareerPage> {
  /// Which cups count together: the friendly ones, or those of a competition.
  String _competition = '';

  /// The cup and the team that are looked at alone. A player can be in one cup for two teams.
  (int, int)? _one;

  static const _competitions = {
    '': 'Gully Cups',
    '?competition=season': 'Season',
    '?competition=glory': 'Glory mode',
    '?competition=immortal': 'Immortal mode',
  };

  Widget _picks([Widget? cup]) {
    final competition = Pick(_competition, _competitions, (c) {
      setState(() {
        _competition = c;
        _one = null;
      });
    });
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: largeText(context)
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [competition, ?cup])
          : Row(
              spacing: 8,
              children: [
                Expanded(child: competition),
                Expanded(child: cup ?? const SizedBox()),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) => ScenePage(
    title: 'Career',
    body: Fetch(
      '/v1/players/${Uri.encodeComponent(widget.player.id)}/career$_competition',
      around: (blank) => Beach(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(children: [PlayerHead(widget.player, brief: true), _picks()]),
            ),
            Expanded(child: blank),
          ],
        ),
      ),
      (context, answer, again) {
        final cups = (answer['cups'] as List).cast<Json>();
        final teams = {for (final t in (answer['teams'] as List).cast<Json>()) t['id']: t};
        String team(int? id) => teams[id]?['name'] ?? '';
        String name(Json c) => cups.where((o) => o['id'] == c['id']).length > 1 ? '${c['name']}, ${team(c['team'])}' : c['name'];
        final one = cups.where((c) => (c['id'], c['team']) == _one).firstOrNull, shown = one == null ? cups : [one];
        final Json f = (one ?? answer)['figures'];
        return SandList('career', refresh: again, [
          PlayerHead(widget.player, brief: true),
          _picks(
            cups.length < 2
                ? null
                : Pick(one == null ? null : _one, {
                    null: 'Every cup',
                    for (final c in cups) (c['id'] as int, c['team'] as int): name(c),
                  }, (c) => setState(() => _one = c)),
          ),
          if (f['matches'] == 0)
            const Nothing('No match yet', null)
          else ...[
            _Board([('Matches', '${f['matches']}'), ('Points', '${f['points']}')]),
            if (f['innings'] > 0) ..._batting(f),
            if (f['bowled'] > 0) ..._bowling(f),
            const SandHead('Fielding'),
            Facts([
              ('Catches', '${f['catches']}'),
              ('Run outs', '${f['directHits'] + f['assistedRunOuts']}'),
              ('Stumpings', '${f['stumpings']}'),
            ]),
            FigureTable(one == null ? 'Cups' : 'The cup', _cups, [for (final c in shown) _cup(context, c, teams[c['team']])]),
            if (shown.length == 1) ..._places(shown.single),
            FigureTable('Match by match', _matches, [
              for (final c in shown)
                for (final m in (c['matches'] as List).cast<Json>()) _match(m, teams[m['rival']]),
            ]),
          ],
        ]);
      },
    ),
  );
}

String _or(String text) => text.isEmpty ? '–' : text;

const Columns _faced = [('Runs', 56), ('Balls', 56), ('Outs', 56)], _bowled = [('Balls', 56), ('Runs', 56), ('Wickets', 62)];
const Columns _cups = [('Matches', 62), ('Points', 52), ('Price', 84)];
const Columns _ranks = [('Figure', 72), ('Place', 52)];
const Columns _matches = [('Batting', 66), ('Bowling', 58), ('Catches', 58), ('Points', 48)];
const _phases = ['Powerplay', 'Middle overs', 'Death overs'];

List<Widget> _batting(Json f) => [
  const SandHead('Batting'),
  Facts([
    ('Innings', '${f['innings']}'),
    ('Runs', '${f['runs']}'),
    ('Average', _or(f['average'])),
    ('Strike rate', _or(f['strikeRate'])),
    ('Highest', '${f['best']}'),
    ('50s / 100s', '${f['fifties']} / ${f['hundreds']}'),
    ('Fours / sixes', '${f['fours']} / ${f['sixes']}'),
    ('Longest six', f['longestSix'] == null ? '–' : '${f['longestSix']['metres']} m'),
    ('Average six', f['longestSix'] == null ? '–' : '${f['averageSix']} m'),
  ]),
  FigureTable('By phase and bowler', _faced, size: 18, above: 16, [
    // The server does not count outs by phase.
    for (final (i, name) in _phases.indexed) FigureRow(name, _faced, ['${f['runsIn'][i]}', '${f['ballsIn'][i]}', '']),
    for (final (name, x) in [('Against pace', f['againstPace']), ('Against spin', f['againstSpin'])])
      FigureRow(name, _faced, ['${x['runs']}', '${x['balls']}', '${x['outs']}']),
  ]),
];

List<Widget> _bowling(Json f) => [
  const SandHead('Bowling'),
  Facts([
    ('Wickets', '${f['wickets']}'),
    ('Economy', _or(f['economy'])),
    ('Average', _or(f['bowlingAverage'])),
    ('Best', _or(f['bestBowling'])),
    ('Overs', '${f['bowled'] ~/ 6}${f['bowled'] % 6 == 0 ? '' : '.${f['bowled'] % 6}'}'),
    ('Dots / maidens', '${f['dotsBowled']} / ${f['maidens']}'),
  ]),
  FigureTable('By phase and batter', _bowled, size: 18, above: 16, [
    for (final (i, name) in _phases.indexed)
      FigureRow(name, _bowled, ['${f['bowledIn'][i]}', '${f['concededIn'][i]}', '${f['wicketsIn'][i]}']),
    for (final (name, x) in [('To left-handers', f['toLeftHanded']), ('To right-handers', f['toRightHanded'])])
      FigureRow(name, _bowled, ['${x['balls']}', '${x['conceded']}', '${x['wickets']}']),
  ]),
];

/// A cup with the team the player was in, and what they won there.
Widget _cup(BuildContext context, Json cup, Json? team) {
  final trophies = (cup['trophies'] as List).cast<Json>();
  final won = [
    if (cup['champion'] == true) 'Champions',
    for (final t in trophies) '${t['title']}${t['joint'] == true ? ', shared' : ''}: ${t['text']}',
  ];
  return FigureRow(
    cup['name'],
    _cups,
    ['${cup['figures']['matches']}', '${cup['figures']['points']}', shortMoney(cup['price'])],
    about: team?['name'] ?? '',
    lines: 3,
    lead: Shirt(team?['jersey'] ?? '', team?['emblem'], size: 40),
    more: won.isEmpty ? null : _Won(won),
    onTap: () => open<void>(context, CupPage(CupLink(cup['id']))),
  );
}

/// The boards the player stands highest on.
List<Widget> _places(Json cup) {
  final all = [...(cup['places'] as List).cast<Json>()]..sort((a, b) => (a['rank'] as int) - (b['rank'] as int));
  return [
    if (all.isNotEmpty)
      FigureTable('Best places', _ranks, [
        for (final p in all.take(6)) FigureRow(p['title'], _ranks, [p['text'], '${p['rank']}'], main: 1),
      ]),
  ];
}

Widget _match(Json m, Json? rival) => FigureRow(
  rival?['name'] ?? '',
  _matches,
  [
    if (m['batted'] == true) '${m['runs']}${m['out'] == true ? '' : '*'} (${m['balls']})' else '',
    if (m['bowled'] > 0) '${m['wickets']}/${m['conceded']}' else '',
    '${m['catches']}',
    '${m['points']}',
  ],
  main: 3,
  lines: 3,
  about: [
    stages[m['stage']] ?? 'Round ${m['round']}',
    switch (m['won']) {
      true => 'won',
      false => 'lost',
      _ => 'no winner',
    },
    if (m['sub'] == true) 'substitute',
  ].join(', '),
  lead: Shirt(rival?['jersey'] ?? '', rival?['emblem'], size: 40),
  more: (m['awards'] as List).isEmpty ? null : _Won([for (final a in m['awards'] as List) ?_awards[a]]),
);

const _awards = {'player': 'Player of the match', 'batter': 'Best batter', 'bowler': 'Best bowler', 'fielder': 'Best fielder'};

class _Won extends StatelessWidget {
  const _Won(this.titles);
  final List<String> titles;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 6,
    children: [
      const Icon(Icons.emoji_events, size: 16),
      Expanded(child: Text(titles.join(', '), style: bold.copyWith(fontSize: 13))),
    ],
  );
}

/// The board of the ground with the figures that every player has.
class _Board extends StatelessWidget {
  const _Board(this.facts);
  final List<(String, String)> facts;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Night(
      child: Row(
        spacing: 8,
        children: [
          for (final (name, value) in facts)
            Expanded(
              child: MergeSemantics(
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(value, style: big(36, color: Shade.gold)),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(name, style: seaText),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
