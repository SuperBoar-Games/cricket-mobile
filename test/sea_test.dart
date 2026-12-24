/// The moving sea, with its shaders: it moves while the home page is seen and rests otherwise. The other tests have the plain
/// sea, which lies still, so that they can wait for the page to settle.
library;

import 'dart:ui' as ui;

import 'package:cricket/frame.dart';
import 'package:cricket/models.dart';
import 'package:cricket/sea.dart';
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

void main() {
  /// Whether the phone was told last to play the waves.
  var heard = false;

  setUp(() {
    heard = false;
    FlutterSecureStorage.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('cricket/phone'), (
      call,
    ) async {
      if (call.method == 'sea') heard = call.arguments;
      return null;
    });
  });

  Future<Session> show(WidgetTester tester, {bool still = false}) async {
    await tester.runAsync(Water.load);
    expect(Water.ready, isTrue);
    tester.view
      ..physicalSize = const Size(360, 740)
      ..devicePixelRatio = 1;
    if (still) tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final s = session(
      FakeApi({
        'GET /v1/gullyverse': (_) => {
          'franchise': null,
          'tournaments': <Json>[],
          'current': {'glory': null, 'immortal': null},
          'crowns': <String>[],
          'waiting': {'division': 0, 'since': null, 'champions': 0, 'championsSince': null},
          'you': <String, dynamic>{},
        },
        'GET /v1/gullyverse/world': (_) => {
          'regions': [
            for (var i = 0; i < 8; i++) {'id': 'haritpur', 'name': 'Region $i'},
          ],
          'divisions': [for (var i = 1; i <= 10; i++) 'Tier $i'],
        },
        'GET /v1/cups?limit=50': (_) => {'cups': <Json>[], 'more': false},
      }),
    );
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: const Frame()),
      ),
    );
    return s;
  }

  Future<void> wait(WidgetTester tester, [int pictures = 60]) async {
    for (var i = 0; i < pictures; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<bool> moves(WidgetTester tester) async {
    final before = tide.value;
    await wait(tester, 5);
    expect(heard, tide.value > before);
    return tide.value > before;
  }

  /// The last pictures of what moved before are over, and no further one is asked for.
  Future<void> rests(WidgetTester tester) async {
    await tester.pumpAndSettle();
    expect(await moves(tester), isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);
  }

  Future<void> end(WidgetTester tester, Session s) async {
    s
      ..user = null
      ..link.close();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 12));
  }

  testWidgets('it moves at home, and rests under another page, the open menu and in the background', (tester) async {
    final s = await show(tester);
    await wait(tester);
    expect(await moves(tester), isTrue);
    final frame = tester.state<FrameState>(find.byType(Frame))..go(Place.guide);
    await rests(tester);
    frame.go(Place.home);
    await wait(tester);
    expect(await moves(tester), isTrue);

    frame.toggle();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(await moves(tester), isTrue);
    await rests(tester);
    frame.close();
    await wait(tester);
    expect(await moves(tester), isTrue);

    open<void>(frame.context, const Scaffold(body: Text('A cup'))).ignore();
    await tester.pump();
    await rests(tester);
    Navigator.pop(tester.element(find.text('A cup')));
    await wait(tester);
    expect(await moves(tester), isTrue);

    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(heard, isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);
    for (final state in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await wait(tester);
    expect(await moves(tester), isTrue);
    await end(tester, s);
  });

  testWidgets('it can be turned off and on in the settings', (tester) async {
    final s = await show(tester);
    await wait(tester);
    s.set('sea', false);
    await rests(tester);
    final at = tide.value;
    s.set('sea', true);
    await wait(tester, 5);
    expect(tide.value, inExclusiveRange(at, at + 0.2));
    await end(tester, s);
  });

  for (final setting in ['sound', 'soundWaves']) {
    testWidgets('its sound stops at once with "$setting" and leaves the water moving', (tester) async {
      final s = await show(tester);
      await wait(tester);
      expect(heard, isTrue);
      s.set(setting, false);
      await tester.pump();
      expect(heard, isFalse);
      final before = tide.value;
      await wait(tester, 5);
      expect(tide.value, greaterThan(before));
      s.set(setting, true);
      await tester.pump();
      expect(heard, isTrue);
      await end(tester, s);
      expect(heard, isFalse);
    });
  }

  testWidgets('without animations it is one still picture', (tester) async {
    final s = await show(tester, still: true);
    await rests(tester);
    await end(tester, s);
  });

  testWidgets('no picture of it is left behind, also when the screen turns', (tester) async {
    final s = await show(tester);
    await wait(tester);
    final left = <ui.Image>{};
    ui.Image.onCreate = left.add;
    ui.Image.onDispose = left.remove;
    addTearDown(() => ui.Image.onCreate = ui.Image.onDispose = null);
    await wait(tester);
    // The last one is there to be shown.
    expect(left, hasLength(1));
    for (final size in const [Size(740, 360), Size(500, 900), Size(360, 740)]) {
      tester.view.physicalSize = size;
      await wait(tester, 10);
      expect(tester.takeException(), isNull);
      // With the brush lines of this size.
      expect(left, hasLength(2));
    }
    await end(tester, s);
    expect(left, isEmpty);
  });
}
