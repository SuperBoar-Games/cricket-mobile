/// How Glory and Immortal work, to read before and after creating a franchise. The numbers are those of the server's world.
library;

import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'scene.dart';
import 'theme.dart';

/// On the sand: a row that opens what one of the two is about.
class ModeGuide extends StatelessWidget {
  ModeGuide.glory(World w, {super.key})
    : name = 'Glory',
      about =
          'A career against other managers, season after season. You climb from ${w.divisions.last} to ${w.divisions.first}, '
          'through ${w.divisions.length} divisions, and then play for the Champions League.',
      topics = [
        (
          'Enter a season',
          'Teams play in groups of ${w.groupSize}. Wait until enough managers are there, and it starts by itself, '
              'or start at once with computer teams in the free places.',
        ),
        (
          'Build a squad that lasts',
          'Start with 15 academy players. Match receipts fund recruitment from limited batches during the season. Your franchise keeps its '
              'players and training across divisions. Players retire at ${w.retiresAt}.',
        ),
        ('Play the season', 'Play each opponent home and away. Fixtures run daily, including when you are offline.'),
        ('Earn promotion', 'The top four go up one division. Everyone else stays.'),
        (
          'Win the Champions League',
          'The best ${w.up} of a group in Division 1 can register. It takes ${w.championsLeast} franchises, and more of them play qualifiers first. '
              'It is drawn once everybody who qualified is in, and your squad plays as it is. The best two of each group go on to the quarterfinals, semifinals and the final. To play in it again, qualify again.',
        ),
      ];

  ModeGuide.immortal(World w, {super.key})
    : name = 'Immortal',
      about =
          'Visit any of the ${w.regions.length} regions and register for its weekly championship. Win all the crowns to qualify for '
          'Immortality.',
      topics = [
        (
          'Choose a region',
          'Read about the region, the Immortal franchise and its five retained players. You can register in several regions, and each one '
              'publishes its own deadline and recruitment time.',
        ),
        (
          'Buy for the pitch',
          'Each edition uses a shared auction or snake draft. The auction starts with a ${shortMoney(w.purse)} purse. A crumbling pitch helps '
              'spin bowlers, and a green one helps pace.',
        ),
        (
          'Win the crown',
          'You play ${w.regionMatches} matches in the league, and the best four go on to the playoffs. The crown goes to whoever wins the final.',
        ),
        ('Come back', 'Register again for the next edition. A reigning champion can confirm their place and retain up to five players.'),
        (
          'Win Immortality',
          'With all ${w.regions.length} crowns you enter the last tournament: a new auction, ${w.lastMatches} matches against the legendary franchises, '
              'and the playoffs.',
        ),
      ];

  final String name, about;
  final List<(String, String)> topics;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: RowCard([
      SandMore('How $name works', [
        Text(about, style: sandText.copyWith(fontSize: 15)),
        const SizedBox(height: 14),
        for (final (title, text) in topics) Topic(title, text),
      ], last: true),
    ]),
  );
}

/// One thing explained under its name.
class Topic extends StatelessWidget {
  const Topic(this.title, this.text, {super.key});
  final String title, text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 2,
      children: [
        Text(title, style: bold.copyWith(fontSize: 16)),
        Text(text, style: sandText.copyWith(fontSize: 15)),
      ],
    ),
  );
}
