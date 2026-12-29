/// The menu, the pages it leads to, what the home page puts first, and pulling to refresh.
library;

import 'dart:async';

import 'package:cricket/api.dart';
import 'package:cricket/frame.dart';
import 'package:cricket/friendly.dart';
import 'package:cricket/legacy.dart';
import 'package:cricket/map.dart';
import 'package:cricket/menu.dart';
import 'package:cricket/models.dart';
import 'package:cricket/motion.dart';
import 'package:cricket/stumps.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket/session.dart';

import 'fixtures.dart';

Json _cup(int id, String name, {bool yours = false, int managers = 3}) => {
  'id': id,
  'name': name,
  'status': 'open',
  'organiser': 'rival',
  'size': 8,
  'managers': managers,
  'private': false,
  'organising': false,
  'team': yours ? {'id': 1, 'name': 'Bremen Badgers', 'jersey': 'yetis', 'emblem': 'Rhino'} : null,
};

Json _match(String status, {int side = 0, Json? result}) => {
  'id': 7,
  'status': status,
  'cup': null,
  'fixture': null,
  'host': 'The Extraordinarily Long Wanderers',
  'guest': 'Bremen Badgers',
  'side': side,
  'result': result,
  'createdAt': '2026-12-20T18:00:00Z',
};

Json _career({bool franchise = false, List<Json> tournaments = const [], int? immortal, List<String> can = const []}) => {
  'franchise': franchise
      ? {
          'name': 'Lantern Lane Larks',
          'jersey': 'grove',
          'emblem': 'Banyan',
          'division': 8,
          'bestDivision': 8,
          'season': 3,
          'title': 'The Challenger',
          'squad': <Json>[],
        }
      : null,
  'tournaments': tournaments,
  'current': {'glory': null, 'immortal': immortal},
  'crowns': <String>[],
  'waiting': {'division': 0, 'since': null, 'champions': 0, 'championsSince': null},
  'you': {
    for (final a in can) a: {'allowed': true, 'reason': ''},
  },
};

Json _fixture(int id, String against, {String? waitingFor, int? match, Json? result}) => {
  'id': id,
  'cup': {'id': 1, 'name': 'Sunday Cup', 'competition': null},
  'stage': 'league',
  'round': id,
  'slot': 'day',
  'startsAt': '2026-12-28T14:00:00Z',
  'team': {'name': 'Bremen Badgers', 'jersey': 'yetis', 'emblem': 'Rhino'},
  'against': against,
  'home': true,
  'match': match,
  'waitingFor': waitingFor,
  'result': result,
};

