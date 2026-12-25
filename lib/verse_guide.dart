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
          'Each season begins with an auction. Decide before it who stays: their prices come out of your ${shortMoney(w.purse)}, and the rest '
              'buys the others, for a squad of ${w.squadLeast} to ${w.squadMost}. A contract runs for ${w.contract} seasons and begins again '
              'when you keep the player after that. Players retire at ${w.retiresAt}.',
        ),
        (
          'Play the season',
          'You meet each of the other teams once, on grounds that belong to neither side. Players you train and keep are better in the next season.',
        ),
        (
          'Go up or down',
          'The best ${w.up} of a group go up a division and the last ${w.down} go down. Nobody falls out of the last division.',
        ),
        (
          'Win the Champions League',
          'The best ${w.up} of a group in Division 1 can register. It takes ${w.championsLeast} franchises, and more of them play qualifiers first. '
              'It is drawn once everybody who qualified is in, and your squad plays as it is. The best two of each group go on to the quarterfinals, semifinals and the final. To play in it again, qualify again.',
        ),
      ];

  ModeGuide.immortal(World w, {super.key})
    : name = 'Immortal',
      about =
          'Campaigns of your own against computer teams. ${w.regions.length} regions are each ruled by a legendary franchise: '
          'take their crowns, then meet all of them in one last tournament.',
      topics = [
        (
          'Choose a region',
          'Take them in any order, one campaign at a time. Look at its pitch and its clubs first, then choose how well they play, '
              'from ${levels[w.difficulties.first]} to ${levels[w.difficulties.last]}. Their players stay the same.',
        ),
        (
          'Buy for the pitch',
          'Every campaign begins with an empty squad and an auction with ${shortMoney(w.purse)}. A crumbling pitch helps spin bowlers, a green one fast bowlers. '
              'Your squad in Glory stays there.',
        ),
        (
          'Win the crown',
          'You play ${w.regionMatches} matches in the league, and the best four go on to the playoffs. The crown goes to whoever wins the final.',
        ),
        (
          'Come back',
          'Play a region again as often as you like. A second title there counts in your record, but it brings no second crown.',
        ),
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
