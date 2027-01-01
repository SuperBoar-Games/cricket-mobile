/// A quick match: the team set up before it starts, the rows of the order under the finger, the plan of the bowlers, and how a
/// running match is found again.
library;

import 'package:cricket/api.dart';
import 'package:cricket/frame.dart';
import 'package:cricket/friendly.dart';
import 'package:cricket/models.dart';
import 'package:cricket/movable.dart';
import 'package:cricket/my_matches.dart';
import 'package:cricket/scene.dart';
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart' hide pool;

/// Fourteen of each squad: a0 to a13, b0 to b13, c0 to c13.
final _pool = {
  for (final squad in ['a', 'b', 'c'])
    for (var i = 0; i < 14; i++)
      '$squad$i': Player(player('$squad$i', name: 'Man $squad$i', role: i < 5 ? 'Batter' : 'Bowler', overseas: false)),
};

Json _squad(String id) => {
  'id': id, 'name': 'Squad $id', 'jersey': 'mantas', 'players': [for (var i = 0; i < 14; i++) '$id$i'], //
  'sheet': {
    'xi': [for (var i = 0; i < 11; i++) '$id$i'],
    'leaders': {'captain': '${id}1', 'vice': '${id}2', 'keeper': '${id}0'},
    'bowlers': [for (var i = 0; i < 20; i++) ''],
    'impact': <String>[], 'substitute': '', //
    'tactics': {
      'bat': [2, 2, 2], 'bowl': [255, 255, 255], //
      'fields': [
        for (var i = 0; i < 3; i++)
          {
            for (final kind in ['pace', 'spin'])
              kind: ['slip1', 'point', 'cover', 'midOff', 'midOn', 'midwicket', 'squareLeg', 'deepCover', 'deepSquare'],
          },
      ],
    },
  },
};