FakeApi _api({
  List<Json> cups = const [],
  List<Json> matches = const [],
  List<Json> toPlay = const [],
  List<Json> results = const [],
  Json? career,
}) => FakeApi({
  'GET /v1/gullyverse': (_) => career ?? _career(),
  'GET /v1/me/fixtures': (_) => {'fixtures': toPlay, 'cups': <Json>[]},
  'GET /v1/me/results': (_) => {'results': results, 'more': false},
  'GET /v1/cups?limit=50': (_) => {'cups': cups, 'more': false},
  'GET /v1/matches': (_) => {'matches': matches},
  'GET /v1/season': (_) => {'season': null},
  'GET /v1/statistics': (_) => {'boards': <Json>[], 'teams': <Json>[]},
});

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

  Future<void> show(WidgetTester tester, Api api, {double text = 1, Widget page = const Frame()}) async {
    tester.view
      ..physicalSize = const Size(720, 1280)
      ..devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      SessionScope(
        session: session(api),
        child: MaterialApp(theme: theme, home: page),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  for (final text in [1.0, 2.0]) {
    testWidgets('every place in the menu opens, text x$text', (tester) async {
      await show(tester, _api(), text: text);
      final frame = tester.state<FrameState>(find.byType(Frame));
      for (final p in Place.values) {
        await tester.tap(find.byTooltip('Open the menu').hitTestable());
        await tester.pumpAndSettle();
        final way = find.descendant(
          of: find.byType(Menu),
          matching: p == Place.bug
              ? find.byTooltip(p.label)
              : find.byWidgetPredicate((w) => w is Press && (w.label ?? '').startsWith(p == Place.gullyverse ? 'Immortal.' : p.label)),
        );
        await tester.ensureVisible(way);
        await tester.pumpAndSettle();
        await tester.tap(way);
        await tester.pumpAndSettle();
        expect(find.byTooltip('Open the menu').hitTestable(), findsOneWidget, reason: p.label);
        expect(find.byWidget(p.page).hitTestable(), findsOneWidget);
        if (p == Place.gullyverse) expect(frame.chosen.part, 1);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('the menu follows the finger, back closes it, and a screen reader finds its rows', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, _api());
    final frame = tester.state<FrameState>(find.byType(Frame));
    final finger = await tester.startGesture(const Offset(100, 500));
    await finger.moveBy(const Offset(30, 0));
    await finger.moveBy(const Offset(120, 0));
    await tester.pump();
    expect(frame.menu.value, inExclusiveRange(0.3, 0.6));
    await finger.moveBy(const Offset(-110, 0));
    await tester.pump();
    expect(frame.menu.value, lessThan(0.2));
    await finger.moveBy(const Offset(200, 0));
    await finger.up();
    await tester.pumpAndSettle();
    expect(frame.menu.value, 1);
    for (final name in ['Friendly. Start or join a Gully Cup', 'Statistics and records', 'me, Account']) {
      expect(
        find.descendant(of: find.byType(Menu), matching: find.bySemanticsLabel(name)),
        findsOneWidget,
        reason: name,
      );
    }
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    expect(find.bySemanticsLabel('Close the menu'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(frame.menu.value, 0);
    await tester.pumpWidget(const SizedBox());
    semantics.dispose();
  });

  group('home puts first', () {
    testWidgets('a match being played', (tester) async {
      await show(tester, _api(matches: [_match('invited', side: 1), _match('playing')]), text: 2);
      expect(find.textContaining('Being played now'), findsOneWidget);
      expect(find.text('Go to the match'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
    testWidgets('your side first in that match, and marked, whoever invited', (tester) async {
      for (final (side, own, rival) in [
        (0, 'The Extraordinarily Long Wanderers', 'Bremen Badgers'),
        (1, 'Bremen Badgers', 'The Extraordinarily Long Wanderers'),
      ]) {
        await show(tester, _api(matches: [_match('playing', side: side)]));
        expect(find.text('You'), findsOneWidget);
        expect(tester.getCenter(find.text('You')).dy, closeTo(tester.getCenter(find.text(own)).dy, 4));
        expect(tester.getTopLeft(find.text(own)).dy, lessThan(tester.getTopLeft(find.text(rival)).dy));
        await tester.pumpWidget(const SizedBox());
      }
    });
    testWidgets('an invitation for you, but not one you sent', (tester) async {
      await show(tester, _api(matches: [_match('invited', side: 1)]));
      expect(find.text('The Extraordinarily Long Wanderers invites you'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await show(tester, _api(matches: [_match('invited')]));
      expect(find.text('See it'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
    testWidgets('nothing about a franchise to somebody without one', (tester) async {
      for (final cups in [
        <Json>[],
        [_cup(1, 'Sunday Cup', yours: true)],
      ]) {
        await show(tester, _api(cups: cups));
        expect(find.byType(FilledButton), findsOneWidget);
        expect(find.text('Your first match'), findsOneWidget);
        expect(find.textContaining('franchise'), findsNothing);
        expect(find.text('Climb ten divisions'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });
    testWidgets('the next season, once there is a franchise', (tester) async {
      await show(tester, _api(career: _career(franchise: true, can: ['enterSeason'])));
      // On the mountain and in the bar.
      expect(find.text('Season 3 is ready'), findsNWidgets(2));
      expect(find.widgetWithText(FilledButton, 'Enter'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
    testWidgets('an auction, before its cup has come', (tester) async {
      final crown = {'cup': 5, 'name': 'The Amberfell Crown', 'status': 'auction', 'mode': 'immortal', 'kind': 'region', 'champion': false};
      await show(
        tester,
        _api(
          career: _career(franchise: true, can: ['enterSeason'], tournaments: [crown], immortal: 5),
        ),
      );
      expect(find.widgetWithText(FilledButton, 'Bid now'), findsOneWidget);
      expect(find.text('The Amberfell Crown'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
    testWidgets('a match that is late or comes within a day, before the season, and none that is far off', (tester) async {
      for (final (days, first, times) in [(-1, 'Next: Hampi Chariots', 1), (30, 'Season 3 is ready', 2)]) {
        final match = _fixture(4, 'Hampi Chariots', waitingFor: 'you')
          ..['startsAt'] = DateTime.now().add(Duration(days: days)).toUtc().toIso8601String();
        await show(
          tester,
          _api(
            career: _career(franchise: true, can: ['enterSeason']),
            toPlay: [match],
          ),
        );
        expect(find.text(first), findsNWidgets(times));
        expect(find.byType(FilledButton), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });
    testWidgets('a quick match, when nothing waits', (tester) async {
      for (final text in [1.0, 2.0]) {
        await show(tester, _api(career: _career(franchise: true)), text: text);
        expect(find.text('Play a quick match'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Play'));
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(QuickPage).hitTestable(), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('the map', () {
    final regions = {
      for (final id in ['suryagarh', 'haritpur', 'rudrakot', 'mayavan', 'neelapur', 'veerabad', 'himadri', 'agnipath'])
        id: '${id[0].toUpperCase()}${id.substring(1)}',
    };
    FakeApi api(Json career) => _api(career: career)
      ..answers['GET /v1/gullyverse/world'] = (_) => {
        'regions': [
          for (final MapEntry(:key, :value) in regions.entries) {'id': key, 'name': value},
        ],
        'divisions': [for (var i = 1; i <= 10; i++) 'Tier $i'],
      };

    for (final text in [1.0, 2.0, 3.0]) {
      testWidgets('shows every region with its crown or its campaign, text x$text', (tester) async {
        final semantics = tester.ensureSemantics();
        final campaign = {
          'cup': 5,
          'name': 'The Thunder Cup',
          'status': 'league',
          'kind': 'region',
          'region': 'rudrakot',
          'champion': false,
          'mode': 'immortal',
        };
        final career = _career(franchise: true, tournaments: [campaign], immortal: 5)
          ..['crowns'] = ['suryagarh', 'veerabad']
          ..['franchise']['name'] = 'The Extraordinarily Long Lantern Larks';
        await show(tester, api(career), text: text);
        expect(find.text('2 of 8 crowns won'), findsOneWidget);
        for (final name in regions.values) {
          expect(find.text(name), findsOneWidget);
        }
        expect(find.bySemanticsLabel('Suryagarh, crown won'), findsOneWidget);
        expect(find.bySemanticsLabel('Rudrakot, campaign on now'), findsOneWidget);
        expect(find.text('On now'), findsOneWidget);
        await tester.ensureVisible(find.text('Friendly'));
        await tester.pumpWidget(const SizedBox());
        semantics.dispose();
      });
    }

    testWidgets('the shirt climbs and a new crown falls once, from what was seen before', (tester) async {
      final career = _career(franchise: true)..['crowns'] = ['suryagarh', 'veerabad'];
      final s = session(api(career))
        ..seen = {
          'user': 1,
          'division': 10,
          'crowns': ['suryagarh'],
        };
      Future<void> open() async {
        await tester.pumpWidget(
          SessionScope(
            session: s,
            child: MaterialApp(theme: theme, home: const Frame()),
          ),
        );
        for (var i = 0; i < 4; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump();
        }
      }

      double shirt() => tester.getTopLeft(find.descendant(of: find.byType(Climber), matching: find.byType(Shirt))).dy;
      double crown() => tester.getTopLeft(find.byType(Crown).last).dy;
      await open();
      await tester.pump(const Duration(milliseconds: 100));
      final (low, high) = (shirt(), crown());
      await tester.pumpAndSettle();
      expect(shirt(), lessThan(low));
      expect(crown(), greaterThan(high + 50));
      expect(s.seen, {
        'user': 1,
        'division': 8,
        'crowns': ['suryagarh', 'veerabad'],
      });
      final there = shirt();
      await tester.pumpWidget(const SizedBox());
      await open();
      expect(shirt(), there);
      await tester.pumpWidget(const SizedBox());
    });

    test('its words can be read', () {
      expect(contrast(Shade.dark, const Color(0xfff08a4e)), greaterThan(4.5));
      expect(contrast(Tone.onNight, const Color(0xff1d778e)), greaterThan(4.5));
      expect(contrast(Shade.dark, Chart.sand), greaterThan(4.5));
      expect(contrast(const Color(0xffcfe3ec), Shade.dark), greaterThan(4.5));
    });
  });

  test('the stumps can be seen on every ground', () {
    for (final ground in [Tone.bg, Shade.dark, Shade.dark2, Tone.dangerFill, ...sunset]) {
      expect(contrast(stumpsOn(ground), ground), greaterThan(4.5), reason: '$ground');
    }
  });

  group('pulling', () {
    late Completer<void> answer;
    late int asked;
    Widget page() => Scaffold(
      body: Pull(() {
        asked++;
        return (answer = Completer()).future;
      }, child: ListView(children: [for (var i = 0; i < 30; i++) ListTile(title: Text('Row $i'))])),
    );
    double top(WidgetTester tester) => tester.getTopLeft(find.byType(ListView)).dy;
    setUp(() => asked = 0);

    testWidgets('half way asks nothing, and the page follows the finger back up', (tester) async {
      await show(tester, _api(), page: page());
      final finger = await tester.startGesture(const Offset(180, 200));
      await finger.moveBy(const Offset(0, 20));
      await finger.moveBy(const Offset(0, 60));
      await tester.pump();
      expect(top(tester), closeTo(60, 21));
      await finger.moveBy(const Offset(0, -30));
      await tester.pump();
      expect(top(tester), closeTo(30, 21));
      await finger.up();
      await tester.pumpAndSettle();
      expect(top(tester), 0);
      expect(asked, 0);
    });

    testWidgets('a page behind the status bar comes down past it, and any other as far as ever', (tester) async {
      // 52 on the screen of these tests, which has two pixels to each.
      tester.view.viewPadding = tester.view.padding = const FakeViewPadding(top: 104);
      addTearDown(tester.view.reset);
      for (final behind in [true, false]) {
        await show(
          tester,
          _api(),
          page: Scaffold(
            extendBodyBehindAppBar: behind,
            appBar: AppBar(toolbarHeight: 64),
            body: Pull(
              () => (answer = Completer()).future,
              child: ListView(padding: EdgeInsets.zero, children: const [SizedBox(height: 2000)]),
            ),
          ),
        );
        final rest = top(tester);
        expect(rest, behind ? 0 : 116);
        await tester.drag(find.byType(ListView), const Offset(0, 400));
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        expect(top(tester) - rest, closeTo(behind ? 52 + 72 : 72, 1));
        answer.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();
        expect(top(tester), rest);
      }
    });

    testWidgets('far enough asks once, also with a second pull while the first one runs', (tester) async {
      await show(tester, _api(), page: page());
      await tester.drag(find.byType(ListView), const Offset(0, 200));
      await tester.pump();
      expect(asked, 1);
      await tester.pump(const Duration(seconds: 2));
      expect(top(tester), greaterThan(50));
      await tester.drag(find.byType(ListView), const Offset(0, 200));
      await tester.pump(const Duration(seconds: 1));
      expect(asked, 1);
      answer.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(top(tester), 0);
      await tester.drag(find.byType(ListView), const Offset(0, 200));
      await tester.pump();
      expect(asked, 2);
      answer.completeError(const NoAnswer());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(SnackBar), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(top(tester), 0);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
