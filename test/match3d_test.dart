/// The 3D view beside its library, which is not there in a test: a stand-in answers on its channel.
library;

import 'dart:convert';
import 'dart:io';

import 'package:cricket/ball_view.dart';
import 'package:cricket/game.dart';
import 'package:cricket/match3d.dart';
import 'package:cricket/match_room.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

const _channel = MethodChannel('cricket/match3d');

void main() {
  final asked = <MethodCall>[];
  int? texture = 5;

  Future<void> tell(WidgetTester tester, int word, int number) async {
    final data = const StandardMethodCodec().encodeMethodCall(MethodCall('said', [word, number]));
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(_channel.name, data, (_) {});
    await tester.pump();
  }

  Finder flat() => find.byKey(const Key('flat'));

  setUp(() {
    asked.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
      asked.add(call);
      return call.method == 'open' ? texture : null;
    });
  });

  Future<void> show(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(home: Match3d(MatchRoom(FakeApi(), DeadLink(), 7), const SizedBox.expand(key: Key('flat')))),
  );
  List<String> calls() => [for (final a in asked) a.method];

  testWidgets('the flat view shows until the first picture is there', (tester) async {
    await show(tester);
    expect(flat(), findsOneWidget);
    expect(asked, isEmpty, reason: 'nothing is opened before the page was drawn');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(calls(), ['open']);
    expect(flat(), findsOneWidget);
    await tell(tester, 0, 0);
    expect(flat(), findsNothing);
    expect(find.byType(Texture), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(calls().last, 'close');
  });

  testWidgets('it is let go in the background and comes back', (tester) async {
    await show(tester);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tell(tester, 0, 0);
    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(calls().last, 'close');
    for (final state in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(calls().last, 'open');
    expect(flat(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('every recorded ball has as many numbers as it says', () {
    final lines = const LineSplitter().convert(utf8.decode(gzip.decode(File('test/friendly.jsonl.gz').readAsBytesSync())));
    var balls = 0;
    void look(Object? o) {
      if (o is List) o.forEach(look);
      if (o is! Map) return;
      o.values.forEach(look);
      final ball = o['ball'];
      if (ball is! Map || ball['tracking'] == null || o['at'] == null) return;
      final game = Game({
        'teams': [
          {'jersey': 'rhinos'},
          {'jersey': 'nomads'},
        ],
        'day': null,
      });
      final n = numbersOf(Film(Event(o.cast())), game, session(FakeApi()));
      expect(n.length, 60 + n[48].round() + 3 * n[49].round());
      expect(n[49], 11);
      expect(n.every((v) => v.isFinite), isTrue);
      balls++;
    }

    for (final line in lines) {
      look(jsonDecode(line));
    }
    expect(balls, greaterThan(100));
  });

  // Last, for the app does not try again once a phone was too slow
  testWidgets('a phone that is too slow gets the flat view back for good', (tester) async {
    await show(tester);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tell(tester, 0, 0);
    await tell(tester, 1, 0);
    expect(flat(), findsOneWidget);
    expect(calls().last, 'close');
    await tester.pump(const Duration(seconds: 1));
    expect(calls().last, 'close');
    await tester.pumpWidget(const SizedBox());
    asked.clear();
    await show(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(asked, isEmpty);
    expect(scene3d, isNull);
  });
}
