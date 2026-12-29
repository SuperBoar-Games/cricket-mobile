/// Pictures of Home with the bar for a new version. Not part of the repository.
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:cricket/frame.dart';
import 'package:cricket/models.dart';
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/update.dart';
import 'package:cricket/world.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/fixtures.dart';

void main() {
  for (final (name, size) in const [('tall', Size(411, 914)), ('low', Size(360, 640))]) {
    testWidgets(name, (tester) async {
      for (final font in ['InstrumentSans', 'RobotoCondensed']) {
        await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
      }
      FlutterSecureStorage.setMockInitialValues({});
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('cricket/phone'), (_) async => null);
      const edge = FakeViewPadding(top: 48, bottom: 96);
      tester.view
        ..physicalSize = size * 2
        ..devicePixelRatio = 2
        ..viewPadding = edge
        ..padding = edge;
      addTearDown(tester.view.reset);
      Updates.news.value = const Release('0.0.8', 2, '', 1, '', '');
      final api = FakeApi({
        'GET /v1/gullyverse': (_) => {
          'franchise': {
            'name': 'Lantern Lane Larks',
            'jersey': 'grove',
            'emblem': 'Banyan',
            'id': 1,
            'division': 6,
            'bestDivision': 6,
            'season': 1,
            'squad': <Json>[],
          },
          'tournaments': <Json>[],
          'current': {'glory': null, 'immortal': null},
          'crowns': <String>['haritpur'],
          'waiting': {'division': 0, 'since': null, 'champions': 0, 'championsSince': null},
          'you': {
            'enterSeason': {'allowed': true},
          },
        },
        'GET /v1/gullyverse/world': (_) => {
          'regions': [
            for (final r in untouched) {'id': r.id, 'name': r.name, 'pitch': 'green', 'climate': 2, 'philosophy': 'Spin Dynasty'},
          ],
          'divisions': [for (var i = 1; i <= 10; i++) 'Tier $i'],
        },
        'GET /v1/cups?limit=50': (_) => {'cups': <Json>[], 'more': false},
        'GET /v1/matches': (_) => {'matches': <Json>[]},
        'GET /v1/inbox': (_) => {'unread': 0},
      });
      final s = session(api), screen = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: screen,
          child: SessionScope(
            session: s,
            child: MaterialApp(debugShowCheckedModeBanner: false, theme: theme, home: const Frame()),
          ),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await tester.pump(const Duration(milliseconds: 500));
      }
      await tester.runAsync(() async {
        final image = await (screen.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('.claude-tmp/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
      Updates.news.value = null;
      s
        ..user = null
        ..link.close();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 12));
    });
  }
}
