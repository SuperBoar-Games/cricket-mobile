/// Glory club operations at phone and wide tablet widths.
library;

import 'package:cricket/glory_operations.dart';
import 'package:cricket/models.dart';
import 'package:cricket/verse.dart';
import 'package:cricket/verse_guide.dart';
import 'package:cricket/theme.dart' show theme;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the Glory navigation updates the selected section on a phone', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var section = GlorySection.overview;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: StatefulBuilder(builder: (context, refresh) => GloryNavigation(section, (value) => refresh(() => section = value))),
        ),
      ),
    );
    expect(find.text('Home'), findsOneWidget);
    await tester.tap(find.text('Squad'));
    await tester.pumpAndSettle();
    expect(section, GlorySection.players);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(section, GlorySection.history);
    expect(tester.takeException(), isNull);
  });
  testWidgets('the Glory guide keeps the five steps readable at narrow and wide widths', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    const world = World({
      'divisions': ['The Elite', 'The Beginning'],
      'groupSize': 8,
      'up': 4,
      'championsLeast': 16,
      'retiresAt': 40,
    });
    for (final width in [320.0, 1280.0]) {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(body: SingleChildScrollView(child: ModeGuide.glory(world))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('How Glory works'), findsOneWidget);
      expect(find.byType(Topic), findsNWidgets(5));
      expect(find.text('Compete for the Champions League'), findsOneWidget);
      await tester.ensureVisible(find.text('Compete for the Champions League'));
      expect(tester.takeException(), isNull);
    }
  });

  for (final width in [390.0, 1280.0]) {
    testWidgets('Glory operations fit at $width pixels and open a club roster', (tester) async {
      tester.view
        ..physicalSize = Size(width, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const career = Career({});
      final actions = <Json>[];
      final Verse verse = (
        career: career,
        world: const World({}),
        open: (_) {},
        act: (_, _, [body]) async {
          if (body != null) actions.add(body);
          return career;
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: GloryOperationsCards(
                const Franchise({
                  'id': 1,
                  'exchange': {
                    'open': true,
                    'clubs': [
                      {'id': 2, 'name': 'Pinebank Cricket Club', 'division': 10},
                    ],
                    'sales': <Json>[],
                    'loans': <Json>[],
                    'offers': <Json>[],
                  },
                  'operations': {
                    'staff': <Json>[],
                    'facilities': <Json>[],
                    'training': {'practice': 2},
                    'alumni': <Json>[
                      {
                        'player': 'g0001002',
                        'name': 'Ash Fern',
                        'role': 'Bowling coach',
                        'wage': 6,
                        'available': true,
                        'active': false,
                        'ambassadorAvailable': true,
                        'ambassadorWage': 6,
                      },
                    ],
                  },
                  'museum': {'divisionTitles': 0, 'championsTitles': 0, 'recordFee': 0, 'bestRuns': 0, 'bestWickets': 0},
                }),
                verse,
                loadRoster: (_) async => [
                  {'id': 'g0001001', 'name': 'Devon Dale', 'value': 50, 'wage': 8, 'term': 4},
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.text('Staff and facilities'), findsOneWidget);
      expect(find.text('Club museum'), findsOneWidget);
      await tester.tap(find.text('Make a transfer or loan offer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose a club'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pinebank Cricket Club'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose a player'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Devon Dale'));
      await tester.pumpAndSettle();
      expect(find.text('Fee in lakh'), findsOneWidget);
      expect(find.text('Send offer'), findsOneWidget);
      final programmes = find.text('Training programmes');
      await tester.ensureVisible(programmes);
      await tester.tap(programmes);
      await tester.pumpAndSettle();
      expect(find.text('Practice nets · Level 2'), findsOneWidget);
      final retired = find.text('Retired players');
      await tester.ensureVisible(retired);
      await tester.tap(retired);
      await tester.pumpAndSettle();
      final hire = find.text('Hire Ash Fern');
      await tester.ensureVisible(hire);
      await tester.tap(hire);
      await tester.pumpAndSettle();
      expect(actions.last, {'action': 'hire-alumnus', 'value': 'g0001002'});
      final ambassador = find.text('Appoint as ambassador · ₹6 L per season');
      await tester.ensureVisible(ambassador);
      await tester.tap(ambassador);
      await tester.pumpAndSettle();
      expect(actions.last, {'action': 'appoint-ambassador', 'value': 'g0001002'});
      expect(tester.takeException(), isNull);
    });
  }
}
