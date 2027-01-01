/// The name of the cup and the small words below it can be read on whatever sky is behind them, in every state of the auction
/// and on every part of the cup: the drawn colour of the words against the drawn colour of the sky.
library;

import 'dart:math';
import 'dart:ui' as ui;

import 'package:cricket/cup.dart';
import 'package:cricket/models.dart';
import 'package:cricket/room.dart';
import 'package:cricket/scene.dart';
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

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

  final states = <String, (Json auction, Json me)>{
    'no bid': (lot(), you()),
    'a bid': (lot(price: 200, leader: 2, next: 220), you()),
    'paused': (lot(paused: true), you()),
    'stopped by a problem': (lot(problem: 'Two squads are too small.'), you()),
    'watching': (lot(price: 200, leader: 2, next: 220), {...you(), 'team': null}),
    'a break': (lot(phase: 'break', player: null, next: null), you()),
    'waiting for the nominations': (lot(phase: 'nominating', player: null, round: 1, next: null), you(nominated: ['p2'])),
    'nominating by day': (lot(phase: 'nominating', player: null, round: 1, next: null), you(can: ['nominate'])),
    'the evening again': (lot(player: 'p3'), you()),
  };

  testWidgets('the head of the cup is readable in every state of the auction, on every part, and scrolled', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = session(FakeApi()), frame = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: frame,
        child: SessionScope(
          session: s,
          child: MaterialApp(theme: theme, home: const CupPage(CupLink(1))),
        ),
      ),
    );
    await tester.pump();
    final room = (s.link as DeadLink).watcher as Room;

    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    /// The least contrast of the words in the head, and whether they are cream.
    Future<(double, bool)> head() async {
      final headers = find.descendant(
        of: find.byType(ScenePage),
        matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.header == true),
      );
      // The bar is 64 high; the other headers stand on the page below it. Its buttons come with an empty title of their own.
      final words = find.descendant(of: headers, matching: find.byType(RichText)).evaluate().where((e) {
        final box = tester.getRect(find.byElementPredicate((x) => x == e));
        return box.bottom <= 64 && box.width > 0;
      }).toList();
      expect(words, hasLength(2), reason: 'the name and the small words');
      final boundary = frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final (pixels, wide) = (await tester.runAsync(() async {
        final image = await boundary.toImage();
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        return (bytes, image.width);
      }))!;
      var least = 21.0, cream = true;
      for (final e in words) {
        final box = tester.getRect(find.byElementPredicate((x) => x == e)), ink = ((e.widget as RichText).text as TextSpan).style!.color!;
        // Beside the words at both ends, where only the sky is.
        for (final x in [box.left - 4, box.right + 4]) {
          final at = (box.center.dy.round() * wide + x.round()) * 4;
          final sky = Color.fromARGB(255, pixels.getUint8(at), pixels.getUint8(at + 1), pixels.getUint8(at + 2));
          final light = [ink.computeLuminance(), sky.computeLuminance()]..sort();
          least = min(least, (light[1] + 0.05) / (light[0] + 0.05));
        }
        cream = cream && ink == Shade.cream;
      }
      return (least, cream);
    }

    var version = 5;
    for (final MapEntry(key: name, value: (auction, me)) in states.entries) {
      room.receive(cupMessage(version: version++, auction: auction, me: me));
      await settle();
      final day = name.contains('by day');
      for (final part in ['Players', 'Teams', 'Auction']) {
        await tester.tap(find.text(part).hitTestable().last);
        await settle();
        final (contrast, cream) = await head();
        expect(contrast, greaterThanOrEqualTo(4.5), reason: '$name, on $part');
        expect(cream, part == 'Auction' && !day, reason: '$name, on $part');
        if (part != 'Teams') continue;
        final team = find.text('Hampi Chariots');
        final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable();
        await tester.scrollUntilVisible(team, 100, scrollable: list.first);
        await tester.tap(team.hitTestable().first);
        await settle();
        expect((await head()).$1, greaterThanOrEqualTo(4.5), reason: '$name, a team opened');
        await tester.pageBack();
        await settle();
      }
      if (day) continue;
      await tester.dragFrom(const Offset(195, 450), const Offset(0, -300));
      await settle();
      expect((await head()).$1, greaterThanOrEqualTo(4.5), reason: '$name, scrolled');
      await tester.dragFrom(const Offset(195, 300), const Offset(0, 300));
      await settle();
    }
    await tester.pumpWidget(const SizedBox());
  });
}