Json _match(int id, String status, {int side = 0, Json? result}) => {
  'id': id, 'status': status, 'cup': null, 'fixture': null, 'host': 'Host $id', 'guest': 'Guest $id', 'side': side, //
  'result': result, 'createdAt': '2026-12-24T18:02:07.632Z', 'competition': null,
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

  Future<Session> show(WidgetTester tester, Api api, Widget page, {Size size = const Size(390, 844)}) async {
    tester.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final s = session(api)..players = _pool;
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: page),
      ),
    );
    await tester.pumpAndSettle();
    return s;
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  group('a new match', () {
    late FakeApi api;
    setUp(
      () => api = FakeApi({
        'GET /v1/matches/squads': (_) => {
          'squads': [
            for (final id in ['a', 'b', 'c']) _squad(id),
          ],
        },
        'POST /v1/matches': (_) => {'id': 5},
      }),
    );
    Json sent() => api.asked.lastWhere((a) => a.$1 == 'POST /v1/matches').$2!;
    Finder shirt(String id) => find.bySemanticsLabel('Squad $id').first;

    /// The page of the match that opens is never at rest.
    Future<void> start(WidgetTester tester, String button) async {
      await tester.tap(find.text(button));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    /// Takes the fourth batter out and the first reserve in, and saves.
    Future<void> change(WidgetTester tester, String squad) async {
      await tap(tester, find.text('Set up your team'));
      expect(find.text('Your usual eleven'), findsOneWidget);
      await tap(tester, find.byTooltip('Drop Man ${squad}3'));
      await tap(tester, find.text('Man ${squad}11'));
      await tap(tester, find.text('Save team'));
    }

    for (final text in [1.0, 2.0]) {
      testWidgets('squad names use the phone text size and wrap into fewer columns, text x$text', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = text;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await show(tester, api, const QuickPage(), size: const Size(360, 640));
        final cards = find.byType(SquadShirts);
        Finder name(String id) => find.descendant(of: cards, matching: find.text('Squad $id'));
        final label = tester.renderObject<RenderParagraph>(name('c'));
        expect(label.textScaler.scale(label.text.style!.fontSize!), greaterThanOrEqualTo(13 * text));
        expect(label.didExceedMaxLines, isFalse);
        expect(tester.getTopLeft(name('c')).dy > tester.getTopLeft(name('a')).dy, text == 2);
        await tap(tester, name('c'));
        await start(tester, 'Start match');
        expect(sent()['squad'], 'c');
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('the way to the team is in sight on a small phone', (tester) async {
      await show(tester, api, const QuickPage(), size: const Size(360, 640));
      final way = tester.getRect(find.widgetWithText(FilledButton, 'Set up your team'));
      final start = tester.getRect(find.widgetWithText(FilledButton, 'Start match'));
      expect((way.top, way.size), (start.top, start.size), reason: 'side by side in the bar');
      expect(start.bottom, lessThan(640));
      expect(tester.getBottomLeft(find.text('Your usual eleven')).dy, lessThan(way.top));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('explains a missing opponent and retries loading squads', (tester) async {
      var count = 1;
      final incomplete = FakeApi({
        'GET /v1/matches/squads': (_) => {
          'squads': ['a', if (count >= 2) 'b'].map(_squad).toList(),
        },
      });
      await show(tester, incomplete, const QuickPage());
      expect(find.text('Quick matches are unavailable'), findsOneWidget);
      expect(find.text('Start match'), findsNothing);
      count = 2;
      await tap(tester, find.text('Try again'));
      expect(find.text('Quick matches are unavailable'), findsNothing);
      expect(find.text('Start match'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the bar leaves the field in sight above the keyboard, at large text too', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await show(tester, api, const QuickPage(), size: const Size(360, 640));
      await tester.tap(find.text('Person'));
      await tester.pump();
      await tester.showKeyboard(find.byType(TextField));
      tester.view.viewInsets = FakeViewPadding(bottom: 300 * tester.view.devicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final field = tester.getRect(find.byType(TextField)), bar = tester.getRect(find.byType(Night).last);
      expect(field.bottom, lessThanOrEqualTo(bar.top));
      expect(field.top, greaterThan(64));
      expect(find.text('Set up your team'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    for (final (width, text, rows) in [(430.0, 1.0, 1), (360.0, 1.0, 2), (360.0, 2.0, 2)]) {
      testWidgets('all five pitches remain readable and selectable at $width, text x$text', (tester) async {
        final semantics = tester.ensureSemantics();
        tester.platformDispatcher.textScaleFactorTestValue = text;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await show(tester, api, const QuickPage(), size: Size(width, 640));
        final cards = find.bySemanticsLabel(RegExp('^Pitch: '));
        expect(cards, findsNWidgets(5));
        await tester.ensureVisible(cards.first);
        await tester.pumpAndSettle();
        final at = [for (var i = 0; i < 5; i++) tester.getRect(cards.at(i))];
        expect({for (final r in at) r.top}, hasLength(rows));
        for (final r in at) {
          expect(r.left, greaterThanOrEqualTo(0));
          expect(r.right, lessThanOrEqualTo(width));
        }
        final name = tester.renderObject<RenderParagraph>(find.text('Crumbling'));
        expect(name.textScaler.scale(12), 12 * text);
        await tester.ensureVisible(cards.last);
        await tester.pumpAndSettle();
        await tester.tap(cards.last);
        await tester.pumpAndSettle();
        await start(tester, 'Start match');
        expect(sent()['pitch'], 'dry');
        await tester.pumpWidget(const SizedBox());
        semantics.dispose();
      });
    }

    testWidgets('is sent without a sheet when nothing was changed', (tester) async {
      await show(tester, api, const QuickPage());
      await start(tester, 'Start match');
      expect(sent(), {'squad': 'a', 'opponent': 'b'});
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('takes the sheet that was set up, and each team keeps its own', (tester) async {
      await show(tester, api, const QuickPage());
      await change(tester, 'a');
      expect(find.text('Changed by you'), findsOneWidget);
      await tap(tester, shirt('c'));
      expect(find.text('Your usual eleven'), findsOneWidget);
      await tap(tester, shirt('a'));
      expect(find.text('Changed by you'), findsOneWidget);
      await start(tester, 'Start match');
      expect(sent()['squad'], 'a');
      expect(sent()['sheet']['xi'], ['a0', 'a1', 'a2', for (var i = 4; i < 12; i++) 'a$i']);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('goes to a person with the sheet, without fields against batters of a squad', (tester) async {
      await show(tester, api, const QuickPage());
      await change(tester, 'a');
      await tap(tester, find.text('Person'));
      await tester.enterText(find.byType(TextField), 'milo');
      await tester.pumpAndSettle();
      expect(find.text('Changed by you'), findsOneWidget);
      await start(tester, 'Send invitation');
      expect((sent()['against'], sent()['opponent']), ('milo', null));
      expect(sent()['sheet']['xi'], hasLength(11));
      expect(sent()['sheet']['against'] ?? const <Json>[], isEmpty);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('needs eleven players', (tester) async {
      await show(tester, api, const QuickPage());
      await tap(tester, find.text('Set up your team'));
      await tap(tester, find.byTooltip('Drop Man a3'));
      await tap(tester, find.text('Save team'));
      expect(find.text('Pick 11 players first.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('has its bowlers planned by tap and by drag, within the rules', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester, api, const QuickPage());
      await tap(tester, find.text('Set up your team'));
      await tap(tester, find.text('Bowling'));
      expect(find.text('Man a0'), findsNothing, reason: 'neither the keeper nor a batter bowls');
      Finder over(int number, String man, String state) => find.bySemanticsLabel('Over $number, Man $man, $state');
      final from = tester.getCenter(over(1, 'a5', 'free')), to = tester.getCenter(over(6, 'a5', 'free'));
      await tester.timedDragFrom(from, to - from, const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      for (final n in [1, 3, 5]) {
        expect(over(n, 'a5', 'bowls it'), findsOneWidget);
        expect(over(n + 1, 'a5', 'closed'), findsOneWidget);
        expect(over(n, 'a6', 'given to another bowler'), findsOneWidget);
      }
      expect(find.text('3 of 4'), findsOneWidget);
      await tester.tap(over(2, 'a5', 'closed'));
      await tester.pumpAndSettle();
      expect(find.text('Never two overs in a row.'), findsOneWidget);
      await tester.tap(over(3, 'a6', 'given to another bowler'));
      await tester.pumpAndSettle();
      expect(over(3, 'a6', 'bowls it'), findsOneWidget);
      expect(find.text('2 of 4'), findsOneWidget);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('a row of the order', () {
    late List<String> order;
    late List<String> tapped;
    Future<void> rows(WidgetTester tester, {int most = 11}) async {
      order = [for (var i = 0; i < 6; i++) 'man $i'];
      tapped = [];
      await show(
        tester,
        FakeApi(),
        Scaffold(
          body: OnSand(
            child: StatefulBuilder(
              builder: (context, set) => ListView(
                children: [
                  Movable(
                    order: order,
                    others: [
                      for (var i = 0; i < 20; i++)
                        if (!order.contains('reserve $i')) 'reserve $i',
                    ],
                    most: most,
                    head: const Text('Batting order'),
                    between: const Text('Reserves'),
                    line: (id, place) => (
                      InkWell(
                        onTap: () => tapped.add(id),
                        child: SizedBox(height: 56, child: Text('${place == null ? '-' : place + 1} $id')),
                      ),
                      [IconButton(tooltip: 'Drop $id', icon: const Icon(Icons.close), onPressed: () => tapped.add('drop $id'))],
                    ),
                    move: (id, to) => set(() {
                      order.remove(id);
                      if (to != null) order.insert(to, id);
                    }),
                    swap: (id, place) => set(() => order[place] = id),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('large text keeps the order row above its controls at full width', (tester) async {
      tester.view
        ..physicalSize = const Size(360, 740)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await rows(tester);
      final name = tester.getRect(find.text('1 man 0'));
      final drop = tester.getRect(find.byTooltip('Drop man 0'));
      expect(name.width, greaterThan(320));
      expect(drop.top, greaterThanOrEqualTo(name.bottom));
      await tester.tap(find.byTooltip('Drop man 0'));
      expect(tapped, ['drop man 0']);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('moves after a hold anywhere on it, and its number changes on the way', (tester) async {
      await rows(tester);
      final finger = await tester.startGesture(tester.getCenter(find.text('1 man 0')));
      await tester.pump(const Duration(milliseconds: 300));
      for (var i = 0; i < 6; i++) {
        await finger.moveBy(const Offset(0, 20));
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('3 man 0'), findsWidgets);
      expect(find.text('1 man 1'), findsOneWidget);
      await finger.up();
      await tester.pumpAndSettle();
      expect(order.take(3), ['man 1', 'man 2', 'man 0']);
      expect(tapped, isEmpty);
    });

    testWidgets('lets a swipe scroll, and keeps its own taps', (tester) async {
      await rows(tester);
      await tester.tap(find.text('2 man 1'));
      await tester.tap(find.byTooltip('Drop man 2'));
      await tester.pumpAndSettle();
      expect(tapped, ['man 1', 'drop man 2']);
      final before = tester.getTopLeft(find.text('3 man 2')).dy;
      await tester.drag(find.text('3 man 2'), const Offset(0, -80));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('3 man 2')).dy, lessThan(before - 40));
      expect(order, [for (var i = 0; i < 6; i++) 'man $i']);
    });

    testWidgets('of a full order changes places with a reserve', (tester) async {
      await rows(tester, most: 6);
      final grip = find.byIcon(Icons.drag_handle).at(6);
      final way = tester.getCenter(find.text('3 man 2')).dy - tester.getCenter(grip).dy;
      final finger = await tester.startGesture(tester.getCenter(grip));
      for (var i = 0; i < 10; i++) {
        await finger.moveBy(Offset(0, way / 10));
        await tester.pump(const Duration(milliseconds: 40));
      }
      await finger.up();
      await tester.pumpAndSettle();
      expect(order, ['man 0', 'man 1', 'reserve 0', 'man 3', 'man 4', 'man 5']);
    });
  });

  group('a running match', () {
    late List<Json> matches;
    late FakeApi api;
    setUp(() {
      matches = [
        _match(1, 'finished', result: {'kind': 'won', 'text': 'Host 1 won by 4 runs', 'winner': 0, 'innings': <Json>[]}),
      ];
      api = FakeApi({
        'GET /v1/gullyverse': (_) => {
          'franchise': null, 'tournaments': <Json>[], 'current': {'glory': null, 'immortal': null}, 'crowns': <String>[], //
          'waiting': {'division': 0, 'since': null, 'champions': 0, 'championsSince': null}, 'you': <String, dynamic>{}, //
        },
        'GET /v1/cups?limit=50': (_) => {'cups': <Json>[], 'more': false},
        'GET /v1/me/fixtures': (_) => {'fixtures': <Json>[], 'cups': <Json>[]},
        'GET /v1/me/results': (_) => {'results': <Json>[], 'more': false},
        'GET /v1/matches': (_) => {'matches': matches},
      });
    });

    testWidgets('comes first on Home as soon as the link reports it or the app is back', (tester) async {
      final s = await show(tester, api, const Frame());
      expect(find.text('Go to the match'), findsNothing);
      matches = [...matches, _match(2, 'playing')];
      s.link.onMessage!(Message({}));
      await tester.pumpAndSettle();
      expect(find.textContaining('Being played now'), findsOneWidget);
      expect(find.text('Host 2'), findsOneWidget);
      expect(find.text('Guest 2'), findsOneWidget);
      matches = [_match(2, 'finished')];
      final now = api.held.clock();
      api.held.clock = () => now + 60000;
      s
        ..foreground(false)
        ..foreground(true);
      await tester.pumpAndSettle();
      expect(find.text('Go to the match'), findsNothing);
      s.link.close();
      await tester.pumpWidget(const SizedBox());
      // It gives up dialling only then.
      await tester.pump(const Duration(seconds: 11));
    });

    testWidgets('stands before the finished ones under Quick, also when it began after the page was seen', (tester) async {
      await show(tester, api, const Frame());
      final frame = tester.state<FrameState>(find.byType(Frame))..go(Place.matches);
      await tester.pumpAndSettle();
      await tap(tester, find.widgetWithText(Tab, 'Quick'));
      expect(find.byType(QuickMatch), findsOneWidget);
      frame.go(Place.home);
      await tester.pumpAndSettle();
      matches = [...matches, _match(2, 'playing')];
      final now = api.held.clock();
      api.held.clock = () => now + 60000;
      frame.go(Place.matches);
      await tester.pumpAndSettle();
      expect(find.byType(QuickMatch).hitTestable(), findsNWidgets(2));
      expect(tester.widget<QuickMatch>(find.byType(QuickMatch).hitTestable().first).match['id'], 2);
      expect(find.text('Go to the match').hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
