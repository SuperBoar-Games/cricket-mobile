/// A regional contest from its recruitment to its calendar: what is shown, and what is sent.
library;

import 'package:cricket/auction_follow.dart';
import 'package:cricket/calendar.dart';
import 'package:cricket/cup.dart';
import 'package:cricket/cup_matches.dart';
import 'package:cricket/frame.dart';
import 'package:cricket/game.dart';
import 'package:cricket/models.dart';
import 'package:cricket/recruitment.dart';
import 'package:cricket/room.dart';
import 'package:cricket/scene.dart';
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

Json _contest(Json recruitment, {List<String> can = const [], bool own = true, bool onDemand = true, List<Json> squad = const []}) {
  final m = cupMessage(
    status: 'open',
    me: you(can: can, auction: false),
    teams: [
      team(1, 'Lantern Lane XI', manager: 'me', squad: squad),
      team(2, 'Amberfell Royals', squad: [bought('p4', 550)]),
      team(3, 'Dawn Chargers'),
    ],
  );
  (m['state'] as Json).addAll({'competition': 'immortal', 'ownerOnly': own, 'onDemandAuction': onDemand, 'recruitment': recruitment});
  return m;
}

Json _match(int id, int round, {Json calendar = const {}, int home = 1, int away = 2, DateTime? at}) => {
  'id': id, 'stage': 'league', 'round': round, 'slot': 'day', 'home': home, 'away': away, 'host': home, //
  'ground': 'Ember Field', 'pitch': 'sporting', 'strip': 2, 'startsAt': (at ?? DateTime.utc(2027, 1, 4, 6, 30)).toIso8601String(), //
  'proposal': null, 'startedAt': null, 'match': null, 'result': null, //
  'calendar': {
    'region': 'amberfell', 'day': (round / 2).ceil(), 'timezone': 'Europe/Berlin', 'venueTimezone': 'Asia/Kolkata', 'soil': 'red', //
    'locked': false, 'signed': false, ...calendar, //
  },
};

