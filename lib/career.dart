/// What a player has done in this game: everything added up, then cup by cup with every match.
library;

import 'package:material_ui/material_ui.dart';

import 'cup.dart';
import 'fixtures.dart';
import 'models.dart';
import 'pages.dart';
import 'players.dart';
import 'scene.dart';
import 'theme.dart';
import 'widgets.dart';

class CareerPage extends StatelessWidget {
  const CareerPage(this.player, {super.key});
  final Player player;

  static String _or(String text) => text.isEmpty ? '–' : text;

  @override
  Widget build(BuildContext context) => ScenePage(
    title: 'Career',
    body: Fetch('/v1/players/${Uri.encodeComponent(player.id)}/career', around: (blank) => Beach(child: blank), (context, answer, again) {
      final Json f = answer['figures'];
      final cups = (answer['cups'] as List).cast<Json>();
      final teams = {for (final t in (answer['teams'] as List).cast<Json>()) t['id']: t};
      final parts = <Widget>[
        PlayerHead(player, brief: true),
        if (f['matches'] == 0)
          const Nothing('No match yet', null)
        else ...[
          _Board([('Matches', '${f['matches']}'), ('Points', '${f['points']}'), ('Catches', '${f['catches'] + f['keeping']}')]),
          if (f['innings'] > 0) ...[
            const SandHead('Batting'),
            Facts([
              ('Runs', '${f['runs']}'),
              ('Average', _or(f['average'])),
              ('Strike rate', _or(f['strikeRate'])),
              ('Highest', '${f['best']}'),
              ('50s / 100s', '${f['fifties']} / ${f['hundreds']}'),
              ('Sixes', '${f['sixes']}'),
              if (f['longestSix'] case final Json six?) ...[
                ('Longest six', '${six['metres']} m'),
                ('Average six', '${f['averageSix']} m'),
                ('Fours', '${f['fours']}'),
              ],
            ]),
          ],
          if (f['bowled'] > 0) ...[
            const SandHead('Bowling'),
            Facts([
              ('Wickets', '${f['wickets']}'),
              ('Economy', _or(f['economy'])),
              ('Average', _or(f['bowlingAverage'])),
              ('Best', _or(f['bestBowling'])),
              ('Overs', '${f['bowled'] ~/ 6}${f['bowled'] % 6 == 0 ? '' : '.${f['bowled'] % 6}'}'),
              ('Dot balls', '${f['dotsBowled']}'),
            ]),
          ],
          SandHead(cups.length == 1 ? 'The cup' : 'Cup by cup'),
          for (final c in cups) _Cup(c, teams),
        ],
      ];
      return SandList('career', parts, refresh: again);
    }),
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

/// A cup with the shirt of the team the player was in, and the matches below.
class _Cup extends StatelessWidget {
  const _Cup(this.cup, this.teams);
  final Json cup;
  final Map<dynamic, Json> teams;

  static const _awards = {'player': 'player of the match', 'batter': 'best batter', 'bowler': 'best bowler', 'fielder': 'best fielder'};

  @override
  Widget build(BuildContext context) {
    final team = teams[cup['team']], matches = (cup['matches'] as List).cast<Json>(), trophies = (cup['trophies'] as List).cast<Json>();
    final won = [if (cup['champion'] == true) 'Champions', for (final t in trophies) t['title'] as String];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SandRow(
          cup['name'],
          about: '${team?['name'] ?? ''}, bought for ${shortMoney(cup['price'])}',
          more: won.isEmpty
              ? null
              : Row(
                  spacing: 6,
                  children: [
                    const Icon(Icons.emoji_events, size: 18),
                    Expanded(child: Text(won.join(', '), style: bold)),
                  ],
                ),
          lead: Shirt(team?['jersey'] ?? '', team?['emblem'], size: 56),
          onTap: () => open<void>(context, CupPage(CupLink(cup['id']))),
        ),
        for (final m in matches)
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: SandRow(
              teams[m['rival']]?['name'] ?? '',
              about: [
                stages[m['stage']] ?? 'Round ${m['round']}',
                switch (m['won']) {
                  true => 'won',
                  false => 'lost',
                  _ => 'no winner',
                },
                for (final a in m['awards'] as List) ?_awards[a],
              ].join(', '),
              end: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (m['batted'] == true) Text('${m['runs']}${m['out'] == true ? '' : '*'} (${m['balls']})', style: big(20)),
                  if (m['bowled'] > 0) Text('${m['wickets']}/${m['conceded']}', style: big(20)),
                  if (m['batted'] != true && m['bowled'] == 0) Text(count(m['points'], 'point'), style: sandText),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
