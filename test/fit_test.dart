/// The whole map is seen at once on every usual phone, at home and in the first open, and has one size in both.
library;

import 'package:cricket/api.dart';
import 'package:cricket/first.dart';
import 'package:cricket/first_parts.dart';
import 'package:cricket/frame.dart';
import 'package:cricket/map.dart';
import 'package:cricket/models.dart';
import 'package:cricket/session.dart';
import 'package:cricket/settings.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/update.dart';
import 'package:cricket/widgets.dart';
import 'package:cricket/world.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

typedef _Phone = ({double wide, double high, double top, double bottom});

const _phones = <_Phone>[
  (wide: 411.4, high: 914.3, top: 52, bottom: 24),
  (wide: 390, high: 844, top: 47, bottom: 34),
  (wide: 360, high: 800, top: 24, bottom: 48),
  (wide: 360, high: 740, top: 24, bottom: 48),
  (wide: 412, high: 915, top: 24, bottom: 24),
  (wide: 430, high: 932, top: 59, bottom: 34),
];
const _Phone _low = (wide: 360, high: 640, top: 24, bottom: 48);

class _Server {
  Json? franchise = {'name': 'Lantern Lane Larks', 'jersey': 'grove', 'emblem': 'Banyan'};
  bool lost = false, bar = true;
  int asked = 0, division = 10;

  /// Of a match being played.
  (String, String)? teams;

  dynamic _say(dynamic answer) => lost ? throw const NoAnswer() : answer;

  Json get _career => {
    'franchise': franchise == null
        ? null
        : {...franchise!, 'id': 1, 'division': division, 'bestDivision': division, 'season': 1, 'squad': <Json>[]},
    'tournaments': <Json>[],
    'current': {'glory': null, 'immortal': null},
    'crowns': <String>['haritpur'],
    'waiting': {'division': 0, 'since': null, 'champions': 0, 'championsSince': null},
    'you': {
      'enterSeason': {'allowed': bar},
    },
  };