void main() {
  setUpAll(() async {
    for (final font in ['InstrumentSans', 'RobotoCondensed']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('cricket/phone'),
      (_) async => null,
    );
  });

  Future<Session> show(WidgetTester tester, FakeApi api, Widget Function(Session s) page, {double text = 1}) async {
    tester.view
      ..physicalSize = const Size(720, 1280)
      ..devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final s = session(api);
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: page(s)),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    return s;
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    // The list builds only what is near.
    for (var i = 0; i < 10 && what.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(Scrollable).last, Offset(0, i < 5 ? -200 : 300));
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.ensureVisible(what);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(what);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  Widget recruit(Room room) => ScenePage(
    title: 'Recruitment',
    body: ListenableBuilder(listenable: room, builder: (_, _) => RecruitmentPage(room)),
  );

  for (final text in [1.0, 2.0]) {
    testWidgets('the choice, the draft and its history have room, text x$text', (tester) async {
      final picks = [
        for (final (i, p) in ['p1', 'p2', 'p3'].indexed) {'team': i + 1, 'player': p},
      ];
      for (final recruitment in <Json>[
        {'method': 'choice'},
        {'method': 'choice', 'selected': 'auction'},
        {
          'method': 'draft',
          'challenger': 1,
          'order': [2, 1, 3],
          'picks': <Json>[],
        },
        {
          'method': 'draft',
          'nextTeam': 1,
          'order': [2, 1, 3],
          'picks': picks,
          'deadline': '2027-01-01T10:00:00Z',
        },
      ]) {
        await tester.pumpWidget(const SizedBox());
        await show(
          tester,
          FakeApi(),
          (s) => recruit(Room(s.api, DeadLink(), 1, me: 1)..receive(_contest(recruitment, can: ['startAuction', 'cancel']))),
          text: text,
        );
        await tester.drag(find.byType(Scrollable).last, const Offset(0, -4000));
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('the auction starts with its break, and the draft only after a second word', (tester) async {
    final api = FakeApi({
      'POST /v1/cups/1/auction': (_) => {'version': 5},
      'POST /v1/cups/1/draft': (_) => {'version': 5},
    });
    await show(
      tester,
      api,
      (s) => recruit(Room(s.api, DeadLink(), 1, me: 1)..receive(_contest({'method': 'choice'}, can: ['startAuction']))),
    );
    await tap(tester, find.text('Start auction'));
    expect(api.asked.last.$2, {'breakMinutes': 2});
    await tap(tester, find.widgetWithText(FilledButton, 'Complete auction'));
    await tap(tester, find.widgetWithText(FilledButton, 'Complete auction').last);
    expect(api.asked.last.$2, {'breakMinutes': 2, 'automatic': true});
    await tap(tester, find.text('Player Draft'));
    expect(find.text('Start auction'), findsNothing);
    final before = api.asked.length;
    await tap(tester, find.text('Start Foundation Draft'));
    // Words too long for half of the dialog get a line of their own.
    final start = tester.getRect(find.widgetWithText(FilledButton, 'Start Foundation Draft').last);
    final keep = tester.getRect(find.widgetWithText(FilledButton, 'Keep scouting'));
    expect((keep.top >= start.bottom, keep.width, keep.height), (true, start.width, start.height));
    await tap(tester, find.text('Keep scouting'));
    expect(api.asked.length, before);
    await tap(tester, find.text('Start Foundation Draft'));
    await tap(tester, find.text('Start Foundation Draft').last);
    expect(api.asked.last.$1, 'POST /v1/cups/1/draft');
  });

  testWidgets('a pick names its number, and nobody can be picked twice', (tester) async {
    final api = FakeApi({
      'POST /v1/cups/1/draft/picks': (_) => {'version': 5},
      'PUT /v1/cups/1/draft/shortlist': (_) => {'version': 5},
    });
    final draft = {
      'method': 'draft', 'challenger': 1, 'order': [2, 1, 3], //
      'picks': [
        {'team': 1, 'player': 'p1'},
      ],
      'shortlist': ['p3'],
    };
    await show(tester, api, (s) => DraftPool(Room(s.api, DeadLink(), 1, me: 1)..receive(_contest(draft, squad: [bought('p1', 0)]))));
    expect(find.byTooltip('Pick Tavish Merrow'), findsNothing);
    // One of the computer team stays there.
    expect(find.byTooltip('Pick Milo Thornbury'), findsNothing);
    await tap(tester, find.byTooltip('Remove Arlo Fenwick'));
    expect(api.asked.last.$1, 'PUT /v1/cups/1/draft/shortlist');
    expect(api.asked.last.$2, {'players': <String>[]});
    await tap(tester, find.byTooltip('Pick Arlo Fenwick'));
    expect(find.text('Select Arlo Fenwick?'), findsOneWidget);
    await tap(tester, find.text('Confirm pick'));
    expect(api.asked.last.$1, 'POST /v1/cups/1/draft/picks');
    expect(api.asked.last.$2, {'player': 'p3', 'pick': 1});
  });

  testWidgets('the order of the snake turns around with every round', (tester) async {
    Json draft(int picks) => {
      'method': 'draft', 'challenger': 1, 'order': [2, 1, 3], //
      'picks': [
        for (var i = 0; i < picks; i++) {'team': 1, 'player': 'p1'},
      ],
    };
    for (final (picks, title, who) in [
      (0, 'Foundation Draft', 'Foundation pick 1 of 5. Take your time.'),
      (5, 'Snake draft · Round 1 of 15', 'Amberfell Royals'),
      (6, 'Snake draft · Round 1 of 15', 'Your pick'),
      (8, 'Snake draft · Round 2 of 15', 'Dawn Chargers'),
      (10, 'Snake draft · Round 2 of 15', 'Amberfell Royals'),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await show(tester, FakeApi(), (s) => recruit(Room(s.api, DeadLink(), 1, me: 1)..receive(_contest(draft(picks)))));
      expect(find.text(title), findsOneWidget, reason: '$picks');
      expect(find.text(who), findsWidgets, reason: '$picks');
    }
  });

  Json league(List<Json> fixtures) {
    final m = _contest({'method': 'auction'});
    (m['state'] as Json).addAll({'status': 'signing', 'fixtures': fixtures, 'rounds': <Json>[], 'table': <Json>[], 'trades': <Json>[]});
    return m;
  }

  for (final text in [1.0, 2.0]) {
    testWidgets('the calendar has seven days, with yours first, text x$text', (tester) async {
      await show(
        tester,
        FakeApi(),
        (s) => ScenePage(
          title: 'Signing',
          body: SandList('calendar', [
            SeasonCalendar(
              Room(s.api, DeadLink(), 1, me: 1)
                ..receive(league([_match(1, 1), _match(2, 1, home: 3, away: 2), _match(3, 14, home: 2, away: 1)])),
            ),
          ]),
        ),
        text: text,
      );
      expect(find.text('1 match'), findsNWidgets(2));
      await tap(tester, find.text('All matches'));
      expect(find.text('2 matches'), findsOneWidget);
      await tap(tester, find.text('Day 1'));
      expect(find.textContaining('Ember Field · Strip 2 · Sporting · red soil'), findsNWidgets(2));
      expect(find.textContaining('Plan pending'), findsOneWidget);
    });
  }

  testWidgets('the time at the ground is that of its own clock', (tester) async {
    late BuildContext context;
    await show(
      tester,
      FakeApi(),
      (_) => Builder(
        builder: (c) {
          context = c;
          return const SizedBox();
        },
      ),
    );
    expect(venueTime(context, Fixture(_match(1, 1))), 'Day match, 12:00\u00a0PM at the ground');
    // Of a place this app does not know, it says the hour of old.
    expect(venueTime(context, Fixture(_match(1, 1, calendar: {'venueTimezone': 'Asia/Tokyo'}))), 'Day match, 3:30\u00a0PM at the ground');
    expect(
      [
        for (final r in [1, 2, 3, 14]) roundName(Fixture(_match(1, r))),
      ],
      ['Day 1 · Session 1', 'Day 1 · Session 2', 'Day 2 · Session 1', 'Day 7 · Session 2'],
    );
  });

  testWidgets('a match that waits for the one before cannot be played, and no plan sends nobody into one', (tester) async {
    final Json state = league([])['state'];
    final cup = Cup({...state, 'status': 'league'}), later = DateTime.now().add(const Duration(days: 3)).toUtc();
    String? label(Json calendar) => Fixture(_match(1, 1, at: later, calendar: calendar)).playLabel(cup, 1);
    expect(label({'locked': true}), isNull);
    expect(Fixture(_match(1, 1, at: later)).playLabel(Cup(state), 1), isNull, reason: 'the squads are not signed off');
    // Against the computer the scheduled time holds nobody back.
    expect(label({}), 'Play this match');
    final unsaved = Preparation({
      'you': {'saved': null},
    });
    expect(Fixture(_match(1, 1)).waitsForTeam('Play this match', unsaved), isTrue);
    expect(Fixture(_match(1, 1, calendar: {'signed': true})).waitsForTeam('Play this match', unsaved), isFalse);
  });

  testWidgets('a campaign match is moved within its hours only', (tester) async {
    final start = DateTime.now().add(const Duration(days: 3)),
        from = start.subtract(const Duration(hours: 2)),
        to = start.add(const Duration(hours: 2));
    final f = _match(
      1,
      1,
      at: start.toUtc(),
      calendar: {'windowFrom': from.toUtc().toIso8601String(), 'windowTo': to.toUtc().toIso8601String()},
    );
    final api = FakeApi({
      'GET /v1/cups/1/fixtures/1': (_) => {
        'fixture': f,
        'you': {
          'team': 1,
          'saved': null,
          'actions': {
            for (final a in ['saveTeam', 'move']) a: {'allowed': true},
          },
        },
      },
      'POST /v1/cups/1/fixtures/1/move': (_) => {'version': 5},
    });
    final m = league([f]);
    await show(tester, api, (s) {
      final room = Room(s.api, DeadLink(), 1, me: 1)..receive(m);
      return Scaffold(body: SingleChildScrollView(child: NextMatch(room, room.cup.fixtures.first)));
    });
    await tap(tester, find.text('Reschedule match'));
    for (var i = 0; i < 2; i++) {
      await tap(tester, find.text('OK'));
    }
    expect(find.textContaining('The match moves straight away.'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilledButton, 'Move match'));
    expect(api.asked.where((a) => a.$1.endsWith('/move')), hasLength(1));
    expect(find.textContaining('Match rescheduled to'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a Friendly manager can leave, follow live bids and reopen the auction until it ends', (tester) async {
    final session = await show(tester, FakeApi(), (_) => const Frame());
    final frame = tester.state<FrameState>(find.byType(Frame))..lay(const CupPage(CupLink(1)));
    Future<void> settleNavigation() async {
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }

    await settleNavigation();
    final room = (session.link as DeadLink).watcher as Room;
    room.receive(cupMessage(auction: lot(price: 300), me: you()..remove('team')));
    expect(canFollowAuction(room), isFalse);
    room.receive(cupMessage(version: 6, auction: lot(price: 300)));
    await settleNavigation();
    Navigator.of(tester.element(find.byType(CupPage))).pop();
    await settleNavigation();
    expect(find.byType(CupPage), findsNothing);
    expect(find.text('Tavish Merrow · ₹3 Cr'), findsOneWidget);
    room.receive(cupMessage(version: 7, auction: lot(price: 400)));
    await tester.pump();
    expect(find.text('Tavish Merrow · ₹4 Cr'), findsOneWidget);
    await tester.tap(find.text('Back to auction'));
    await settleNavigation();
    expect(find.byType(CupPage), findsOneWidget);
    expect(find.text('Back to auction'), findsNothing);
    frame.go(Place.guide);
    await settleNavigation();
    room.receive(cupMessage(version: 8, status: 'trading'));
    await settleNavigation();
    expect(find.text('Back to auction'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an auction for a crown goes on in a bar under the other pages, until it is over', (tester) async {
    Json auctioning({Json? auction, int version = 5}) {
      final m = cupMessage(
        version: version,
        auction: auction,
        me: you(can: ['autoRecruit']),
      );
      (m['state'] as Json).addAll({'competition': 'immortal', 'ownerOnly': true, 'onDemandAuction': true, 'trades': <Json>[]});
      return m;
    }

    final s = await show(tester, FakeApi(), (_) => const Frame());
    final frame = tester.state<FrameState>(find.byType(Frame))..lay(const CupPage(CupLink(1)));
    await tester.pump(const Duration(seconds: 1));
    Room room() => (s.link as DeadLink).watcher as Room;
    final cup = room()..receive(auctioning(auction: lot(price: 300)));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Back to auction'), findsNothing);
    frame.go(Place.guide);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(FollowedAuctions), findsOneWidget);
    expect(find.text('Tavish Merrow · ₹3 Cr'), findsOneWidget);
    await tester.tap(find.byTooltip('Auction controls'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Enable auto auction'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Back to auction'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(CupPage), findsOneWidget);
    expect(find.text('Back to auction'), findsNothing);
    frame.go(Place.guide);
    await tester.pump(const Duration(seconds: 1));
    cup.receive(_contest({'method': 'auction'})..['version'] = 6);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Back to auction'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  test('a clean bowled of an older match hits the stumps in its replay, and other balls stay as they are', () {
    Ball ball(String how, Json tracking) => Ball({
      'contact': 'none',
      'tracking': tracking,
      'dismissal': {'how': how},
    });
    const past = {'speed': 30, 'stumpX': 0.6, 'stumpZ': 1.4, 'batZ': 1.6, 'batX': 0.2};
    expect(ball('bowled', past).flight, {...past, 'stumpX': 0.15, 'stumpZ': 0.747, 'batZ': 1.05});
    expect(ball('stumped', past).flight, past);
    const hit = {'speed': 30, 'stumpX': -0.1, 'stumpZ': 0.5, 'batZ': 0.6};
    expect(ball('bowled', hit).flight, hit);
    expect(ball('bowled', {'speed': 30}).flight, {'speed': 30, 'stumpX': 0, 'stumpZ': 0.036, 'batZ': 0.036});
  });
}
