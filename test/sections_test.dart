/// What follows the finger: sheets and the sections of a page. And the pages with figures: matches, boards, careers.
library;

import 'dart:async';

import 'package:cricket/career.dart';
import 'package:cricket/compare.dart';
import 'package:cricket/cup.dart';
import 'package:cricket/fixtures.dart' show DatesPage;
import 'package:cricket/frame.dart';
import 'package:cricket/models.dart';
import 'package:cricket/pages.dart' show PoolPart, SeasonPart;
import 'package:cricket/players.dart';
import 'package:cricket/room.dart';
import 'package:cricket/scene.dart' show Beach, Coast, OnSand, SandList, Shore;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:cricket/sections.dart';
import 'package:cricket/session.dart';
import 'package:cricket/statistics.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/widgets.dart' show Blank, EmptyList, Fits, Loading, LoadingWords, Nothing, Pale, ShirtBack, pickWhen;
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart' hide Finder;
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

final _teams = [
  {'id': 1, 'name': 'Bremen Badgers', 'cup': 1, 'jersey': 'yetis', 'emblem': 'Rhino'},
  {'id': 2, 'name': 'The Extraordinarily Long Wanderers', 'cup': 1, 'jersey': 'rhinos', 'emblem': 'Rhino'},
];

Json _entry(int rank, String player) => {
  'rank': rank,
  'player': player,
  'team': 2,
  'value': 312,
  'text': '312',
  'matches': 7,
  'support': '7 matches, strike rate 151.2',
};

final _statistics = {
  'matches': 7,
  'boards': [
    for (final (id, title, group) in [('runs', 'Most runs', 'Batting'), ('wickets', 'Most wickets', 'Bowling')])
      {
        'id': id,
        'title': title,
        'group': group,
        'needs': 'At least 20 balls',
        'size': 4,
        'entries': [_entry(1, 'p1'), _entry(2, 'p2'), _entry(3, 'p3'), _entry(4, 'p4')],
      },
  ],
  'awards': [
    {'title': 'Player of the cup', 'joint': false, 'entry': _entry(1, 'p2')},
  ],
  'records': [
    {
      'title': 'Highest partnership',
      'text': '121',
      'team': 2,
      'players': ['p2', 'p3'],
    },
  ],
  'teamRecords': <Json>[],
  'teams': _teams,
};

Json _figures(int matches) => {
  'matches': matches,
  'points': 412,
  'catches': 3,
  'keeping': 0,
  'innings': matches,
  'runs': 312,
  'average': '52.0',
  'strikeRate': '151.2',
  'best': 88,
  'fifties': 3,
  'hundreds': 0,
  'sixes': 14,
  'fours': 30,
  'longestSix': {'metres': 104},
  'averageSix': '86',
  'bowled': 26,
  'wickets': 2,
  'economy': '8.1',
  'bowlingAverage': '17.5',
  'bestBowling': '2/14',
  'dotsBowled': 9,
  'maidens': 1,
  'directHits': 1,
  'assistedRunOuts': 1,
  'stumpings': 0,
  'runsIn': [100, 112, 100],
  'ballsIn': [60, 80, 66],
  'againstPace': {'runs': 200, 'balls': 130, 'outs': 4},
  'againstSpin': {'runs': 112, 'balls': 76, 'outs': 2},
  'bowledIn': [6, 12, 8],
  'concededIn': [8, 15, 12],
  'wicketsIn': [0, 1, 1],
  'toLeftHanded': {'balls': 10, 'conceded': 14, 'wickets': 0},
  'toRightHanded': {'balls': 16, 'conceded': 21, 'wickets': 2},
};

