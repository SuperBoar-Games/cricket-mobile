/// Bids keep the current lot still. Clocks, price and bid controls stay put between players, while bid history
/// follows each player's applicable rating groups.
library;

import 'package:cricket/bid_bar.dart';
import 'package:cricket/countdown.dart';
import 'package:cricket/cup.dart';
import 'package:cricket/models.dart';
import 'package:cricket/room.dart';
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

const _bidding = ['bid', 'pass', 'extraTime', 'autoBid', 'chat'];
const _long = 'The Extraordinarily Long Wanderers';

Json _lot({String player = 'p1', int? price, int? leader, required int next, List<(int, int)> bids = const []}) => {
  ...lot(player: player, price: price, leader: leader, next: next),
  'bids': [
    for (final (team, price) in bids) {'team': team, 'price': price},
  ],
};

void main() {
  setUpAll(() async {
    for (final font in ['InstrumentSans', 'RobotoCondensed']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });
  setUp(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('cricket/phone'),
      (_) async => null,
    ),
  );

  const needs = {'keepers': 1, 'bowlers': 2, 'players': 9, 'places': 12, 'overseas': 5};
  List<Json> teams(int left) => [
    {
      ...team(1, 'Bremen Badgers', manager: 'me', squad: [bought('p4', 550)], left: left),
      'needs': needs,
    },
    {...team(2, _long, manager: 'rival'), 'needs': needs},
    team(3, 'Hampi Chariots'),
  ];
  const poor = 'This bid would leave too little money for a team to complete its squad.';
  const sold = {'player': 'p1', 'team': 2, 'price': 1225, 'round': 0};
  // The auction in the order of a real one. The keeper after the first player has the longest name.
  final steps = <(String, Json, Json, List<Json>)>[
    ('no bid', _lot(next: 200), you(can: _bidding), const []),
    ('first bid', _lot(price: 200, leader: 1, next: 220, bids: [(1, 200)]), you(why: {'bid': 'You have the highest bid.'}), const []),
    ('outbid', _lot(price: 220, leader: 2, next: 240, bids: [(2, 220), (1, 200)]), you(can: _bidding), const []),
    (
      'many bids, too dear now',
      _lot(price: 1225, leader: 2, next: 1250, bids: [(2, 1225), (1, 1200), (2, 1175), (3, 1150), (1, 1125)]),
      you(why: {'bid': poor}),
      const [],
    ),
    ('the next player, a sale is told', _lot(player: 'p2', next: 200), you(can: _bidding), [sold]),
    ('a bid for the next player', _lot(player: 'p2', price: 200, leader: 2, next: 220, bids: [(2, 200)]), you(can: _bidding), [sold]),
    ('an all-rounder after that', _lot(player: 'p4', next: 150), you(can: _bidding), [sold]),
  ];

  final page = find.byType(CustomScrollView).hitTestable();
  const title = 'the title of the earlier bids';
  final parts = {
    'the sun': find.byWidgetPredicate((w) => w is Countdown && w.face == Face.sunset, skipOffstage: false),
    'the price': find.byKey(const ValueKey('highest'), skipOffstage: false),
    title: find.text('Earlier bids', skipOffstage: false),
    // The card gives the key of a row to what it puts around it.
    'the earlier bids': find.byKey(const ValueKey('earlier bids'), skipOffstage: false).last,
    'the bar': find.byType(AuctionBar),
    'the clock of the bar': find.descendant(of: find.byType(AuctionBar), matching: find.byType(Countdown)),
    'the price in the bar': find.descendant(of: find.byType(AuctionBar), matching: find.byKey(const ValueKey('price'))),
  };

  double? barOfManager;
  for (final (width, text) in [(390.0, 1.0), (360.0, 1.0), (390.0, 1.25), (390.0, 2.0)]) {
    for (final watches in [false, true]) {
      testWidgets('nothing moves at $width with text x$text, ${watches ? 'watching' : 'with a team'}', (tester) async {
        tester.view
          // High enough to include history after all player ratings at twice the text size.
          ..physicalSize = Size(width, 4400) * 2
          ..devicePixelRatio = 2;
        tester.platformDispatcher.textScaleFactorTestValue = text;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final s = session(FakeApi());
        await tester.pumpWidget(
          SessionScope(
            session: s,
            child: MaterialApp(theme: theme, home: const CupPage(CupLink(1))),
          ),
        );
        await tester.pump();
        final room = (s.link as DeadLink).watcher as Room;
        Map<String, Rect>? first, firstOnPlayer;
        String? priorPlayer;
        for (final (i, (name, auction, me, results)) in steps.indexed) {
          room.receive(
            cupMessage(
              version: 5 + i,
              auction: auction,
              me: {...me, if (watches) 'team': null},
              teams: teams(9450 - 100 * i),
              results: results,
            ),
          );
          for (var i = 0; i < 12; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(page, findsWidgets);
          final places = {
            for (final MapEntry(:key, :value) in parts.entries)
              // The room of the title gives way to what stands beside it, its words do not.
              key: key == title ? tester.getTopLeft(value) & Size(0, tester.getSize(value).height) : tester.getRect(value),
          };
          first ??= places;
          if (priorPlayer != auction['player']) firstOnPlayer = places;
          priorPlayer = auction['player'] as String;
          for (final part in parts.keys) {
            final baseline = part == title || part == 'the earlier bids' ? firstOnPlayer! : first;
            expect(places[part], baseline[part], reason: '$part, $name');
          }
          expect(find.text(watches ? 'Pass' : 'Watching'), findsNothing);
          if (watches) expect(find.descendant(of: parts['the bar']!, matching: find.byType(FilledButton)), findsNothing);
          expect(tester.takeException(), isNull, reason: name);
        }
        // The bar of who watches is as high as that of a manager.
        if (watches) {
          expect(first!['the bar']!.height, barOfManager);
        } else {
          barOfManager = first!['the bar']!.height;
        }
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
