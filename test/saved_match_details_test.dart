import 'package:cricket/ball_view.dart';
import 'package:cricket/game.dart';
import 'package:cricket/ground.dart' show Numbers;
import 'package:cricket/match_room.dart';
import 'package:cricket/oval.dart';
import 'package:cricket/scorecard.dart';
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

class _SavedRoom extends Fake implements MatchRoom {
  @override
  final game = Game({
    'status': 'finished',
    'play': {
      'cards': [
        {'batting': 0},
      ],
    },
  });

  @override
  final events = [
    Event({
      'innings': 0,
      'ball': {'batter': 'a', 'bat': 6, 'boundary': 6, 'wides': 0, 'contact': 'none'},
    }),
  ];

  @override
  Future<void> history() async {}
}

void main() {
  testWidgets('score-only matches keep the six without inventing a delivery or a direction', (tester) async {
    final room = _SavedRoom();
    final oval = Oval(room.game.edge, false);
    final six = room.events.single.ball!;
    expect(ballText(six, oval, (id) => id!), isEmpty);
    expect(oval.rope.length, greaterThan(2));
    await tester.pumpWidget(
      SessionScope(
        session: session(FakeApi()),
        child: MaterialApp(
          theme: theme,
          home: Scaffold(body: ShotsTab(room)),
        ),
      ),
    );
    expect(find.text('Shot directions were not recorded for these deliveries.'), findsOneWidget);
    expect(find.byType(ShotMap), findsNothing);
    expect(tester.widget<Numbers>(find.byType(Numbers)).rows, contains(('Off the bat', '6')));
    expect(find.text('Leg side'), findsNothing);

    final hit = Event({
      'innings': 0,
      'ball': {
        'batter': 'a',
        'bat': 4,
        'boundary': 4,
        'wides': 0,
        'contact': 'bat',
        'shot': 'drive',
        'tracking': {'speed': 34, 'endX': 20, 'endY': 29},
      },
    });
    room.events.add(hit);
    await tester.pumpWidget(
      SessionScope(
        session: session(FakeApi()),
        child: MaterialApp(
          theme: theme,
          home: Scaffold(body: ShotsTab(room, key: UniqueKey())),
        ),
      ),
    );
    expect(tester.widget<ShotMap>(find.byType(ShotMap)).balls, [hit.ball]);
    expect(tester.widget<Numbers>(find.byType(Numbers)).rows, contains(('Off the bat', '10')));
    expect(find.text('Leg side'), findsNothing);
    expect(ballText(hit.ball!, oval, (id) => id!), startsWith('Driven towards'));
  });
}
