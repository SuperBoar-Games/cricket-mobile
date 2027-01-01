import 'package:cricket/auction.dart';
import 'package:cricket/bid_bar.dart';
import 'package:cricket/friendly_shortlist.dart';
import 'package:cricket/models.dart';
import 'package:cricket/players.dart';
import 'package:cricket/recruitment.dart';
import 'package:cricket/room.dart';
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/widgets.dart' show Robot;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

class _Connection extends DeadLink {
  bool _offline = false;

  @override
  bool get offline => _offline;

  void offlineForTest(bool value) {
    _offline = value;
    notifyListeners();
  }
}

void main() {
  testWidgets('reconnecting disables nomination while preserving the selected players', (tester) async {
    final link = _Connection(), signed = session(FakeApi());
    final room = Room(signed.api, link, 1, me: 1)
      ..receive(
        cupMessage(
          auction: lot(phase: 'nominating', player: null, round: 1),
          me: you(can: ['nominate']),
        ),
      );
    room.nominees.value = (1, {'p2'});
    await tester.pumpWidget(
      SessionScope(
        session: signed,
        child: MaterialApp(
          theme: theme,
          home: Scaffold(body: AuctionBar(room)),
        ),
      ),
    );
    FilledButton button(String name) => tester.widget(find.widgetWithText(FilledButton, name));
    expect(button('Nominate').onPressed, isNotNull);
    link.offlineForTest(true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(button('Reconnecting').onPressed, isNull);
    expect(room.chosen(room.cup.auction!), {'p2'});
    link.offlineForTest(false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(button('Nominate').onPressed, isNotNull);
    await tester.pumpWidget(const SizedBox());
    room.dispose();
    link.dispose();
  });

  testWidgets('ratings are visible below bidding and purchases can be filtered without leaving the auction', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 3800)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final s = session(FakeApi()),
        room = Room(s.api, DeadLink(), 1, me: 1)
          ..receive(
            cupMessage(
              auction: lot(player: 'p4', leader: 2, price: 350)
                ..['bids'] = [
                  {'team': 2, 'price': 350},
                  {'team': 3, 'price': 250},
                ],
              teams: [
                team(1, 'Bremen Badgers', manager: 'me', squad: [bought('p1', 250), bought('p2', 130)]),
                {...team(2, 'Orchard Owls', manager: 'Cedar'), 'computer': true},
                team(3, 'Meadow Larks'),
              ],
            ),
          );
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(
          theme: theme,
          home: Scaffold(body: AuctionPage(room)),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(Robot), findsNWidgets(2));
    final headings = [
      find.byKey(const ValueKey('highest')),
      for (final label in [
        'Earlier bids',
        'Player attributes',
        'Batting ratings',
        'Pace bowling ratings',
        'Fielding ratings',
        'Personality',
        'Style and T20 records',
        'Auction desk',
      ])
        find.text(label),
    ];
    for (var i = 1; i < headings.length; i++) {
      expect(tester.getTopLeft(headings[i]).dy, greaterThan(tester.getTopLeft(headings[i - 1]).dy));
    }
    final desk = find.byType(AuctionDesk);
    Finder inside(Finder f) => find.descendant(of: desk, matching: f);
    Future<void> animate() async {
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.tap(inside(find.text('Purchased players')));
    await animate();
    await tester.tap(inside(find.text('All players')));
    await animate();
    await tester.tap(find.text('Wicketkeepers').last);
    await animate();
    expect(inside(find.byWidgetPredicate((w) => w is PlayerRow && w.player.id == 'p1')), findsNothing);
    expect(inside(find.byWidgetPredicate((w) => w is PlayerRow && w.player.id == 'p2')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    room.dispose();
  });

  testWidgets('private shortlist caps additions at ten, keeps removals available and alerts only once per lot', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    const path = '/v1/cups/1/shortlist';
    final saved = {'p1', 'p4', 'archived', for (var i = 2; i <= 10; i++) 'extra$i'};
    final api = FakeApi({
      'GET $path': (_) => {
        'players': [
          for (final id in saved) {'player': id, if (id == 'archived') 'sold': true},
        ],
      },
      'DELETE $path/p1': (_) {
        saved.remove('p1');
      },
      'PUT $path/p2': (_) {
        saved.add('p2');
        return {'player': 'p2'};
      },
    });
    final s = session(api), room = Room(api, DeadLink(), 1, me: 1)..receive(cupMessage(auction: lot()));
    var opened = 0;
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(
          theme: theme,
          home: Scaffold(
            body: FriendlyLotReminder(
              room,
              () => opened++,
              Column(children: [ShortlistButton(room, pool['p1']!), ShortlistButton(room, pool['p2']!)]),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tavish Merrow is up for auction'), findsOneWidget);
    expect(tester.widget<IconButton>(find.byWidgetPredicate((w) => w is IconButton && w.tooltip == 'Shortlist full')).onPressed, isNull);
    await tester.tap(find.text('View lot'));
    await tester.pumpAndSettle();
    expect(opened, 1);
    room.receive(cupMessage(version: 6, auction: lot(price: 220)));
    await tester.pumpAndSettle();
    expect(find.text('View lot'), findsNothing);
    await tester.tap(find.byTooltip('Remove Tavish Merrow from shortlist'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Shortlist ${pool['p2']!.name}'));
    await tester.pumpAndSettle();
    expect(saved, hasLength(12));
    expect(room.activeShortlist, hasLength(10));
    expect(saved, contains('p2'));
    expect(saved, isNot(contains('p1')));
    room.receive(cupMessage(version: 7, auction: lot(player: 'p2', round: 1)));
    await tester.pumpAndSettle();
    expect(find.text('View lot'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    room.dispose();
  });

  testWidgets('Friendly scouting uses the server pitch list, overseas ICA and purchased roles', (tester) async {
    final foreign = Player({
      ...player('fast'),
      'suitablePitches': ['green'],
    });
    final domestic = Player(player('home', overseas: false));
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Column(
            children: [
              AuctionScout(foreign, 'green'),
              AuctionScout(domestic, 'green'),
              RoleCounts([foreign, domestic], overseasLimit: 8),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Suits your pitch'), findsOneWidget);
    expect(foreign.suitsPitch('flat'), isFalse);
    expect(find.text('Form 5.0/10', findRichText: true), findsNWidgets(2));
    expect(find.text('ICA 6.6/10', findRichText: true), findsOneWidget);
    expect(find.text('Bowlers'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('1/8'), findsOneWidget);
  });

  testWidgets('live and pool scouting stay legible at 320 px with enlarged type', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 800)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final foreign = Player({
      ...player('away'),
      'suitablePitches': ['green'],
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                AuctionScout(foreign, 'green', featured: true),
                PlayerRow.price(foreign, 200, more: AuctionScout(foreign, 'green')),
                AuctionScout(Player(player('home', overseas: false)), 'green', featured: true),
              ],
            ),
          ),
        ),
      ),
    );
    final full = find.text('India adaptability (ICA)\n6.6/10', findRichText: true), compact = find.text('ICA 6.6/10', findRichText: true);
    expect(full, findsOneWidget);
    expect(compact, findsOneWidget);
    expect(find.text('Form\n5.0/10', findRichText: true), findsNWidgets(2));
    expect(find.text('Suits your pitch'), findsNWidgets(2));
    for (final text in [full, compact]) {
      expect(tester.getRect(text).right, lessThanOrEqualTo(300));
      expect(tester.getRect(text).left, greaterThanOrEqualTo(20));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Friendly managers opt into live buying and an authorised organiser completes the auction', (tester) async {
    const enable = 'PUT /v1/cups/1/auction/auto-recruit', end = 'POST /v1/cups/1/auction/end';
    final api = FakeApi({
      enable: (_) => {'version': 5},
      end: (_) => {'version': 5},
    });
    final room = Room(api, DeadLink(), 1, me: 1)
      ..receive(
        cupMessage(
          auction: lot(),
          me: you(can: ['autoRecruit', 'completeFriendly']),
        ),
      );
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(body: ContestControls(room)),
      ),
    );
    await tester.tap(find.text('Enable auto auction'));
    await tester.pumpAndSettle();
    expect(api.asked.last.$1, enable);
    expect(api.asked.last.$2, {'enabled': true});
    await tester.tap(find.text('Complete auction'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Complete auction')));
    await tester.pumpAndSettle();
    expect(api.asked.last.$1, end);
    expect(api.asked.last.$2, {'completeFriendly': true});
    room.dispose();
  });

  testWidgets('run controls and squad counts remain above accelerated nominations while a manager has not opted in', (tester) async {
    final me = you(can: ['pace', 'nominate', 'autoRecruit']);
    me['actions']['completeFriendly'] = {'allowed': false, 'code': 'auto_recruit_required', 'reason': 'Managers must enable auto auction.'};
    final s = session(FakeApi());
    final room = Room(s.api, DeadLink(), 1, me: 1)
      ..receive(
        cupMessage(
          auction: lot(phase: 'nominating', round: 1),
          me: me,
        ),
      );
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(
          theme: theme,
          home: Scaffold(body: AuctionPage(room)),
        ),
      ),
    );
    final run = find.text('Run the auction'), nominate = find.text('Nominate unsold players');
    expect(tester.getTopLeft(run).dy, lessThan(tester.getTopLeft(nominate).dy));
    expect(tester.getTopLeft(find.text('Auction desk')).dy, lessThan(tester.getTopLeft(nominate).dy));
    expect(find.text('Managers must enable auto auction.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Complete auction')).onPressed, isNull);
    await tester.pumpWidget(const SizedBox());
    room.dispose();
  });
}
