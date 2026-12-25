/// The 3D view beside its library, which is not there in a test: a stand-in answers on its channel.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cricket/ball_view.dart';
import 'package:cricket/game.dart';
import 'package:cricket/match3d.dart';
import 'package:cricket/match_room.dart';
import 'package:cricket/models.dart';
import 'package:cricket/session.dart';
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

  Future<void> show(WidgetTester tester) =>
      tester.pumpWidget(MaterialApp(home: Match3d(MatchRoom(FakeApi(), DeadLink(), 7), const SizedBox.expand(key: Key('flat')))));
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
      expect(n.length, 116 + n[48].round() + 3 * n[49].round());
      expect(n[49], 11);
      expect(n.every((v) => v.isFinite), isTrue);
      balls++;
    }

    for (final line in lines) {
      look(jsonDecode(line));
    }
    expect(balls, greaterThan(100));
  });

  test('a ball says who its players are, as the page does', () {
    // The page's test has the same file, with what the app made of it
    final d = jsonDecode(utf8.decode(gzip.decode(File('../web/test/match3d.json.gz').readAsBytesSync()))) as Map;
    final all = session(FakeApi());
    (d['players'] as Map).forEach(
      (id, p) => all.players[id] = Player({
        ...player(id, name: p['name']),
        'details': {
          'shirt': p['shirt'],
          'bowl': {'style': (d['spin'] as List).contains(id) ? 'spin' : 'pace'},
        },
      }),
    );
    var told = 0;
    for (final x in d['balls']) {
      final film = Film(Event((x['event'] as Map).cast()));
      final n = numbersOf(film, Game((x['game'] as Map).cast()), all), field = film.event.ball!.field.length;
      final from = 116 + n[48].round() + 3 * field;
      expect(n.length, x['numbers'].length);
      expect(n[43], closeTo(x['numbers'][43], 0.001));
      expect(n[12] == 0, n[107] == 1, reason: 'the covers lie only where no ball is bowled');
      for (var i = 74; i < 116; i++) {
        expect(n[i], closeTo(x['numbers'][i], 0.001), reason: 'number $i');
      }
      for (var i = from; i < n.length; i++) {
        expect(n[i], closeTo(x['numbers'][i], 0.001), reason: 'number $i');
      }
      if (n.length == from) continue;
      expect(n.length, from + 2 + 23 * (field + 2));
      told++;
    }
    expect(told, 1);
  });

  test('a ball knows what was over with it, and only from what came right after it', () {
    final d = jsonDecode(utf8.decode(gzip.decode(File('../web/test/match3d.json.gz').readAsBytesSync()))) as Map;
    final film = Film(Event((d['balls'][0]['event'] as Map).cast())), e = film.event, batting = e.ball!.batting;
    Event after(Json more, {int late = 0}) => Event({
      'number': e.number + 1,
      'at': DateTime.fromMillisecondsSinceEpoch(e.at + e.takes + late, isUtc: true).toIso8601String(),
      'takes': 0,
      ...more,
    });
    const over = {'inningsEnd': <String, dynamic>{}};
    final game = Game({'break': null});
    expect(endedOf(film, [], game), 0);
    expect(endedOf(film, [e], game), 0);
    expect(endedOf(film, [after(over)], game), 1);
    expect(
      endedOf(film, [
        after({
          'result': {'kind': 'won', 'winner': batting},
        }),
      ], game),
      2,
    );
    expect(
      endedOf(film, [
        after({
          'result': {'kind': 'won', 'winner': 1 - batting},
        }),
      ], game),
      3,
    );
    expect(
      endedOf(film, [
        after({
          'result': {'kind': 'tied'},
        }),
      ], game),
      4,
    );
    expect(
      endedOf(film, [
        after({
          'result': {'kind': 'no result'},
        }),
      ], game),
      0,
    );
    expect(endedOf(film, [after(over, late: 60000)], game), 0);
  });

  test('the break after a wicket has its scene', () {
    final d = jsonDecode(utf8.decode(gzip.decode(File('../web/test/match3d.json.gz').readAsBytesSync()))) as Map;
    final Json wicket = (d['balls'] as List).firstWhere((x) => x['event']['ball']?['dismissal'] != null)['event'];
    final film = Film(Event(wicket)), e = film.event;
    Game stop(String kind, [int late = 0]) => Game({
      'break': {'kind': kind, 'from': DateTime.fromMillisecondsSinceEpoch(e.at + e.takes + late, isUtc: true).toIso8601String()},
    });
    expect(endedOf(film, [e], stop('wicket')), 5);
    expect(endedOf(film, [], stop('wicket')), 5, reason: 'for someone who came after the ball too');
    expect(endedOf(film, [e], stop('innings')), 0);
    expect(endedOf(film, [e], stop('rain')), 0);
    expect(endedOf(film, [e], stop('wicket', -40000)), 0, reason: 'of an earlier wicket');
    expect(endedOf(film, [e], Game({'break': null})), 0);
  });

  testWidgets('who comes in the break after a wicket joins its scene, and the next ball is told ahead', (tester) async {
    final d = jsonDecode(utf8.decode(gzip.decode(File('../web/test/match3d.json.gz').readAsBytesSync()))) as Map;
    final Json told = (d['balls'] as List).firstWhere((x) => x['event']['ball']?['dismissal'] != null);
    final all = session(FakeApi()), link = DeadLink();
    String at(int ms) => DateTime.fromMillisecondsSinceEpoch(link.now + ms, isUtc: true).toIso8601String();
    final Json event = {...told['event'] as Json, 'at': at(-(told['event']['takes'] as int) - 4000)};
    final int number = event['number'];
    final room = MatchRoom(
      FakeApi({
        'GET /v1/matches/7/events?after=${max(0, number - 14)}': (_) => {
          'events': [event],
        },
      }),
      link,
      7,
    );
    room.receive({
      ...told['game'] as Json,
      'type': 'match',
      'turn': 1,
      'event': number,
      'status': 'playing',
      'break': {'kind': 'wicket', 'from': at(-4000)},
      'endsAt': at(6000),
    });
    await tester.pumpWidget(
      SessionScope(
        session: all,
        child: MaterialApp(home: Match3d(room, const SizedBox.expand(key: Key('flat')))),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    final Map ball = asked.lastWhere((c) => c.method == 'ball').arguments;
    expect((ball['numbers'] as List)[73], 5);
    expect(ball['seconds'], closeTo(room.film.value!.seconds(room.film.value!.event.at + event['takes'] as int) + 4, 0.5));
    expect(ball['lasts'], closeTo(7.5, 0.5));
    expect(calls().contains('soon'), isFalse);

    room.receive({...event, 'type': 'event', 'number': number + 1, 'at': at(1500)});
    await tester.pump();
    expect(calls().last, 'soon');
    expect((asked.last.arguments as List)[73], 0);
    expect(room.film.value!.event.number, number, reason: 'nothing of it is shown yet');
    await tester.pumpWidget(const SizedBox());
    room.dispose();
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
