/// How good the squads of a cup are, by the grades the server gives them once the auction is over.
library;

import 'package:material_ui/material_ui.dart';

import 'cup_teams.dart';

import 'legacy.dart';
import 'models.dart';
import 'room.dart';
import 'scene.dart';
import 'theme.dart';
import 'widgets.dart';

/// The grades by team, empty before the auction is over and until they are here. [error] says why they did not come.
typedef Grades = ({Map<int, SquadGrade> of, String? error});

/// Shows [page] with the grades of [room], at once without them.
class WithGrades extends StatelessWidget {
  const WithGrades(this.room, this.page, {super.key});
  final Room room;
  final Widget Function(BuildContext context, Grades grades) page;

  @override
  Widget build(BuildContext context) {
    if (const {'open', 'auction'}.contains(room.cup.status)) return page(context, (of: const {}, error: null));
    return Fetch(
      '/v1/cups/${room.id}/squad-grades',
      version: room.version,
      instead: (context, error) => page(context, (of: const {}, error: error)),
      (context, answer, _) => page(context, (of: {for (final g in (answer['grades'] as List).cast<SquadGrade>()) g.team: g}, error: null)),
    );
  }
}

/// The grade, and behind a tap what it is made of.
class GradeCard extends StatelessWidget {
  const GradeCard(this.grade, this.squads, {super.key});
  final SquadGrade grade;

  /// So many are compared.
  final int squads;

  @override
  Widget build(BuildContext context) {
    final g = grade;
    return SandPart('Squad grade', aside: Text('${placeText(g.place)} of $squads'), [
      SandLine(
        child: Row(
          spacing: 16,
          children: [
            Text(g.grade, style: big(48)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(g.assessment, style: bold),
                  Text('Rated ${g.rating} out of 100', style: sandText),
                  if (g.beforeTrades case final before?) Text('$before before trades', style: sandText),
                ],
              ),
            ),
          ],
        ),
      ),
      SandMore('What it is made of', name: 'grade ${g.team}', last: true, [
        for (final (i, p) in g.parts.indexed)
          SandRow(
            p.name,
            about: '${p.weight}% of the rating',
            end: Text('${p.score}', style: big(20)),
            last: i == g.parts.length - 1,
          ),
      ]),
    ]);
  }
}

/// The best squad first, each with its grade and, below it, the parts that the grade is made of.
class SquadGrades extends StatelessWidget {
  const SquadGrades(this.room, {super.key});
  final Room room;

  /// The names of the parts in a word, as they stand beside each other.
  static const _short = {
    'Home pitch': 'Pitch',
    'Batting strength and depth': 'Batting',
    'Bowling strength and variety': 'Bowling',
    'Squad balance': 'Balance',
    'Proven skill': 'Skill',
    'Experience and leadership': 'Experience',
    'Squad depth': 'Depth',
    'Use of the budget': 'Budget',
    'Fielding and wicketkeeping': 'Fielding',
  };

  @override
  Widget build(BuildContext context) => WithGrades(room, (context, grades) {
    final all = [...grades.of.values]..sort((a, b) => a.place - b.place);
    final rows = [
      for (final g in all)
        if (room.cup.team(g.team) case final team?) (g, team),
    ];
    return SandPart('Squads after the auction', aside: const Text('Grade and rating'), [
      if (grades.error case final error?)
        Notice(error, warn: true)
      else if (rows.isEmpty)
        const SizedBox(height: 120, child: Loading.rows('Loading the squads')),
      for (final (g, team) in rows) _row(context, g, team, g == rows.last.$1),
    ]);
  });

  Widget _row(BuildContext context, SquadGrade g, Team team, bool last) {
    final own = team.id == room.you.team, ink = own ? Shade.cream : Shade.ink, soft = own ? Shade.onSea : Shade.onSand;
    final squad = [for (final (p, _) in boughtBy(context, team)) p];
    final words = sandText.copyWith(color: soft);
    return SandLine(
      own: own,
      last: last,
      onTap: () => showSquad(context, room, team.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            spacing: 10,
            children: [
              Text('${g.place}', style: big(18, color: ink)),
              Shirt(team.jersey, team.emblem, size: 42, computer: team.computer),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(team.name, style: bold.copyWith(fontSize: 16, color: ink)),
                    Text(own ? 'You' : team.manager ?? 'Computer', style: words),
                    Text('${count(squad.length, 'player')}, ${squad.where((p) => p.overseas).length} overseas', style: words),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    g.grade,
                    semanticsLabel: 'Grade ${g.grade}',
                    style: big(28, color: ink),
                  ),
                  Text(
                    g.rating.toStringAsFixed(1),
                    semanticsLabel: 'Rating ${g.rating.toStringAsFixed(1)}',
                    style: bold.copyWith(color: ink),
                  ),
                  if (g.beforeTrades case final before?) Text('Was ${before.toStringAsFixed(1)}', style: words),
                ],
              ),
            ],
          ),
          Grid(
            columns: 3,
            gap: 8,
            children: [
              for (final p in g.parts)
                MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 3,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(_short[p.name] ?? p.name, style: words.copyWith(fontSize: 13)),
                            ),
                          ),
                          Text('${p.score}', style: figures.copyWith(fontSize: 14, color: ink)),
                        ],
                      ),
                      ExcludeSemantics(
                        child: LinearProgressIndicator(
                          value: (p.score / 100).clamp(0, 1),
                          minHeight: 5,
                          color: own ? Shade.gold : Shade.ink,
                          backgroundColor: own ? Shade.dark2 : Shade.line,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