final _career = {
  'player': 'p2',
  'figures': _figures(7),
  'cups': [
    {
      'id': 1,
      'name': 'Granite Cup 1',
      'team': 2,
      'price': 1250,
      'figures': _figures(7),
      'places': [
        {'id': 'runs', 'title': 'Most runs', 'rank': 1, 'text': '312'},
      ],
      'champion': true,
      'trophies': [
        {'title': 'Player of the cup', 'text': '412 points', 'team': 2, 'joint': false},
      ],
      'matches': [
        {
          'stage': 'league',
          'round': 1,
          'rival': 1,
          'won': true,
          'awards': ['player'],
          'batted': true,
          'out': false,
          'runs': 88,
          'balls': 51,
          'bowled': 12,
          'wickets': 2,
          'conceded': 14,
          'catches': 1,
          'points': 140,
        },
      ],
    },
  ],
  'teams': _teams,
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

  Future<Session> show(WidgetTester tester, Widget page, {FakeApi? api, double text = 1}) async {
    tester.view
      ..physicalSize = const Size(720, 1280)
      ..devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final s = session(api ?? FakeApi());
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: page),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    return s;
  }

  FakeApi served() => FakeApi({
    'GET /v1/cups?limit=50': (_) => {'cups': <Json>[], 'more': false},
    'GET /v1/matches': (_) => {'matches': <Json>[]},
    'GET /v1/season': (_) => {'season': null},
    'GET /v1/statistics': (_) => _statistics,
    'GET /v1/statistics?board=runs': (_) => _statistics,
    'GET /v1/records': (_) => {'champions': <Json>[], 'managers': <Json>[]},
    'GET /v1/players/p2/career': (_) => _career,
    'GET /v1/players/p3/career': (_) => {'figures': _figures(0), 'cups': <Json>[], 'teams': <Json>[]},
  });

  group('a sheet', () {
    Widget page() => Scaffold(
      body: Builder(
        builder: (c) => TextButton(onPressed: () => showPlayer(c, pool['p1']!), child: const Text('open')),
      ),
    );
    double top(WidgetTester tester) => tester.getTopLeft(find.byType(ListView)).dy;

    Future<double> open(WidgetTester tester) async {
      await show(tester, page());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return top(tester);
    }

    testWidgets('follows the finger down and back up, also from inside its list', (tester) async {
      final place = await open(tester);
      final finger = await tester.startGesture(const Offset(180, 300));
      await finger.moveBy(const Offset(0, 30));
      await finger.moveBy(const Offset(0, 100));
      await tester.pump();
      expect(top(tester), closeTo(place + 115, 20));
      await finger.moveBy(const Offset(0, -70));
      await tester.pump();
      expect(top(tester), closeTo(place + 45, 20));
      await tester.pump(const Duration(milliseconds: 200));
      await finger.up();
      await tester.pumpAndSettle();
      expect(top(tester), place);
    });

    testWidgets('can be caught on its way out', (tester) async {
      final place = await open(tester);
      await tester.fling(find.byType(ListView), const Offset(0, 200), 2000);
      await tester.pump(const Duration(milliseconds: 60));
      expect(top(tester), greaterThan(place));
      final finger = await tester.startGesture(Offset(180, top(tester) + 40));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ListView), findsOneWidget);
      await finger.moveBy(const Offset(0, -40));
      await finger.moveBy(const Offset(0, -300));
      await finger.up();
      await tester.pumpAndSettle();
      expect(top(tester), closeTo(place, 1));
    });

    testWidgets('closes when it is thrown down, and with the back button', (tester) async {
      await open(tester);
      await tester.fling(find.byType(ListView), const Offset(0, 200), 2000);
      await tester.pumpAndSettle();
      expect(find.byType(ListView), findsNothing);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ListView), findsNothing);
      expect(find.text('open').hitTestable(), findsOneWidget);
    });
  });

  testWidgets('sections follow the finger; the first one gives way to the menu', (tester) async {
    await show(tester, const Frame(), api: served());
    final frame = tester.state<FrameState>(find.byType(Frame))..go(Place.statistics);
    await tester.pumpAndSettle();
    expect(find.text('Most runs'), findsOneWidget);
    await tester.drag(find.text('Most runs'), const Offset(-250, 0));
    await tester.pumpAndSettle();
    expect(find.text('Most wickets').hitTestable(), findsOneWidget);
    expect(frame.menu.value, 0);
    await tester.drag(find.text('Most wickets'), const Offset(250, 0));
    await tester.pumpAndSettle();
    expect(find.text('Most runs').hitTestable(), findsOneWidget);
    expect(frame.menu.value, 0);
    await tester.drag(find.text('Most runs'), const Offset(250, 0));
    await tester.pumpAndSettle();
    expect(frame.menu.value, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an empty page has its word in the middle of what is left, and a failed one in the same place', (tester) async {
    Future<Offset> middle(Widget page, Type drawn) async {
      await show(tester, page);
      final word = tester.getRect(find.byType(Nothing)), room = tester.getRect(find.byType(drawn));
      expect(word.center.dx, 180);
      return word.center - room.center;
    }

    final empty = await middle(const SandList('none', [Nothing('No headlines yet', 'They come.')]), EmptyList);
    final failed = await middle(Beach(child: Blank('No answer.', retry: () {})), Blank);
    expect(empty.dy, closeTo(-8, 1), reason: 'the padding of a list is 8 above and 24 below');
    expect(failed.dy, closeTo(empty.dy, 1));

    await show(tester, const SandList('some', [SizedBox(height: 200), Nothing('No match yet', null)]));
    expect(tester.getRect(find.byType(Nothing)).top, greaterThan(200));
    await tester.pumpWidget(const SizedBox());
  });

  group('while a page loads', () {
    double seen(WidgetTester tester, String says) =>
        tester.widget<FadeTransition>(find.ancestor(of: find.text(says), matching: find.byType(FadeTransition)).first).opacity.value;
    const beach = Beach(child: Loading('Loading the cups', [Pale.list]));
    Future<void> put(WidgetTester tester, Widget page) => tester.pumpWidget(MaterialApp(theme: theme, home: page));

    testWidgets('nothing shows for a quick answer, and the next step of the same page goes on without a gap', (tester) async {
      await put(tester, beach);
      await tester.pump(const Duration(milliseconds: 280));
      expect(seen(tester, 'Loading the cups'), 0);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pump(const Duration(milliseconds: 250));
      expect(seen(tester, 'Loading the cups'), 1);

      await put(tester, const SandList('next', [SizedBox(height: 200, child: Loading.rows('Loading the table'))]));
      expect(seen(tester, 'Loading the table'), 1);

      await put(tester, const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
      await put(tester, beach);
      expect(seen(tester, 'Loading the cups'), 0);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('it stands still without animations', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      await show(tester, beach);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(seen(tester, 'Loading the cups'), 1);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the sand is where the scene of the page will end', (tester) async {
      double sand() => tester.getTopLeft(find.byType(Shore)).dy;
      await show(tester, const Beach(child: Loading('Loading the match', [Pale.list], scene: 162)));
      final before = sand();
      await show(tester, Coast('match', refresh: null, scene: (_, _) => const SizedBox(height: 162), sand: const [SizedBox(height: 50)]));
      expect(sand(), before);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the sand of the statistics stays where it is when the best three and the best eleven come', (tester) async {
      double sand() => tester.getTopLeft(find.byType(Shore)).dy;
      for (final tab in ['Batting', 'Records']) {
        final gate = Completer<Json>();
        await show(tester, const StatisticsPage(), api: FakeApi({'GET /v1/statistics': (_) => gate.future}));
        await tester.tap(find.text(tab));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(LoadingWords), findsOneWidget);
        final before = sand();
        gate.complete({
          ..._statistics,
          // Every letter of the test font is as wide as it is high.
          'inventedPlayers': [
            for (var i = 0; i < 11; i++) {'id': 'x$i', 'name': i.isEven ? 'Ada' : 'Ada Moss'},
          ],
          'bestTeam': [for (var i = 0; i < 11; i++) 'x$i'],
        });
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(LoadingWords), findsNothing);
        expect(sand(), before, reason: tab);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  testWidgets('the calendar shows each day whole in the largest letters', (tester) async {
    await show(
      tester,
      Builder(
        builder: (context) => FilledButton(onPressed: () => pickWhen(context), child: const Text('When')),
      ),
      text: 2,
    );
    await tester.tap(find.text('When'));
    await tester.pumpAndSettle();
    final calendar = find.byType(CalendarDatePicker), one = tester.getSize(find.descendant(of: calendar, matching: find.text('1')));
    for (var day = 10; day <= 28; day++) {
      final figure = find.descendant(of: calendar, matching: find.text('$day'));
      expect(tester.getSize(figure).height, one.height, reason: '$day has broken into two lines');
    }
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('a choice fits its longest figure in, and tells what is touched', (tester) async {
    final touched = <int>[];
    await show(
      tester,
      OnSand(
        child: Center(child: SizedBox(width: 296, child: Segments(const ['30', '45', '60', '90', '120'], const {1}, touched.add))),
      ),
      text: 2,
    );
    final fields = [for (final e in find.byType(InkWell).evaluate()) tester.getRect(find.byWidget(e.widget))];
    final figures = [
      for (final n in const ['30', '45', '60', '90', '120']) tester.getRect(find.text(n)),
    ];
    for (final (i, figure) in figures.indexed) {
      expect(figure.left, greaterThan(fields[i].left));
      expect(figure.right, lessThan(fields[i].right));
      expect(figure.height, figures.first.height);
    }
    await tester.tap(find.text('120'));
    expect(touched, [4]);
  });

  for (final text in [1.0, 2.0]) {
    testWidgets('the names of a row have one size, and it moves only when they would get too small, text x$text', (tester) async {
      const few = ['Scorecard', 'Analysis', 'Commentary', 'Shots'], long = ['The Extraordinarily Long Wanderers', 'Bremen Badgers United'];
      for (final names in [few, long]) {
        for (final row in [
          NameBar(names),
          Segments(names, {names.length - 1}, (_) {}),
        ]) {
          await show(
            tester,
            OnSand(
              child: Center(
                child: SizedBox(
                  width: 328,
                  child: DefaultTabController(length: names.length, child: row),
                ),
              ),
            ),
            text: text,
          );
          final all = [for (final name in names) tester.renderObject<RenderParagraph>(find.text(name))];
          final size = all.first.textScaler.scale(14);
          expect(size, greaterThanOrEqualTo(14));
          for (final one in all) {
            expect(one.textScaler.scale(14), size);
            expect(one.getMaxIntrinsicWidth(double.infinity), lessThanOrEqualTo(one.size.width + 0.1));
          }
          final along = tester.state<ScrollableState>(find.byType(Scrollable)).position;
          expect(along.maxScrollExtent, names == few ? 0 : greaterThan(0));
          // What is chosen is in sight.
          if (row is Segments) expect(tester.getRect(find.text(names.last)).left, lessThan(tester.getRect(find.byWidget(row)).right));
        }
      }
    });
  }

  testWidgets('each day of the match dates is wide enough for a thumb on the smallest phone', (tester) async {
    final room = Room(session(FakeApi()).api, DeadLink(), 1, me: 1)..receive(cupMessage());
    await show(tester, DatesPage(room), text: 2);
    final days = find.descendant(of: find.byWidgetPredicate((w) => w is Segments && w.several), matching: find.byType(InkWell));
    expect(days, findsNWidgets(7));
    for (final e in days.evaluate()) {
      expect(e.size!.width, closeTo(44, 0.01));
      expect(e.size!.height, greaterThanOrEqualTo(44));
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a name without room gets shorter and then dots, but never smaller', (tester) async {
    const names = ['Venkata Narasimharajan', 'Narasimharajan'];
    Future<Rect> at(double width, String shown) async {
      await show(
        tester,
        OnSand(
          child: Center(
            child: SizedBox(
              width: width,
              child: const Align(widthFactor: 1, heightFactor: 1, child: Fits(names, TextStyle(fontSize: 15))),
            ),
          ),
        ),
      );
      return tester.getRect(find.text(shown));
    }

    final whole = await at(340, names.first), last = await at(240, names.last), cut = await at(60, names.last);
    expect([last.height, cut.height], [whole.height, whole.height]);
    expect(cut.width, lessThanOrEqualTo(60));
  });

  testWidgets('home asks again when what lay on top of it is gone, unless it has just asked', (tester) async {
    var asked = 0, now = 0;
    final cup = {
      'GET /v1/cups?limit=50': (_) {
        asked++;
        return {'cups': <Json>[], 'more': false};
      },
      'GET /v1/matches': (_) => {'matches': <Json>[]},
      'GET /v1/season': (_) => {'season': null},
    };
    await show(tester, const Frame(), api: FakeApi(cup)..held.clock = () => now);
    await tester.pumpAndSettle();
    expect(asked, 1);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).last);
    for (final (later, times) in [(0, 1), (60000, 2)]) {
      for (var i = 0; i < 2; i++) {
        navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold())).ignore();
        await tester.pumpAndSettle();
      }
      now += later;
      expect(asked, 1);
      navigator.popUntil((r) => r.isFirst);
      await tester.pumpAndSettle();
      expect(asked, times);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a player who is sold leaves while the next one is there at once', (tester) async {
    final s = await show(tester, const CupPage(CupLink(1)));
    final room = (s.link as DeadLink).watcher as Room;
    room.receive(cupMessage(auction: lot(price: 200, leader: 2, next: 220)));
    await tester.pump(const Duration(seconds: 1));
    final blocks = find.byType(ShirtBack);
    final names = find.descendant(
      of: find.ancestor(of: blocks, matching: find.byType(Row)),
      matching: find.text(pool['p1']!.name),
    );
    expect(names, findsOneWidget);
    room.receive({
      'type': 'auction',
      'cup': 1,
      'version': 6,
      'auction': lot(player: 'p3')..['coming'] = ['p2'],
      'purses': <Json>[],
      'results': [
        {'player': 'p1', 'team': 2, 'price': 200, 'round': 0},
      ],
      'you': you(),
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(blocks, findsNWidgets(2));
    expect(names, findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(blocks, findsOneWidget);
    expect(names, findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the sections of a cup follow the finger', (tester) async {
    final s = await show(tester, const CupPage(CupLink(1)));
    ((s.link as DeadLink).watcher as Room).receive(cupMessage(auction: lot(price: 200, leader: 2, next: 220)));
    await tester.pump();
    await tester.dragFrom(const Offset(300, 300), const Offset(-250, 0));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(FinderBar).hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  for (final ranks in const [
    [1],
    [1, 1],
    [1, 1, 3],
    [1, 2, 3],
  ]) {
    testWidgets('the best stand as high as their ranks $ranks', (tester) async {
      final board = {
        ...(_statistics['boards'] as List).first as Json,
        'size': ranks.length,
        'entries': [for (final (i, rank) in ranks.indexed) _entry(rank, 'p${i + 1}')],
      };
      final api = FakeApi({
        'GET /v1/statistics': (_) => {
          ..._statistics,
          'boards': [board],
        },
        'GET /v1/records': (_) => {'champions': <Json>[], 'managers': <Json>[]},
      });
      await show(tester, const Frame(), api: api);
      tester.state<FrameState>(find.byType(Frame)).go(Place.statistics);
      await tester.pumpAndSettle();
      final tops = [
        for (final (i, rank) in ranks.indexed)
          tester.getTopLeft(find.bySemanticsLabel(RegExp('^Rank $rank, ${pool['p${i + 1}']!.name},'))).dy,
      ];
      for (var i = 1; i < ranks.length; i++) {
        expect(tops[i], ranks[i] == ranks[i - 1] ? tops[i - 1] : greaterThan(tops[i - 1]));
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('a cup without a next match says so, and at the end who won it', (tester) async {
    final s = await show(tester, const CupPage(CupLink(1)));
    final room = (s.link as DeadLink).watcher as Room;
    Json message(int version, String status, int? champion) {
      final message = cupMessage(version: version, status: status, me: you(auction: false));
      (message['state'] as Json).addAll({'fixtures': <Json>[], 'table': <Json>[], 'champion': champion});
      return message;
    }

    room.receive(message(5, 'playoffs', null));
    await tester.pumpAndSettle();
    expect(find.text('No next match'), findsOneWidget);
    room.receive(message(6, 'finished', 3));
    await tester.pumpAndSettle();
    expect(find.text('Hampi Chariots are champions'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  for (final text in [1.0, 2.0]) {
    testWidgets('boards, records and careers, text x$text', (tester) async {
      await show(tester, const Frame(), api: served(), text: text);
      tester.state<FrameState>(find.byType(Frame)).go(Place.statistics);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('All 4 players'), 150, scrollable: find.byType(Scrollable).hitTestable().last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('All 4 players'));
      await tester.pumpAndSettle();
      expect(find.text('At least 20 balls'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      for (final id in ['p2', 'p3']) {
        await show(tester, CareerPage(pool[id]!), api: served(), text: text);
        if (text == 2) {
          final name = tester.getRect(find.text(pool[id]!.name).first);
          final career = tester.getRect(find.byType(CareerPage));
          expect(name.width, greaterThan(career.width * 0.85), reason: 'the shirt leaves the full line for the name');
        }
        await tester.drag(find.byWidgetPredicate((w) => w is ScrollView), const Offset(0, -1500));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a season lists what is drawn, the latest first, and a group opens, text x$text', (tester) async {
      Json group(int id, String name, String status) => {
        'id': id,
        'name': name,
        'status': status,
        'teams': _teams,
        'table': [
          for (final t in _teams.reversed) {'team': t['id'], 'played': 0},
        ],
      };
      Json stage(int n, List<Json> drawn) => {'stage': n, 'groups': 2, 'on': 2, 'teams': 4, 'drawn': drawn};
      final season = {
        'number': 3, 'teams': 4, 'weeks': 5, 'champion': null, 'playoffs': null, //
        'stages': [
          stage(1, [group(1, 'Season 3, group A', 'finished'), group(2, 'Season 3, group B', 'finished')]),
          stage(2, [group(3, 'Season 3, group C', 'league')]),
          stage(3, []),
        ],
      };
      await show(
        tester,
        const SeasonPart(),
        api: FakeApi({
          'GET /v1/season': (_) => {'season': season},
        }),
        text: text,
      );
      await tester.pumpAndSettle();
      expect(find.text('Playoffs'), findsOneWidget);
      expect(find.text('Stage 3'), findsOneWidget);
      final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
      final now = find.text('${_teams.last['name']} in the lead, playing');
      await tester.scrollUntilVisible(now, 100, scrollable: list);
      await tester.scrollUntilVisible(find.text('Group B'), 100, scrollable: list);
      expect(find.text('Won by ${_teams.last['name']}'), findsWidgets);
      await tester.ensureVisible(find.text('Group B'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Group B'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(CupPage), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the Commissioner is asked before a team is removed, and nobody else sees the tools, text x$text', (tester) async {
      final season = {
        'id': 9, 'number': 3, 'status': 'running', 'timesVersion': 4, 'teams': 2, 'weeks': 5, 'champion': null, 'playoffs': null, //
        'stages': [
          {
            'stage': 1, 'groups': 1, 'on': 1, 'teams': 2, //
            'drawn': [
              {
                'id': 1,
                'name': 'Season 3, group A',
                'status': 'league',
                'teams': [
                  for (final (i, t) in _teams.indexed) {...t, 'owned': 70 + i, 'manager': 'asha', 'removed': false},
                ],
                'table': [
                  for (final t in _teams) {'team': t['id'], 'played': 1},
                ],
              },
            ],
          },
        ],
      };
      for (final manages in [false, true]) {
        final api = FakeApi({
          'GET /v1/season': (_) => {
            'season': season,
            'you': manages
                ? {
                    'manage': true,
                    'entrants': 2,
                    'start': {'allowed': false, 'reason': 'Season 3 is still played.'},
                  }
                : null,
          },
          'POST /v1/admin/seasons/9/stages/1/move': (_) => <String, dynamic>{},
          'DELETE /v1/admin/seasons/9/teams/70': (_) => <String, dynamic>{},
        });
        await show(
          tester,
          const Scaffold(body: SeasonPart()),
          api: api,
          text: text,
        );
        await tester.pumpAndSettle();
        final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;
        if (!manages) {
          await tester.drag(list, const Offset(0, -3000));
          await tester.pumpAndSettle();
          expect(find.text('Commissioner'), findsNothing);
          await tester.pumpWidget(const SizedBox());
          continue;
        }
        Future<void> touch(FinderBase<Element> what) async {
          await tester.ensureVisible(what);
          await tester.pumpAndSettle();
          await tester.tap(what);
          await tester.pumpAndSettle();
        }

        await tester.scrollUntilVisible(find.text('Commissioner'), 150, scrollable: list);
        expect(find.text('Move stage'), findsNothing);
        await touch(find.text('Commissioner'));
        await touch(find.text('Move stage'));
        expect(api.asked, contains(isA<(String, Json?)>().having((a) => a.$2, 'body', {'hours': 24, 'timesVersion': 4})));

        // What is said about the stage goes before it covers the next button.
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();

        bool removed() => api.asked.any((a) => a.$1.startsWith('DELETE'));
        await touch(find.text('Choose a team').last);
        await touch(find.text('Bremen Badgers').last);
        await touch(find.text('Remove team').last);
        expect(find.text('Remove Bremen Badgers?'), findsOneWidget);
        await touch(find.text('Cancel'));
        expect(removed(), isFalse);
        await touch(find.text('Remove team').last);
        await touch(find.text('Remove team').last);
        expect(removed(), isTrue);
      }
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the statistics of a season are asked for by its number, without the champions, text x$text', (tester) async {
      final api = FakeApi({'GET /v1/seasons/9/statistics': (_) => _statistics});
      await show(tester, const SeasonStatistics({'id': 9, 'number': 3, 'status': 'running', 'champion': null}), api: api, text: text);
      await tester.pumpAndSettle();
      expect(find.text('Season 3 statistics'), findsOneWidget);
      expect(find.text('Most runs'), findsOneWidget);
      expect(find.widgetWithText(Tab, 'Titles'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the best three players stand on the rocks and not again in the list, text x$text', (tester) async {
      final best = Player(player('p9', name: 'Tarin Velakoor'));
      final s = await show(tester, const SizedBox(), api: served(), text: text);
      s.pool = [...pool.values, best];
      await tester.pumpWidget(
        SessionScope(
          session: s,
          child: MaterialApp(
            theme: theme,
            home: const Material(child: PoolPart()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (text == 1) {
        expect(find.byType(Podium), findsOneWidget);
        expect(find.byType(PlayerRow), findsNWidgets(s.pool.length - 3));
        final semantics = tester.ensureSemantics();
        await tester.tap(find.bySemanticsLabel('Search and sort'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Velakoor');
        await tester.pumpAndSettle();
        semantics.dispose();
        expect(find.byType(PlayerRow), findsOneWidget);
        expect(tester.testTextInput.isVisible, isTrue);
      }
      expect(find.byType(Podium), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a player is there without the career, and with it stands beside the average, text x$text', (tester) async {
      final semantics = tester.ensureSemantics();
      final bat = {
        for (final r in const ['timing', 'power', 'pace', 'spin', 'rotation', 'defence']) r: 41,
      };
      final average = {
        'bat': bat, 'bowl': null, 'composure': 42, 'leadership': 43, //
        'fielding': {'catching': 44, 'ground': 45, 'keeping': 46},
      };
      for (final (api, marks) in [
        (FakeApi(), findsNothing),
        (
          FakeApi({
            'GET /v1/players/p2/career': (_) => {..._career, 'average': average},
          }),
          findsWidgets,
        ),
      ]) {
        await show(
          tester,
          Scaffold(
            body: Builder(
              builder: (c) => TextButton(onPressed: () => showPlayer(c, pool['p2']!), child: const Text('open')),
            ),
          ),
          api: api,
          text: text,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.text(pool['p2']!.name), findsOneWidget);
        await tester.drag(find.byType(ListView), const Offset(0, -350));
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel(RegExp('average 41')), marks);
        await tester.pumpWidget(const SizedBox());
      }
      semantics.dispose();
    });

    testWidgets('a cup played for two teams names both, and fair play is the average of a match, text x$text', (tester) async {
      final Json cup = (_career['cups']! as List).single;
      final api = FakeApi({
        'GET /v1/players/p2/career': (_) => {
          ..._career,
          'cups': [
            cup,
            {...cup, 'team': 1},
          ],
        },
        'GET /v1/statistics': (_) => {
          ..._statistics,
          'fairPlay': [
            {'rank': 1, 'team': 2, 'captain': 'p2', 'matches': 4, 'points': 39, 'incidents': 2, 'pointsLost': 1},
          ],
        },
        'GET /v1/records': (_) => {'champions': <Json>[], 'managers': <Json>[]},
      });
      await show(tester, CareerPage(pool['p2']!), api: api, text: text);
      await tester.tap(find.text('Every cup'));
      await tester.pumpAndSettle();
      for (final t in _teams) {
        expect(find.text('Granite Cup 1, ${t['name']}'), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
      await show(tester, const StatisticsPage(), api: api, text: text);
      await tester.ensureVisible(find.widgetWithText(Tab, 'Records'));
      await tester.tap(find.widgetWithText(Tab, 'Records'));
      await tester.pumpAndSettle();
      expect(find.text('9.75'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a finished cup names what each team won, and a match opens with its awards, text x$text', (tester) async {
      final message = cupMessage(status: 'finished', me: you(auction: false), teams: [team(1, 'Bremen Badgers'), team(2, 'Harbour Hawks')]);
      (message['state'] as Json)['fixtures'] = [
        {
          'id': 5,
          'stage': 'league',
          'round': 3,
          'slot': 'night',
          'home': 1,
          'away': 2,
          'host': 1,
          'ground': 'Harbour End',
          'pitch': 'flat', //
          'strip': null, 'startsAt': null, 'proposal': null, 'startedAt': null, 'match': 12, 'result': null, //
        },
      ];
      final api = FakeApi({
        'GET /v1/cups/1/statistics': (_) => {
          ..._statistics,
          'matchAwards': [
            {'fixture': 5, 'playerOfTheMatch': 'p3', 'batter': 'p3', 'bowler': '', 'fielder': '', 'mostPoints': 'p1'},
          ],
        },
      });
      final r = Room(api, DeadLink(), 1, me: 1)..receive(message);
      await show(tester, CupStatistics(r), api: api, text: text);
      await tester.ensureVisible(find.widgetWithText(Tab, 'Records'));
      await tester.tap(find.widgetWithText(Tab, 'Records'));
      await tester.pumpAndSettle();
      final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable().last;
      await tester.scrollUntilVisible(find.text('Awards by team'), 100, scrollable: list);
      final match = find.text('Bremen Badgers and Harbour Hawks');
      await tester.scrollUntilVisible(match, 100, scrollable: list);
      await tester.ensureVisible(match);
      await tester.pumpAndSettle();
      await tester.tap(match);
      await tester.pumpAndSettle();
      expect(find.text('Best batter'), findsOneWidget);
      expect(find.text('Best bowler'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      r.dispose();
    });

    testWidgets('players side by side, text x$text', (tester) async {
      await show(tester, const Frame(), api: served(), text: text);
      tester.state<FrameState>(find.byType(Frame)).go(Place.friendly);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.widgetWithText(Tab, 'Players'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Tab, 'Players'));
      await tester.pumpAndSettle();
      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel(Player.kinds.first));
      await tester.pumpAndSettle();
      expect(find.byType(PlayerRow), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Search and sort'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'nobody of this name');
      await tester.pumpAndSettle();
      expect(find.byType(PlayerRow), findsNothing);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('fielding includes keeping only for keepers, and personality shows composure and leadership', () {
    expect(fieldingRatings(pool['p1']!).map((r) => r.$1), ['Catching', 'Ground']);
    expect(fieldingRatings(pool['p2']!).map((r) => r.$1), contains('Keeping'));
    final secondary = player('part-time', role: 'Batter');
    secondary['details']['fielding']['keeping'] = 48;
    expect(fieldingRatings(Player(secondary)), contains(('Keeping', 48)));
    expect(personalityRatings(pool['p1']!), [('Composure', 80), ('Leadership', 60)]);
  });

  test('players are in the order of what they are compared by, and those without it come last', () {
    final finder = Finder('Threat'), all = [...pool.values]..sort(finder.order);
    expect([for (final p in all) p.bowl != null], [true, true, false, false]);
    finder.kind = 1;
    expect(all.where(finder.fits).single.id, 'p2');
  });
}
