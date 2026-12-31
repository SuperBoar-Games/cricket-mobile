/// The 3D view beside its library, which is not there in a test: a stand-in answers on its channel.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cricket/as_it_was.dart';
import 'package:cricket/ball_view.dart';
import 'package:cricket/game.dart';
import 'package:cricket/live.dart';
import 'package:cricket/match.dart';
import 'package:cricket/match3d.dart';
import 'package:cricket/match_room.dart';
import 'package:cricket/models.dart';
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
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

  test('the renderer receives only kicks aimed at the striker wicket', () {
    final d = jsonDecode(utf8.decode(gzip.decode(File('test/match3d.json.gz').readAsBytesSync()))) as Map;
    final row = (d['balls'] as List).first as Map;
    final event = (row['event'] as Map).cast<String, dynamic>();
    final ball = (event['ball'] as Map).cast<String, dynamic>();
    final game = Game((row['game'] as Map).cast());
    final all = session(FakeApi());
    List<double> render(String end, {bool followedByThrow = false}) => numbersOf(
      Film(
        Event({
          ...event,
          'ball': {
            ...ball,
            'dismissal': null,
            'fielding': {
              'kicked': true,
              'kickFollowedByThrow': followedByThrow,
              'direct': true,
              'kickedAt': {'end': end, 'seconds': 2},
            },
          },
        }),
      ),
      game,
      all,
    );
    expect(render('striker').sublist(60, 63), [1, 2, 3]);
    expect(render('striker', followedByThrow: true)[62], 1);
    expect(render('bowler')[62], 1);
  });

  test('a ball says who its players are, as the page does', () {
    // The page's test has the same file, with what the app made of it
    final d = jsonDecode(utf8.decode(gzip.decode(File('test/match3d.json.gz').readAsBytesSync()))) as Map;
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
      final int oldLength = x['numbers'].length;
      expect(n.length, oldLength > from ? oldLength + field + 2 : oldLength);
      expect(n[43], closeTo(x['numbers'][43], 0.001));
      expect(n[12] == 0, n[107] == 1, reason: 'the covers lie only where no ball is bowled');
      for (var i = 74; i < 116; i++) {
        expect(n[i], closeTo(x['numbers'][i], 0.001), reason: 'number $i');
      }
      for (var i = from; i < oldLength; i++) {
        expect(n[i], closeTo(x['numbers'][i], 0.001), reason: 'number $i');
      }
      if (n.length == from) continue;
      final ball = film.event.ball!;
      final ids = [ball.batter, ball.nonStriker, for (final f in ball.field) f['player']];
      final roster = RegExp(r'^r[1-9][0-9]{0,6}$');
      expect(oldLength, from + 2 + 24 * (field + 2));
      expect(n.skip(oldLength).toList(), [for (final id in ids) roster.hasMatch('$id') ? double.parse('$id'.substring(1)) : 0]);
      told++;
    }
    expect(told, 1);
  });

  test('a ball watched again shows the ground, the players and the path that were saved with it', () {
    final d = jsonDecode(utf8.decode(gzip.decode(File('test/match3d.json.gz').readAsBytesSync()))) as Map;
    final row = d['balls'][0] as Map, event = (row['event'] as Map).cast<String, dynamic>();
    final ball = (event['ball'] as Map).cast<String, dynamic>(), now = (row['game'] as Map).cast<String, dynamic>();
    final batting = ball['batting'] as int, teams = (now['teams'] as List).cast<Json>();
    final style = teams.expand((t) => ((t['styles'] ?? const {}) as Map).values).first as Map;
    final game = Game({
      ...now,
      'teams': [
        for (final (i, t) in teams.indexed)
          i == batting
              ? {
                  ...t,
                  'styles': <String, dynamic>{
                    ...?(t['styles'] as Map?)?.cast<String, dynamic>(),
                    ball['batter']: <String, dynamic>{...style.cast<String, dynamic>(), 'bats': 'left', 'name': 'Then', 'shirt': 77},
                  },
                }
              : t,
      ],
      'play': <String, dynamic>{
        ...(now['play'] as Map).cast<String, dynamic>(),
        'sides': [
          for (final side in now['play']['sides']) <String, dynamic>{...(side as Map).cast<String, dynamic>(), 'keeper': 'later'},
        ],
      },
    });
    final n = numbersOf(
      Film(
        Event({
          ...event,
          'scene': <String, dynamic>{
            'conditions': <String, dynamic>{'wear': 0.31, 'damp': 0.12, 'outfield': 0.2, 'ball': 0.4, 'dew': 0.5, 'light': 0.6, 'rain': 0},
            'air': <String, dynamic>{'temperature': 17, 'humidity': 0.9},
          },
          'ball': <String, dynamic>{
            ...ball,
            'boundary': 0,
            'tracking': <String, dynamic>{...(ball['tracking'] as Map).cast<String, dynamic>(), 'endX': 140, 'endY': 10.06},
          },
        }),
      ),
      game,
      session(FakeApi()),
    );
    expect(n[0], 1);
    expect(n[26], 140);
    for (final (i, part) in [0.31, 0.12, 0.2, 0.4, 0.5].indexed) {
      expect(n[74 + i], closeTo(part, 0.001));
    }
    final field = 116 + n[48].round();
    expect(n[field + 3 * 9 + 2], 1, reason: 'the keeper of that ball, not the one of now');
    expect(n[field + 3 * 11 + 3], 77);
  });

  test('after a ball that is watched again come those of the next ball, and everybody has a place', () {
    final d = jsonDecode(utf8.decode(gzip.decode(File('test/match3d.json.gz').readAsBytesSync()))) as Map;
    final row = d['balls'][0] as Map, event = (row['event'] as Map).cast<String, dynamic>();
    final ball = (event['ball'] as Map).cast<String, dynamic>(), game = Game((row['game'] as Map).cast());
    Event at(int number, String batter) => Event({
      ...event,
      'number': number,
      'ball': <String, dynamic>{...ball, 'batter': batter, 'nonStriker': 'other'},
    });
    final events = [at(1, 'first'), at(2, 'next'), at(3, 'last')];
    expect(middleOf(events[0].ball!, watchedAgain(game, events[0], events)), ('next', 'other'));
    expect(middleOf(events[2].ball!, watchedAgain(game, events[2], events)), ('last', 'other'));

    final lost = Ball({
      ...ball,
      'field': [
        for (final p in ball['field'] as List) <String, dynamic>{'player': p['player'], 'x': 0, 'y': 0},
      ],
    });
    final field = placed(lost, game).field;
    expect({for (final p in field) (p['x'], p['y'])}, hasLength(11));
    expect(field.last['y'], greaterThan(15));
    expect(field[9]['y'], lessThan(0));
  });

  test('a ball knows what was over with it, and only from what came right after it', () {
    final d = jsonDecode(utf8.decode(gzip.decode(File('test/match3d.json.gz').readAsBytesSync()))) as Map;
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
    final d = jsonDecode(utf8.decode(gzip.decode(File('test/match3d.json.gz').readAsBytesSync()))) as Map;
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
    final d = jsonDecode(utf8.decode(gzip.decode(File('test/match3d.json.gz').readAsBytesSync()))) as Map;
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

  group('from the record of a match', () {
    final record = [
      for (final line in const LineSplitter().convert(utf8.decode(gzip.decode(File('test/friendly.jsonl.gz').readAsBytesSync()))))
        jsonDecode(line) as Json,
    ];
    Json copy(Json m) => jsonDecode(jsonEncode(m));
    int ms(Object? time) => DateTime.parse(time as String).millisecondsSinceEpoch;
    var now = 0;
    final buzzed = <Object?>[], heard = <Object?>[];

    setUp(() {
      buzzed.clear();
      heard.clear();
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(const MethodChannel('cricket/phone'), (call) async {
        if (call.method == 'play') heard.add(call.arguments);
        return null;
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') buzzed.add(call.arguments);
        return null;
      });
    });

    Future<void> pass(WidgetTester tester, int time) async {
      for (final end = now + time; now < end;) {
        now += 50;
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Session own() => session(FakeApi())
      ..players = {
        for (final t in record.first['teams'] as List)
          for (final id in t['squad'] as List) id: Player(player(id, name: 'Orlo $id')),
      };

    /// The view alone, with the match up to the message [last].
    Future<MatchRoom> alone(WidgetTester tester, int last, {bool calm = false}) async {
      now = ms(record.first['now']);
      final room = MatchRoom(FakeApi(), DeadLink(device: () => now), 2);
      addTearDown(room.dispose);
      for (final m in record.take(last + 1)) {
        now = max(now, ms(m['now']));
        room.receive(copy(m));
      }
      await tester.pumpWidget(
        SessionScope(
          session: own(),
          child: MaterialApp(
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: calm),
                child: Match3d(room, const SizedBox.expand(key: Key('flat'))),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      return room;
    }

    List<double> numbers() => (asked.lastWhere((c) => c.method == 'ball').arguments['numbers'] as List).cast<double>();
    double seconds() => asked.lastWhere((c) => c.method == 'ball').arguments['seconds'];

    /// Everybody in his place, with the wicket whole.
    void rests() {
      final n = numbers();
      expect([n[4], n[5], n[6], n[7], n[73]], [0, 0, 0, 0, 0]);
      expect(n[12], greaterThan(0));
      expect(seconds(), greaterThanOrEqualTo(20));
      expect(flat(), findsNothing);
      expect(find.byType(Texture), findsOneWidget);
    }

    testWidgets('after the scene of a wicket the picture goes on, with the new batter', (tester) async {
      final room = await alone(tester, 57);
      await tell(tester, 0, 0);
      await pass(tester, 300);
      room.receive(copy(record[58]));
      await pass(tester, 300);
      expect(numbers()[73], 5);
      expect(find.bySemanticsLabel('Skip the scene'), findsOneWidget);
      await pass(tester, 12000);
      expect(find.bySemanticsLabel('Skip the scene'), findsNothing);
      rests();
      final b = room.film.value!.event.ball!, crease = room.game.play!.now, rest = restOf(room.film.value!, room.game).event.ball!;
      expect({rest.batter, rest.nonStriker}, {crease.striker, crease.nonStriker});
      expect([rest.batter, rest.nonStriker], isNot(contains(b.out!['batter'])));
      expect([rest.score, rest.wickets, rest.runs], [b.score, b.wickets, 0]);

      room.receive(copy({...record[57], 'number': 50, 'at': DateTime.fromMillisecondsSinceEpoch(now, isUtc: true).toIso8601String()}));
      await pass(tester, 50);
      expect(numbers()[6], isNot(0), reason: 'the next ball is the ball itself again');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a scene that is skipped gives way to the same picture', (tester) async {
      final room = await alone(tester, 57);
      await tell(tester, 0, 0);
      await pass(tester, 300);
      room.receive(copy(record[58]));
      await pass(tester, 300);
      await tester.tap(find.bySemanticsLabel('Skip the scene'));
      await tester.pump();
      rests();
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('who comes in a break whose scene is over sees 3D at once', (tester) async {
      final room = await alone(tester, 58);
      now += 20000;
      await tester.pumpWidget(const SizedBox());
      asked.clear();
      await tester.pumpWidget(
        SessionScope(
          session: own(),
          child: MaterialApp(home: Match3d(room, const SizedBox.expand(key: Key('flat')))),
        ),
      );
      expect(flat(), findsNothing);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await tell(tester, 0, 0);
      rests();
      expect([
        for (final a in asked)
          if (a.method == 'see') a.arguments,
      ], isNot(contains(false)));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('between two innings and after the match the picture goes on too', (tester) async {
      for (final (last, ended) in [(175, 1), (350, 2)]) {
        asked.clear();
        final room = await alone(tester, last);
        await tell(tester, 0, 0);
        await pass(tester, 400);
        expect(asked.where((c) => c.method == 'ball').map((c) => (c.arguments['numbers'] as List)[73]), contains(ended));
        await pass(tester, 8000);
        rests();
        if (ended == 1) {
          room.receive({
            ...copy(record[175]),
            'turn': room.game.turn + 1,
            'break': {'kind': 'rain', 'from': DateTime.fromMillisecondsSinceEpoch(now, isUtc: true).toIso8601String()},
          });
          await pass(tester, 100);
          expect(numbers()[12], 0, reason: 'rain has its covers, also after a scene');
          expect(flat(), findsNothing);
          room.receive({...copy(record[175]), 'turn': room.game.turn + 1});
          await pass(tester, 100);
          rests();
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('before the first ball they stand ready as soon as it is told, and nothing is told of it', (tester) async {
      final room = await alone(tester, 0);
      expect(flat(), findsOneWidget, reason: 'without a ball there is nobody to draw');
      final first = {
        ...copy(record[2]),
        'at': DateTime.fromMillisecondsSinceEpoch(now + 3000, isUtc: true).toIso8601String(),
        'takes': 8000,
      };
      room.receive(copy(record[1]));
      await pass(tester, 100);
      room.receive(first);
      await tester.pump();
      expect(flat(), findsNothing);
      await tell(tester, 0, 0);
      expect(room.film.value, isNull);
      rests();
      final told = Film(Event(first)), rest = restOf(told, room.game, before: true).event.ball!;
      expect([rest.score, rest.wickets, rest.batter], [0, 0, told.event.ball!.batter]);
      await pass(tester, 3100);
      expect(room.film.value, isNotNull);
      expect(seconds(), lessThan(1));
      await tester.pumpWidget(const SizedBox());
    });

    test('before the first picture the ground has the colour of its hour and weather', () {
      final ball = record.firstWhere((m) => m['ball'] != null);
      Color bare(num start, num clock, num cloud, {bool raining = false}) => bareOf(
        Film(Event({...copy(ball), 'clock': clock})),
        Game({
          'day': {
            'start': start,
            'forecast': {'cloud': cloud, 'raining': raining},
          },
        }),
      );
      expect(bare(15.5, 0, 0.1), isSameColorAs(const Color(0xff597434)));
      expect(bare(15.5, 0, 0.9), isSameColorAs(const Color(0xff4b6a35)));
      expect(bare(15.5, 0, 0.1, raining: true), isSameColorAs(const Color(0xff4b6a35)));
      expect(bare(19.5, 0, 0.1), isSameColorAs(const Color(0xff456031)));
      expect(bare(15.5, 3600 * 3.1, 0.1), isSameColorAs(const Color(0xff4f6a32), threshold: 0.004));
    });

    testWidgets('the first picture comes up over the bare ground, and at once without animations', (tester) async {
      double seen() =>
          tester.widget<FadeTransition>(find.ancestor(of: find.byType(Texture), matching: find.byType(FadeTransition)).first).opacity.value;
      final room = await alone(tester, 40);
      final colour = bareOf(room.shown.value!, room.game);
      Finder bare() => find.byWidgetPredicate(
        (w) => w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).color == colour,
      );
      expect(bare(), findsOneWidget);
      await tell(tester, 0, 0);
      await tester.pump(const Duration(milliseconds: 100));
      expect(seen(), inExclusiveRange(0.2, 0.8));
      expect(bare(), findsOneWidget);
      await pass(tester, 150);
      expect(seen(), 1);
      expect(bare(), findsNothing);
      await tester.pumpWidget(const SizedBox());

      await alone(tester, 40, calm: true);
      expect(bare(), findsOneWidget);
      await tell(tester, 0, 0);
      expect(seen(), 1);
      expect(bare(), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the bare ground waits two seconds for the first picture, and again after the app was away', (tester) async {
      await alone(tester, 40);
      expect(flat(), findsNothing);
      await pass(tester, 1500);
      expect(flat(), findsNothing);
      await pass(tester, 500);
      expect(flat(), findsOneWidget);
      await tell(tester, 0, 0);
      expect(flat(), findsNothing);
      for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      for (final state in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(find.byType(Texture), findsNothing);
      expect(flat(), findsNothing);
      await pass(tester, 400);
      expect(calls().where((c) => c == 'open').length, 2);
      await tell(tester, 0, 0);
      expect(find.byType(Texture), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('without animations the last picture of the wicket stays', (tester) async {
      final room = await alone(tester, 57, calm: true);
      await tell(tester, 0, 0);
      room.receive(copy(record[58]));
      await pass(tester, 13000);
      expect(numbers()[73], 0);
      expect(numbers()[6], isNot(0));
      expect(flat(), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('behind another part of the page one view stays, still and silent, and shows the ball that is on when it is back', (
      tester,
    ) async {
      scene3d = Match3d.new;
      addTearDown(() => scene3d = null);
      tester.view
        ..physicalSize = const Size(780, 1688)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      now = ms(record.first['now']);
      final s = Session(FakeApi(), FakeAccounts(), link: DeadLink(device: () => now))
        ..user = User({'id': 1, 'name': 'me'})
        ..players = own().players;
      await tester.pumpWidget(
        SessionScope(
          session: s,
          child: MaterialApp(theme: theme, home: const MatchPage(2)),
        ),
      );
      final room = (s.link as DeadLink).watcher as MatchRoom;
      Future<void> hear(int from, int to) async {
        for (final m in record.sublist(from, to)) {
          await pass(tester, max(0, ms(m['now']) - now));
          room.receive(copy(m));
        }
        await pass(tester, 300);
      }

      Future<void> part(String name) async {
        final there = find.descendant(of: find.byType(TabBar), matching: find.text(name));
        await tester.ensureVisible(there);
        await pass(tester, 400);
        await tester.tap(there);
        await pass(tester, 700);
      }

      // Read from the tree that the screen reader gets
      final semantics = tester.ensureSemantics(), over = find.semantics.byLabel(RegExp(r'^Over \d+$'));
      await hear(0, 12);
      expect(over, findsOne);
      await tell(tester, 0, 0);
      expect(find.byType(Texture), findsOneWidget);
      var from = 12;
      for (final name in ['Scorecard', 'Shots', 'Commentary']) {
        await part(name);
        expect(asked.last.method, 'see');
        expect(asked.last.arguments, isFalse);
        final live = find.byType(LiveTab, skipOffstage: false);
        expect(live, findsOneWidget);
        expect(live.hitTestable(), findsNothing);
        expect(over, findsNothing, reason: 'nor is it read out');
        final before = asked.length;
        buzzed.clear();
        heard.clear();
        await hear(from, from += 26);
        expect(room.events.where((e) => (e.ball?.boundary ?? 0) > 0 || e.ball?.out != null), isNotEmpty);
        expect(asked.length, before, reason: 'nothing is planned or drawn behind $name');
        // The bar for the orders stays in sight, and with it the ticking of its last seconds
        expect([...buzzed, ...heard.where((s) => s != 'tick')], isEmpty);

        await part('Live');
        expect(find.byType(Texture), findsOneWidget);
        final back = asked.sublist(before);
        expect(back.first.method, 'see');
        expect(back.first.arguments, isTrue);
        expect(back.where((c) => c.method == 'ball'), isNotEmpty);
        expect(numbers()[11] ~/ 6, room.film.value!.event.ball!.over);
        expect(over, findsOne);
      }
      semantics.dispose();
      expect(calls().where((c) => c == 'open').length, 1);
      expect(calls(), isNot(contains('close')));
      await tester.pumpWidget(const SizedBox());
      expect(calls().where((c) => c == 'close').length, 1);
    });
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
