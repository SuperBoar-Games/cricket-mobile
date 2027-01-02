/// Focused responsive coverage for Glory club operations using hand-made API data.
library;

import 'package:cricket/glory_club.dart';
import 'package:cricket/market.dart';
import 'package:cricket/models.dart';
import 'package:cricket/verse.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final width in [390.0, 1280.0]) {
    testWidgets('club finances and stadium controls fit at $width pixels', (tester) async {
      tester.view
        ..physicalSize = Size(width, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final calls = <Json>[];
      const career = Career({});
      final Verse verse = (
        world: const World({}),
        career: career,
        open: (_) {},
        act: (method, path, [body]) async {
          calls.add({'method': method, 'path': path, ...?body});
          return career;
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: GloryClubManagement(
                const GloryClub({
                  'health': 'Healthy',
                  'available': 200,
                  'operatingReserve': 200,
                  'weeklyWages': 125,
                  'weeklyRevenue': 75,
                  'weeklyExpenses': 68,
                  'weeklyOperatingCosts': 81,
                  'weeklyCashFlow': 7,
                  'weeklyBreakdown': [
                    {'reason': 'Broadcasting', 'amount': 75},
                  ],
                  'ticket': 'standard',
                  'capacity': 10000,
                  'supporters': 4000,
                  'lastAttendance': 3200,
                  'upgradeCost': 50,
                  'fanClub': {'supporters': 4000, 'members': 320, 'weeklyIncome': 3, 'sentiment': 'Neutral'},
                  'divisionPrizes': [40, 30, 22, 15],
                  'sponsors': <Json>[
                    {
                      'id': 'astra',
                      'name': 'Astra Sports',
                      'weekly': 18,
                      'terms': 'Guaranteed payment',
                      'seasons': 4,
                      'seasonsLeft': 1,
                      'renewalWeekly': 21,
                      'satisfaction': 'Very satisfied',
                    },
                  ],
                  'ledger': <Json>[],
                }),
                const Finances({'balance': 425, 'reserved': 0}),
                verse,
              ),
            ),
          ),
        ),
      );
      expect(find.text('Operating reserve'), findsOneWidget);
      expect(find.text('Estimated weekly running costs'), findsOneWidget);
      expect(find.text('7-day cash flow'), findsOneWidget);
      final breakdown = find.text('7-day income and costs');
      await tester.ensureVisible(breakdown);
      await tester.tap(breakdown);
      await tester.pumpAndSettle();
      expect(find.text('Broadcasting'), findsOneWidget);
      final stadium = find.text('Ticket prices and expansion');
      await tester.ensureVisible(stadium);
      await tester.tap(stadium);
      await tester.pumpAndSettle();
      final tickets = find.text('Affordable · ₹100');
      await tester.ensureVisible(tickets);
      await tester.tap(tickets);
      await tester.pumpAndSettle();
      expect(calls, [
        {'method': 'PUT', 'path': 'club', 'action': 'ticket', 'value': 'affordable'},
      ]);
      for (final section in ['Fan membership', 'Division prize money', 'Sponsorships']) {
        final heading = find.text(section);
        await tester.ensureVisible(heading);
        await tester.tap(heading);
        await tester.pumpAndSettle();
      }
      expect(find.text('Supporter mood'), findsOneWidget);
      expect(find.text('4th place'), findsOneWidget);
      final renew = find.text('Renew at ₹21 L per season');
      await tester.ensureVisible(renew);
      await tester.tap(renew);
      await tester.pumpAndSettle();
      expect(calls.last, {'method': 'PUT', 'path': 'club', 'action': 'renew-sponsor', 'value': 'astra'});
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the Glory market filters watched players at phone width', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const career = Career({});
    final Verse verse = (world: const World({}), career: career, act: (_, _, [_]) async => career, open: (_) {});
    Json lot(String name, bool watching) => {
      'player': {'name': name, 'id': name, 'role': 'Batter', 'age': 23, 'details': <String, dynamic>{}},
      'price': 50,
      'next': 55,
      'wage': 8,
      'leading': false,
      'maximum': 0,
      'watching': watching,
      'closes': '2027-01-05T15:00:00Z',
    };
    Future<void> showMarket(List<Json> listings) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Market(
              Finances({'balance': 500, 'reserved': 0, 'market': listings}),
              verse,
              club: const GloryClub({'available': 300, 'played': true}),
            ),
          ),
        ),
      ),
    );
    await showMarket([lot('Asha', true), lot('Kiran', false)]);
    expect(find.text('Asha'), findsOneWidget);
    expect(find.text('Kiran'), findsOneWidget);
    await tester.ensureVisible(find.text('All listings'));
    await tester.tap(find.text('All listings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Watchlist only').last);
    await tester.pumpAndSettle();
    expect(find.text('Asha'), findsOneWidget);
    expect(find.text('Kiran'), findsNothing);
    await showMarket([lot('Kiran', false)]);
    expect(find.text('No players match these filters.'), findsOneWidget);
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Kiran'), findsOneWidget);
    expect(tester.takeException(), isNull);

    for (final width in [390.0, 1280.0]) {
      tester.view.physicalSize = Size(width, 844);
      await showMarket(List.generate(240, (i) => lot('Player ${i.toString().padLeft(3, '0')}', false)));
      expect(find.text('Showing 1–16 of 240'), findsOneWidget);
      expect(find.text('Player 239'), findsNothing);
      final next = find.text('Next');
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text('Showing 17–32 of 240'), findsOneWidget);

      final search = find.byType(TextField);
      await tester.ensureVisible(search);
      await tester.enterText(search, 'player 239');
      await tester.pumpAndSettle();
      expect(find.text('Player 239'), findsOneWidget);
      expect(find.text('Showing 1–1 of 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.enterText(search, '');
      await tester.pumpAndSettle();
    }
  });
}
