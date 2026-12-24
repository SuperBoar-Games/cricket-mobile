/// How good the squads of a cup are, by the grades the server gives them once the auction is over.
library;

import 'package:material_ui/material_ui.dart';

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

/// The grade on the sand, and behind a tap what it is made of.
class GradeCard extends StatelessWidget {
  const GradeCard(this.grade, this.squads, {super.key});
  final SquadGrade grade;

  /// So many are compared.
  final int squads;

  @override
  Widget build(BuildContext context) {
    final g = grade;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SandHead('Squad grade', aside: Text('${placeText(g.place)} of $squads')),
        Row(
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
        SandMore('What it is made of', name: 'grade ${g.team}', last: true, [
          for (final (i, p) in g.parts.indexed)
            SandRow(
              p.name,
              about: '${p.weight}% of the rating',
              end: Text('${p.score}', style: big(20)),
              last: i == g.parts.length - 1,
            ),
        ]),
      ],
    );
  }
}
