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
          'Start with 15 players in Division ${w.divisions.length}. Build your club and climb to Division 1 to qualify for the Champions League.',
      topics = [
        (
          'Join a division',
          'Play in a group of ${w.groupSize}. Wait for other managers or start now with computer clubs filling the open places.',
        ),
        (
          'Recruit and develop',
          'Play your first match to unlock bidding. Sign players in the Market and develop your squad through training and the academy. '
              'Players retire at ${w.retiresAt}.',
        ),
        (
          'Set up for match day',
          'Prepare your XI and tactics in the match preview. Fixtures run home and away, two rounds a day, even when you’re offline.',
        ),
        ('Move up a division', 'Finish in the top ${w.up} to go up. The bottom two drop a division where there’s a division below.'),
        (
          'Compete for the Champions League',
          'Finish in the top ${w.up} in Division 1 to register. At least ${w.championsLeast} clubs enter. The top two in each group reach the '
              'quarterfinals, followed by the semifinals and final.',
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

  static const _gloryIcons = [Icons.groups_outlined, Icons.gavel, Icons.sports_cricket, Icons.flag_outlined, Icons.emoji_events_outlined];

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: name == 'Glory'
        ? SandPart('How Glory works', [
            Text(about, style: sandText),
            for (final (index, topic) in topics.indexed) Topic(topic.$1, topic.$2, icon: _gloryIcons[index]),
          ])
        : RowCard([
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
  const Topic(this.title, this.text, {super.key, this.icon});
  final IconData? icon;
  final String title, text;

  @override
  Widget build(BuildContext context) {
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        Text(title, style: bold.copyWith(fontSize: 16)),
        Text(text, style: sandText.copyWith(fontSize: 15, height: 1.45)),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: icon == null
          ? words
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                ExcludeSemantics(child: Icon(icon, size: 21)),
                Expanded(child: words),
              ],
            ),
    );
  }
}