  late final api = FakeApi({
    'POST /v1/sign-in/app': (_) => {
      'user': {'id': 9, 'name': 'nila'},
    },
    'GET /v1/gullyverse': (_) {
      asked++;
      return _say(_career);
    },
    'GET /v1/gullyverse/world': (_) => _say({
      'regions': [
        for (final r in untouched) {'id': r.id, 'name': r.name, 'pitch': 'green', 'climate': 2, 'philosophy': 'Spin Dynasty'},
      ],
      'divisions': [for (var i = 1; i <= 10; i++) 'Tier $i'],
    }),
    'GET /v1/cups?limit=50': (_) => _say({'cups': <Json>[], 'more': false}),
    'GET /v1/matches': (_) => {
      'matches': [
        if (teams case (final host, final guest)?)
          {
            'id': 2,
            'status': 'playing',
            'cup': null,
            'fixture': null,
            'host': host,
            'guest': guest,
            'side': 0,
            'result': null,
            'createdAt': '2026-12-20T18:00:00Z',
          },
      ],
    },
    'GET /v1/inbox': (_) => {'unread': 0},
    'GET /v1/players': (_) => {'players': <Json>[], 'sets': <String>[]},
    'PUT /v1/gullyverse/franchise': (body) {
      franchise = body;
      return _career;
    },
  });
}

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

  Future<Session> show(WidgetTester tester, _Phone phone, _Server server, {bool known = true}) async {
    final edge = FakeViewPadding(top: phone.top * 2, bottom: phone.bottom * 2);
    tester.view
      ..physicalSize = Size(phone.wide, phone.high) * 2
      ..devicePixelRatio = 2
      ..viewPadding = edge
      ..padding = edge;
    addTearDown(tester.view.reset);
    final s = session(server.api);
    if (!known) s.user = null;
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: known ? const Frame() : const Entry()),
      ),
    );
    await tester.pumpAndSettle();
    return s;
  }

  Future<void> end(WidgetTester tester, Session s) async {
    s
      ..user = null
      ..link.close();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 12));
  }

  Finder on(Finder what) => find.descendant(of: find.byType(WorldMap), matching: what);
  double scale(WidgetTester tester) => tester.widget<Units>(find.byType(Units)).scale;

  /// Nothing to scroll, and every part between the buttons and [below].
  void fits(WidgetTester tester, _Phone phone, double below) {
    expect(tester.state<ScrollableState>(on(find.byType(Scrollable)).first).position.maxScrollExtent, 0);
    expect(tester.getRect(on(find.text('Glory'))).top, greaterThanOrEqualTo(phone.top + 56));
    for (final r in untouched) {
      final name = tester.getRect(on(find.text(r.name)));
      expect(name.bottom, lessThan(below), reason: r.name);
      expect(name.height, greaterThan(13), reason: r.name);
      final target = tester.getSize(find.ancestor(of: on(find.text(r.name)), matching: find.byType(Tap)).first);
      expect(target.shortestSide, greaterThanOrEqualTo(48), reason: r.name);
    }
    final friendly = find.byWidgetPredicate((w) => w is Image && w.image is AssetImage && '${w.image}'.contains('friendly'));
    expect(tester.getRect(on(friendly)).bottom, lessThanOrEqualTo(below));
    expect(tester.getRect(on(find.text('Friendly'))).bottom, lessThan(below));
  }

  /// Where the bar of the home page begins.
  double bar(WidgetTester tester) =>
      tester.getRect(find.byWidgetPredicate((w) => w is Container && w.decoration == card && w.margin != null)).top;

  for (final phone in [..._phones, _low]) {
    for (final text in [1.0, 1.3]) {
      testWidgets('home while a match is on, ${phone.wide} x ${phone.high}, text x$text', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = text;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        for (final teams in [('Host', 'Guest'), ('The Extraordinarily Long Wanderers', 'Another Rather Long Name')]) {
          final s = await show(
            tester,
            phone,
            _Server()
              ..teams = teams
              ..division = 6,
          );
          expect(find.text('Go to the match'), findsOneWidget);
          fits(tester, phone, bar(tester));
          await end(tester, s);
        }
      });
    }
  }

  for (final phone in [..._phones, _low]) {
    testWidgets('home tells of a new version until that is closed, ${phone.wide} x ${phone.high}', (tester) async {
      Updates.news.value = const Release('nightly-2026-12-24', 2, '- Faster\n- Louder', 1, '', '');
      addTearDown(() => Updates.news.value = null);
      final s = await show(tester, phone, _Server()), told = find.text('Version nightly-2026-12-24 is out').hitTestable();
      expect(told, findsOneWidget);
      fits(tester, phone, tester.getRect(find.byType(NewVersion)).top);
      await tester.tap(find.text("What's new"));
      await tester.pumpAndSettle();
      expect(find.text('• Faster\n• Louder').hitTestable(), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();
      expect(tester.widget<SettingsPage>(find.byType(SettingsPage)).updates, isTrue);
      expect(told, findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(told, findsNothing);
      fits(tester, phone, bar(tester));
      await end(tester, s);
    });
  }

  testWidgets('home says once what an update brought', (tester) async {
    Updates.brought.value = const [Release('0.2.0', 2, '- Faster', 1, '', ''), Release('0.1.0', 1, '- Louder', 1, '', '')];
    addTearDown(() => Updates.brought.value = []);
    final s = await show(tester, _phones.first, _Server());
    expect(find.text('Update'), findsNothing);
    fits(tester, _phones.first, tester.getRect(find.byType(NewVersion)).top);
    await tester.tap(find.text('Updated to 0.2.0'));
    await tester.pumpAndSettle();
    expect(find.text('• Louder').hitTestable(), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Updated to 0.2.0'), findsNothing);
    await end(tester, s);
  });

  testWidgets('home tells of no new version while a match is on', (tester) async {
    Updates.news.value = const Release('0.1.0', 2, '', 1, '', '');
    addTearDown(() => Updates.news.value = null);
    final s = await show(tester, _phones.first, _Server()..teams = ('Host', 'Guest'));
    expect(find.text('Go to the match'), findsOneWidget);
    expect(find.text('Version 0.1.0 is out'), findsNothing);
    await end(tester, s);
  });

  testWidgets('home on a low phone, without a franchise, and the first open there', (tester) async {
    final s = await show(tester, _low, _Server()..franchise = null);
    fits(tester, _low, bar(tester));
    await end(tester, s);
    final first = await show(tester, _low, _Server()..franchise = null, known: false);
    fits(tester, _low, tester.getRect(find.descendant(of: find.byType(PanelCard), matching: find.byType(Container)).first).top);
    await end(tester, first);
  });

  for (final phone in _phones) {
    final name = '${phone.wide} x ${phone.high}';

    testWidgets('home, with something to do, without and with a notice, $name', (tester) async {
      final server = _Server(), s = await show(tester, phone, server);
      fits(tester, phone, bar(tester));
      final size = scale(tester);

      // Pulled up it stays where it is, pulled down it asks again.
      final there = tester.getRect(on(find.text('Friendly')));
      final finger = await tester.startGesture(const Offset(180, 400));
      await finger.moveBy(const Offset(0, -60));
      await finger.moveBy(const Offset(0, -60));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.getRect(on(find.text('Friendly'))), there);
      expect(on(find.byType(StretchingOverscrollIndicator)), findsNothing);
      await finger.up();
      await tester.pumpAndSettle();
      final asked = server.asked;
      server.lost = true;
      await tester.timedDragFrom(const Offset(180, 300), const Offset(0, 260), const Duration(milliseconds: 300));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(server.asked, asked + 1);
      final mine = tester.state<FrameState>(find.byType(Frame)).mine;
      mine.session.api.held.forget();
      await mine.load();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(on(find.byType(Notice)), findsOneWidget);
      fits(tester, phone, bar(tester));
      await end(tester, s);

      final idle = await show(tester, phone, _Server()..bar = false);
      expect(find.text('Play a quick match'), findsOneWidget);
      fits(tester, phone, bar(tester));
      expect(scale(tester), size);
      await end(tester, idle);
    });

    testWidgets('the first open has the size of home all the way, $name', (tester) async {
      final server = _Server()..franchise = null, s = await show(tester, phone, server, known: false);
      Future<void> tap(String button) async {
        await tester.tap(find.widgetWithText(FilledButton, button));
        await tester.pumpAndSettle();
      }

      final panel = find.descendant(of: find.byType(PanelCard), matching: find.byType(Container)).first;
      fits(tester, phone, tester.getRect(panel).top);
      final size = scale(tester), start = tester.getRect(on(find.text('Haritpur')));
      // A closer look and back changes nothing.
      await tester.tapAt(start.center - const Offset(0, 40));
      await tester.pumpAndSettle();
      expect(scale(tester), size);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap('Sign in');
      expect(scale(tester), size);
      await tester.enterText(find.byType(TextField).first, 'nila');
      await tester.enterText(find.byType(TextField).last, 'long enough');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pump();
      for (var i = 0; i < 20 && find.byType(WorldMap).evaluate().length < 2; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      // Both maps have one size and one mountain. At home the islands only move down, into the room the panel leaves.
      void below(Rect now) {
        expect((now.left, now.right, now.height), (start.left, start.right, start.height));
        expect(now.top, inInclusiveRange(start.top, start.top + 30));
      }

      await tester.pump(const Duration(milliseconds: 100));
      final both = on(find.text('Haritpur'));
      expect(both, findsNWidgets(2));
      for (final i in [0, 1]) {
        below(tester.getRect(both.at(i)));
      }
      expect(tester.getRect(on(find.text('Glory')).first), tester.getRect(on(find.text('Glory')).last));
      expect(tester.widgetList<Units>(find.byType(Units)).map((u) => u.scale), everyElement(size));
      await tester.pumpAndSettle();
      expect(find.byType(FirstPage), findsNothing);
      expect(find.text('Your first match'), findsOneWidget);
      expect(scale(tester), size);
      below(tester.getRect(on(find.text('Haritpur'))));
      await end(tester, s);
    });
  }

  testWidgets('a screen too low for it scrolls, with the map as wide as the page', (tester) async {
    final s = await show(tester, (wide: 360, high: 520, top: 24, bottom: 48), _Server());
    expect(scale(tester), 360 / 390);
    expect(tester.state<ScrollableState>(on(find.byType(Scrollable)).first).position.maxScrollExtent, greaterThan(0));
    await end(tester, s);
  });
}
