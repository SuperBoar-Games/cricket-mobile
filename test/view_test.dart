/// The switch between 2D and 3D on the ground, handing on a match, and the page of somebody who only watches a friendly match.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cricket/ball_view.dart';
import 'package:cricket/match.dart';
import 'package:cricket/models.dart';
import 'package:cricket/orders.dart';
import 'package:cricket/scene.dart' show Sign;
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

final _text = utf8.decode(gzip.decode(File('test/innings.jsonl.gz').readAsBytesSync()));
List<Json> _record() => [for (final line in const LineSplitter().convert(_text)) jsonDecode(line)];

/// A match as it stands in plain play, as the only thing the app knows.
Json _playing({bool watcher = false}) {
  final all = _record();
  final now = all.lastWhere((m) => m['type'] == 'turn' && m['play'] != null && m['break'] == null && m['status'] == 'playing');
  return {...all.first, ...now, 'type': 'match', 'endsAt': null, if (watcher) 'you': null};
}

const _phone = MethodChannel('cricket/phone');
final _page = GlobalKey();

void main() {
  final shared = <Object?>[], copied = <Object?>[];
  var sheet = true;

  setUpAll(() async {
    await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    for (final font in ['InstrumentSans', 'RobotoCondensed']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });
  setUp(() {
    shared.clear();
    copied.clear();
    sheet = true;
    final phone = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    phone.setMockMethodCallHandler(_phone, (call) async {
      if (call.method != 'share') return null;
      shared.add(call.arguments);
      return sheet;
    });
    phone.setMockMethodCallHandler(const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (_) async => null);
    phone.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text']);
      return null;
    });
  });

  Future<Session> show(WidgetTester tester, Json match, {double text = 1, bool in3d = true}) async {
    tester.view
      ..physicalSize = const Size(720, 1440)
      ..devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    if (in3d) scene3d = (_, flat) => KeyedSubtree(key: const ValueKey('3D'), child: flat);
    addTearDown(() {
      scene3d = null;
      no3d.value = null;
    });
    final ids = [for (final t in match['teams'] as List) ...(t['squad'] as List).cast<String>()];
    final s = Session(FakeApi(), FakeAccounts(), link: DeadLink(device: () => DateTime.parse(match['now']).millisecondsSinceEpoch))
      ..user = User({'id': 1, 'name': 'me'})
      ..players = {for (final (i, id) in ids.indexed) id: Player(player(id, name: 'Orlo ${'Velako'.substring(0, 3 + i % 4)}$i'))};
    await tester.pumpWidget(
      RepaintBoundary(
        key: _page,
        child: SessionScope(
          key: UniqueKey(),
          session: s,
          child: MaterialApp(theme: theme, debugShowCheckedModeBanner: false, home: const MatchPage(2)),
        ),
      ),
    );
    (s.link as DeadLink).watcher.receive(match);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    return s;
  }

  /// Kept only where a folder for it is named, to be looked at.
  Future<void> keep(WidgetTester tester, String name) async {
    final folder = Platform.environment['SHOTS'];
    if (folder == null) return;
    await tester.runAsync(() async {
      final image = await (_page.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$folder/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  for (final text in const [1.0, 2.0]) {
    testWidgets('the switch on the ground is the setting, text x$text', (tester) async {
      final s = await show(tester, _playing(), text: text);
      expect(find.byKey(const ValueKey('3D')), findsOneWidget);
      await keep(tester, 'app-3d-x${text.round()}');
      final ground = tester.getRect(find.byType(BallView));
      for (final name in ['2D', '3D']) {
        final button = tester.getRect(find.ancestor(of: find.text(name), matching: find.byType(InkWell)).first);
        expect(button.shortestSide, greaterThanOrEqualTo(44));
        expect(ground.contains(button.topLeft) && ground.contains(button.bottomRight), isTrue);
      }
      await tester.tap(find.text('2D'));
      await tester.pump();
      expect(s.settings['match3d'], isFalse);
      expect(find.byKey(const ValueKey('3D')), findsNothing);
      await keep(tester, 'app-2d-x${text.round()}');
      s.set('match3d', true);
      await tester.pump();
      expect(find.byKey(const ValueKey('3D')), findsOneWidget);
      no3d.value = No3d.slow;
      await tester.pump();
      expect(find.widgetWithText(Sign, 'Too slow for 3D here'), findsOneWidget);
      await keep(tester, 'app-slow-x${text.round()}');
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('the speaker is the setting for all sounds, also without 3D', (tester) async {
    for (final in3d in [true, false]) {
      final s = await show(tester, _playing(), in3d: in3d);
      await tester.tap(find.byTooltip('Turn the sound off'));
      await tester.pump();
      expect(s.settings['sound'], isFalse);
      await keep(tester, 'app-silent-${in3d ? '3d' : 'none'}');
      await tester.tap(find.byTooltip('Turn the sound on'));
      await tester.pump();
      expect(s.settings['sound'], isTrue);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the controls leave the picture after a while, and a tap on it brings them back', (tester) async {
    final s = await show(tester, _playing());
    final speaker = find.byTooltip('Turn the sound off'), place = tester.getCenter(speaker);
    expect(speaker.hitTestable(), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
    expect(speaker.hitTestable(), findsNothing);
    await keep(tester, 'app-bare');
    // Where the speaker was: it comes back, and is not pressed unseen.
    await tester.tapAt(place);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(s.settings['sound'], isTrue);
    expect(speaker.hitTestable(), findsOneWidget);
    expect(find.text('2D').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('no switch where the phone has no 3D', (tester) async {
    await show(tester, _playing(), in3d: false);
    expect(find.text('3D'), findsNothing);
    await show(tester, _playing());
    expect(find.text('3D'), findsOneWidget);
    no3d.value = No3d.cannot;
    await tester.pump();
    expect(find.text('3D'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a match is handed on in the sheet of the phone, or copied', (tester) async {
    await show(tester, _playing());
    await tester.tap(find.byTooltip('Share'));
    await tester.pump();
    expect(shared, ['http://test/matches/2']);
    expect(copied, isEmpty);
    sheet = false;
    await tester.tap(find.byTooltip('Share'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(copied, ['http://test/matches/2']);
    expect(find.text('Match link copied.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('nobody else can open an invitation, so it is not handed on', (tester) async {
    await show(tester, {..._record().first, 'status': 'invited', 'play': null});
    expect(find.byTooltip('Share'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  for (final text in const [1.0, 2.0]) {
    testWidgets('who only watches gets both names and no orders, text x$text', (tester) async {
      final match = {..._playing(watcher: true), 'cup': null};
      await show(tester, match, text: text);
      final names = [for (final t in match['teams'] as List) t['name'] as String];
      expect(find.byType(Orders), findsNothing);
      for (final name in names) {
        expect(find.textContaining(name), findsWidgets);
      }
      expect(find.textContaining(RegExp(r'\b[Yy]ou(rs?)?\b')), findsNothing);
      await keep(tester, 'app-watcher-x${text.round()}');
      for (final status in ['toss', 'teams', 'finished']) {
        await show(tester, {...match, 'status': status, if (status != 'finished') 'play': null}, text: text);
        expect(find.textContaining(RegExp(r'\b[Yy]ou(rs?)?\b')), findsNothing, reason: status);
        await keep(tester, 'app-watcher-$status-x${text.round()}');
      }
      await tester.pumpWidget(const SizedBox());
      // It asks again after a while for what is not worked out yet.
      await tester.pump(const Duration(seconds: 2));
    });
  }
}
