/// Looking at each way to play in the first open, from one to the other, turned round half way, and the short look at home.
library;

import 'dart:ui' as ui;

import 'package:cricket/first.dart';
import 'package:cricket/first_parts.dart';
import 'package:cricket/frame.dart';
import 'package:cricket/gullyverse.dart';
import 'package:cricket/immortal.dart';
import 'package:cricket/models.dart';
import 'package:cricket/session.dart';
import 'package:cricket/spotlight.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/world.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

final _page = GlobalKey();

FakeApi _api(List<String> asked) => FakeApi({
  'GET /v1/gullyverse': (_) {
    asked.add('career');
    return {
      'franchise': {
        'name': 'Lantern Lane Larks',
        'jersey': 'grove',
        'emblem': 'Banyan',
        'id': 1,
        'division': 8,
        'bestDivision': 8,
        'season': 1,
        'title': 'The Challenger',
        'region': 'mayavan',
        'slogan': 'One more over',
        'philosophy': 'Spin Dynasty',
        'pitch': 'flat',
        'ground': 'Lantern Lane',
        'climate': 1,
        'backupJersey': 'outlaws',
        'foundedAt': '2026-12-01T10:00:00Z',
        'squad': <Json>[],
      },
      'tournaments': <Json>[],
      'current': {'glory': null, 'immortal': null},
      'crowns': <String>[],
      'waiting': {'division': 0, 'since': null, 'champions': 0, 'championsSince': null},
      'you': <String, dynamic>{},
    };
  },
  'GET /v1/gullyverse/world': (_) => {
    'regions': [
      for (final r in untouched)
        {
          'id': r.id,
          'name': r.name,
          for (final word in ['tournament', 'champion', 'manager', 'personality', 'philosophy', 'slogan', 'crown', 'culture', 'history'])
            word: 'The $word',
          'pitch': 'flat',
          'climate': 1,
          'contenders': ['Dawn Chargers'],
        },
    ],
    'divisions': [for (var i = 1; i <= 10; i++) 'Tier $i'],
    'philosophies': ['Spin Dynasty'],
    'difficulties': ['contender'],
    for (final n in ['groupSize', 'up', 'down', 'championsLeast', 'contract', 'retiresAt', 'sloganLeast', 'sloganMost', 'purse']) n: 8,
    for (final n in ['squadLeast', 'squadMost', 'divisionMatches', 'regionMatches', 'lastMatches']) n: 8,
  },
  'GET /v1/cups?limit=50': (_) => {'cups': <Json>[], 'more': false},
  'GET /v1/inbox': (_) => {'unread': 0},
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

  Future<Session> show(
    WidgetTester tester, {
    Size size = const Size(411.4, 914.3),
    double text = 1,
    bool still = false,
    bool home = false,
    List<String>? asked,
  }) async {
    const edge = FakeViewPadding(top: 96, bottom: 48);
    tester.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2
      ..viewPadding = edge
      ..padding = edge;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    if (still) tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final s = session(_api(asked ?? []));
    if (!home) s.user = null;
    await tester.pumpWidget(
      RepaintBoundary(
        key: _page,
        child: SessionScope(
          session: s,
          child: MaterialApp(theme: theme, home: home ? const Frame() : const Entry()),
        ),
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

  Finder word(String text) => find.descendant(of: find.byType(WorldMap), matching: find.text(text));
  SpotlightState light(WidgetTester tester) => tester.state(find.byType(Spotlight, skipOffstage: false));
  Rect mountain(WidgetTester tester) => light(tester).place((Mode.glory, null), onScreen: true)!;

  Future<void> tap(WidgetTester tester, String text, [double up = 0]) async {
    await tester.tapAt(tester.getCenter(word(text)) - Offset(0, up));
    await tester.pump();
  }

  /// How bright the brightest point within [what] is, from 0 to 1.
  Future<double> bright(WidgetTester tester, Rect what) async {
    late double most;
    await tester.runAsync(() async {
      final image = await (_page.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      most = 0;
      for (var y = what.top.ceil(); y < what.bottom; y++) {
        for (var x = what.left.ceil(); x < what.right && x < image.width; x++) {
          final at = (y * image.width + x) * 4;
          final here = Color.fromARGB(255, bytes.getUint8(at), bytes.getUint8(at + 1), bytes.getUint8(at + 2)).computeLuminance();
          if (here > most) most = here;
        }
      }
      image.dispose();
    });
    return most;
  }

  for (final size in const [Size(411.4, 914.3), Size(360, 740)]) {
    testWidgets('each way to play is seen whole and bright, the others dark, $size', (tester) async {
      final s = await show(tester, size: size);
      final whole = mountain(tester);
      for (final (tapped, up, sentence, shown, dark) in [
        ('Glory', 0.0, 'Take your franchise up ten divisions', ['Glory', 'Climb ten divisions'], 'Rudrakot'),
        ('Immortal', 0.0, 'Eight regions', ['Immortal', 'Eight crowns to win', for (final r in untouched) r.name], 'Climb ten divisions'),
        ('Haritpur', 40.0, 'Eight regions', ['Haritpur'], 'Himadri'),
        ('Friendly', 0.0, 'Play a cup with your friends', ['Friendly', 'Cups with your friends'], 'Immortal'),
      ]) {
        await tap(tester, tapped, up);
        await tester.pumpAndSettle();
        // Once alive, it rests.
        expect(tester.hasRunningAnimations, isFalse);
        expect(find.textContaining(sentence), findsOneWidget);
        final panel = tester.getRect(find.descendant(of: find.byType(PanelCard), matching: find.byType(Container)).first);
        for (final text in shown) {
          final at = tester.getRect(word(text));
          expect(at.left, greaterThanOrEqualTo(0), reason: text);
          expect(at.right, lessThanOrEqualTo(size.width), reason: text);
          expect(at.top, greaterThan(48), reason: text);
          expect(at.bottom, lessThan(panel.top), reason: text);
        }
        // The title is white on the sea, or dark on a sky that then has to be this bright for 4.5:1.
        expect(await bright(tester, tester.getRect(word(tapped))), greaterThan(tapped == 'Glory' ? 0.4 : 0.85), reason: tapped);
        // What the panel does not cover below Glory is where the light falls off.
        expect(
          await bright(tester, tester.getRect(word(dark)).intersect(Offset.zero & size)),
          lessThan(tapped == 'Glory' ? 0.65 : 0.2),
          reason: dark,
        );
        expect(
          tester
              .state<ScrollableState>(find.descendant(of: find.byType(WorldMap), matching: find.byType(Scrollable)).first)
              .position
              .maxScrollExtent,
          0,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(mountain(tester), whole);
        expect(find.text('Buy your players at auction and win the world.'), findsOneWidget);
      }
      expect(await bright(tester, tester.getRect(word('Immortal'))), greaterThan(0.85));
      await end(tester, s);
    });
  }

  testWidgets('from one to the other it goes straight, and turns round where it is', (tester) async {
    final s = await show(tester);
    final whole = mountain(tester);
    await tap(tester, 'Haritpur', 40);
    await tester.pumpAndSettle();
    final near = mountain(tester);
    expect(near.width, greaterThan(whole.width * 1.5));
    // Sideways to the next, never out to the whole map.
    await tap(tester, 'Rudrakot', 60);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(mountain(tester).width, moreOrLessEquals(near.width, epsilon: 0.5));
    }
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(PanelCard), matching: find.text('Rudrakot')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump();
    var last = mountain(tester);
    void smooth() {
      final now = mountain(tester);
      expect((now.topLeft - last.topLeft).distance, lessThan(80));
      last = now;
    }

    Future<void> some(int frames) async {
      for (var i = 0; i < frames; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        smooth();
      }
    }

    await some(12);
    final half = mountain(tester);
    expect(half.width, allOf(greaterThan(whole.width + 5), lessThan(near.width - 5)));
    light(tester).look((Mode.glory, null));
    smooth();
    await some(10);
    light(tester).look((Mode.friendly, null));
    smooth();
    await some(10);
    light(tester).home();
    await some(40);
    await tester.pumpAndSettle();
    expect(mountain(tester), whole);
    await end(tester, s);
  });

  testWidgets('a tap on the dark, on the same again or on the arrow leads back', (tester) async {
    final s = await show(tester);
    final whole = mountain(tester);
    for (final back in <Future<void> Function()>[
      () => tester.tapAt(Offset(2, mountain(tester).bottom + 90)),
      () => tap(tester, 'Immortal'),
      () => tester.tap(find.byTooltip('Back')),
    ]) {
      await tap(tester, 'Immortal');
      await tester.pumpAndSettle();
      expect(find.textContaining('Eight regions'), findsOneWidget);
      await back();
      await tester.pumpAndSettle();
      expect(find.textContaining('Eight regions'), findsNothing);
      expect(mountain(tester), whole);
    }
    await end(tester, s);
  });

  testWidgets('the map is not built again while the camera moves', (tester) async {
    final s = await show(tester);
    await tap(tester, 'Glory');
    await tester.pump(const Duration(milliseconds: 16));
    final map = tester.widget(find.byType(WorldMap)),
        scroll = tester.widget(find.descendant(of: find.byType(WorldMap), matching: find.byType(SingleChildScrollView)));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.widget(find.byType(WorldMap)), same(map));
      expect(tester.widget(find.descendant(of: find.byType(WorldMap), matching: find.byType(SingleChildScrollView))), same(scroll));
    }
    await tester.pumpAndSettle();
    await end(tester, s);
  });

  testWidgets('without animations it only goes dark, at once', (tester) async {
    final s = await show(tester, still: true);
    final whole = mountain(tester);
    await tap(tester, 'Immortal');
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(mountain(tester), whole);
    expect(await bright(tester, tester.getRect(word('Climb ten divisions'))), lessThan(0.2));
    expect(await bright(tester, tester.getRect(word('Immortal'))), greaterThan(0.85));
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(await bright(tester, tester.getRect(word('Immortal'))), greaterThan(0.85));
    expect(tester.hasRunningAnimations, isFalse);
    await end(tester, s);
  });

  for (final text in [2.0, 3.0]) {
    testWidgets('large text scrolls to what was tapped, x$text', (tester) async {
      final s = await show(tester, text: text);
      for (final name in ['Glory', 'Friendly']) {
        await Scrollable.ensureVisible(tester.element(word(name)), alignment: 0.4);
        await tester.pumpAndSettle();
        await tap(tester, name);
        await tester.pumpAndSettle();
        final at = tester.getRect(word(name)), panel = tester.getRect(find.byType(PanelCard));
        expect(find.descendant(of: find.byType(PanelCard), matching: find.text(name)), findsOneWidget);
        expect(at.top, greaterThan(48));
        expect(at.top, lessThan(panel.top));
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      await end(tester, s);
    });
  }

  testWidgets('at home the page is there and loads at the tap, and the map is whole again after it', (tester) async {
    final asked = <String>[], s = await show(tester, home: true, asked: asked);
    final whole = mountain(tester);
    for (final name in ['Glory', 'Immortal']) {
      final before = asked.length;
      s.api.held.forget();
      await tap(tester, name);
      expect(find.byType(GullyversePage), findsOneWidget);
      expect(asked.length, greaterThan(before));
      await tester.pump(const Duration(milliseconds: 80));
      expect(mountain(tester).width, greaterThan(whole.width));
      await tester.pumpAndSettle();
      expect(find.byType(WorldMap), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(mountain(tester), whole);
    }
    // Nothing of theirs is on there, so it leads to the choice between the two ways to play.
    await tap(tester, 'Haritpur', 40);
    await tester.pump();
    expect(find.byType(ImmortalChoice), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ImmortalChoice), findsNothing);
    expect(mountain(tester), whole);
    await end(tester, s);
  });
}
