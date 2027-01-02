/// The menu on every usual phone: nothing scrolls, its words are those of the map, and moving it builds nothing again.
library;

import 'package:cricket/frame.dart';
import 'package:cricket/map.dart';
import 'package:cricket/menu.dart';
import 'package:cricket/models.dart';
import 'package:cricket/motion.dart';
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/world.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

FakeApi _api({bool franchise = true}) => FakeApi({
  'GET /v1/gullyverse': (_) => {
    'franchise': franchise
        ? {
            'name': 'The Extraordinarily Long Lantern Larks',
            'jersey': 'grove',
            'emblem': 'Banyan',
            'division': 8,
            'bestDivision': 8,
            'season': 3,
            'title': 'The Challenger',
            'squad': <Json>[],
          }
        : null,
    'tournaments': <Json>[],
    'current': {'glory': null, 'immortal': null},
    'crowns': franchise ? ['haritpur', 'mayavan'] : <String>[],
    'waiting': {'division': 0, 'since': null, 'champions': 0, 'championsSince': franchise ? '2026-12-20T10:00:00Z' : null},
    'you': <String, dynamic>{},
  },
  'GET /v1/gullyverse/world': (_) => {
    'regions': [
      for (final r in untouched) {'id': r.id, 'name': r.name},
    ],
    'divisions': [for (var i = 1; i <= 10; i++) 'Tier $i'],
  },
  'GET /v1/cups?limit=50': (_) => {'cups': <Json>[], 'more': false},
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

  Future<FrameState> show(
    WidgetTester tester,
    Size size, {
    double top = 24,
    double bottom = 48,
    double text = 1,
    bool franchise = true,
  }) async {
    final edge = FakeViewPadding(top: top * 2, bottom: bottom * 2);
    tester.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2
      ..viewPadding = edge
      ..padding = edge;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final s = session(_api(franchise: franchise));
    s.link.unread.value = 140;
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: const Frame()),
      ),
    );
    await tester.pumpAndSettle();
    final frame = tester.state<FrameState>(find.byType(Frame))..toggle();
    await tester.pumpAndSettle();
    return frame;
  }

  Finder inside(Finder what) => find.descendant(of: find.byType(Menu), matching: what);
  Finder press(String label) => inside(find.byWidgetPredicate((w) => w is Press && w.label == label));

  for (final (size, top, bottom) in const [
    (Size(411.4, 914.3), 52.0, 24.0),
    (Size(390, 844), 47.0, 34.0),
    (Size(360, 800), 24.0, 48.0),
    (Size(360, 740), 24.0, 48.0),
  ]) {
    for (final franchise in [true, false]) {
      testWidgets('nothing scrolls, $size, ${franchise ? 'with' : 'without'} a franchise', (tester) async {
        await show(tester, size, top: top, bottom: bottom, franchise: franchise);
        expect(tester.state<ScrollableState>(inside(find.byType(Scrollable)).first).position.maxScrollExtent, 0);
        expect(tester.getRect(inside(find.byTooltip('Settings'))).bottom, lessThanOrEqualTo(size.height - bottom));
        final cards = [
          for (final name in ['Glory. ', 'Immortal. ', 'Friendly. '])
            tester.getSize(inside(find.byWidgetPredicate((w) => w is Press && (w.label?.startsWith(name) ?? false)))),
        ];
        // The tests are built like the development app.
        expect(inside(find.text('Dev')), findsOneWidget);
        expect(cards.toSet(), hasLength(1));
        expect(cards.first.height, greaterThan(84));
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('the menu says what the map says, and asks nobody for a franchise', (tester) async {
    for (final (franchise, words) in [
      (true, ['Division 8\nRegistered for the Champions League', '2 of 8 crowns won', 'Start or join a Gully Cup']),
      (false, ['Climb ten divisions', 'Eight crowns to win', 'Start or join a Gully Cup']),
    ]) {
      await show(tester, const Size(411.4, 914.3), franchise: franchise);
      for (final text in words) {
        for (final line in text.split('\n')) {
          expect(find.descendant(of: find.byType(WorldMap), matching: find.text(line)), findsOneWidget);
        }
        expect(inside(find.text(text)), findsOneWidget);
      }
      expect(inside(find.textContaining('franchise')), findsNothing);
      expect(inside(find.text('Division 8')), franchise ? findsOneWidget : findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('with large text it scrolls, with one tile in a row', (tester) async {
    await show(tester, const Size(360, 740), text: 2);
    expect(tester.state<ScrollableState>(inside(find.byType(Scrollable)).first).position.maxScrollExtent, greaterThan(0));
    expect(tester.getTopLeft(press('Inbox, 140 unread')).dx, tester.getTopLeft(press('Home')).dx);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the place in front is marked in sand', (tester) async {
    final frame = await show(tester, const Size(411.4, 914.3));
    Color? of(String label) => tester.widget<Press>(press(label)).color;
    expect(of('Home'), Chart.sand);
    frame.go(Place.guide);
    await tester.pumpAndSettle();
    frame.toggle();
    await tester.pumpAndSettle();
    expect(of('Home'), isNot(Chart.sand));
    expect(of('How to play'), Chart.sand);
    // The parts of the friendly side are behind its card.
    for (final name in ['Players', 'Season']) {
      expect(inside(find.text(name)), findsNothing);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('moving it builds nothing again, and its cards trail one after the other', (tester) async {
    final frame = await show(tester, const Size(411.4, 914.3));
    final glory = inside(find.text('Glory')), friendly = inside(find.text('Friendly')), island = inside(find.byType(FriendlyIsland));
    final there = tester.getTopLeft(glory).dx, shown = tester.widget(island), art = tester.getTopLeft(island).dx;
    frame.menu.value = 0.5;
    await tester.pump();
    expect(tester.widget(island), same(shown));
    final behind = there - tester.getTopLeft(glory).dx;
    expect(behind, greaterThan(5));
    expect(there - tester.getTopLeft(friendly).dx, greaterThan(behind));
    expect(art - tester.getTopLeft(island).dx, lessThan(there - tester.getTopLeft(friendly).dx));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('without animations only the panel moves', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    final frame = await show(tester, const Size(411.4, 914.3));
    final glory = inside(find.text('Glory')), there = tester.getTopLeft(glory);
    frame.menu.value = 0.5;
    await tester.pump();
    expect(tester.getTopLeft(glory), there);
    await tester.pumpWidget(const SizedBox());
  });
}
