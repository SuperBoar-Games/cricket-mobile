/// Coming back to a page asks only for what may have changed, and shows nothing from before a change.
library;

import 'dart:async';

import 'package:cricket/answers.dart';
import 'package:cricket/cup.dart';
import 'package:cricket/link.dart';
import 'package:cricket/match_room.dart';
import 'package:cricket/models.dart';
import 'package:cricket/room.dart';
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

class _Link extends DeadLink {
  final said = <String>[];
  @override
  void watch(Watcher watcher) {
    said.add('watch');
    super.watch(watcher);
  }

  @override
  void unwatch(Watcher watcher) {
    said.add('unwatch');
    super.unwatch(watcher);
  }
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('cricket/phone'),
      (_) async => null,
    );
  });

  var now = 0;
  final late = Answers.recent.inMilliseconds;

  /// Answers every GET with how many came before it.
  FakeApi counting(List<String> paths) {
    var n = 0;
    return FakeApi({
      for (final p in paths) 'GET $p': (_) => {'n': ++n},
      for (final change in ['PUT /v1/team', 'PUT /v1/push/kinds/x', 'POST /v1/matches/5/actions']) change: (_) => <String, dynamic>{},
    })..held.clock = () => now;
  }

  test('a second visit asks nothing while it is recent, and asks behind what is held later', () async {
    final api = counting(['/v1/season']);
    await api.get('/v1/season');
    now += late - 1;
    expect(await api.get('/v1/season'), {'n': 1});
    now += 1;
    final later = api.get('/v1/season');
    expect(api.held.last('/v1/season'), {'n': 1});
    expect(await later, {'n': 2});
    expect(await api.get('/v1/season', again: true), {'n': 3});
    expect(await Future.wait([api.get('/v1/season', again: true), api.get('/v1/season', again: true)]), [
      {'n': 4},
      {'n': 4},
    ]);
  });

  test('what never changes is asked for once, but an analysis without its story is not whole yet', () async {
    String? story;
    final api = FakeApi({
      'GET /v1/matches/5/report': (_) => <String, dynamic>{},
      'GET /v1/matches/5/analysis': (_) => {'story': story},
    })..held.clock = () => now;
    Future<void> round() async {
      await api.get('/v1/matches/5/report');
      await api.get('/v1/matches/5/analysis');
      now += late;
      api.held.forget();
    }

    await round();
    story = 'A close one';
    await round();
    await round();
    expect(api.asked.where((a) => a.$1.endsWith('report')), hasLength(1));
    expect(api.asked.where((a) => a.$1.endsWith('analysis')), hasLength(2));
  });

  test('a change of the person empties what it may concern, and one that stands apart only its own', () async {
    final api = counting(['/v1/season', '/v1/push', '/v1/matches', '/v1/cups/7/people', '/v1/cups/77/people']);
    for (final p in ['season', 'push', 'matches', 'cups/7/people', 'cups/77/people']) {
      await api.get('/v1/$p');
    }
    bool has(String path) => api.held.last('/v1/$path') != null;
    await api.call('PUT', '/v1/push/kinds/x');
    expect([has('push'), has('season'), api.held.changed.value], [false, true, 0]);
    await api.call('POST', '/v1/matches/5/actions');
    expect([has('matches'), has('season')], [false, true]);
    api.held.forget('/v1/cups/7');
    expect([has('cups/7/people'), has('cups/77/people')], [false, true]);
    await api.call('PUT', '/v1/team');
    expect([has('season'), api.held.changed.value], [false, 1]);
  });

  test('an answer on its way during a change is not held', () async {
    final answer = Completer<dynamic>(), held = Answers();
    final early = held.ask('/v1/team', () => answer.future);
    held.forgetAfter('/v1/team');
    answer.complete('before');
    expect(await early, 'before');
    expect(held.last('/v1/team'), isNull);
  });

  test('what is held stays bounded', () async {
    final held = Answers();
    for (var i = 0; i < 200; i++) {
      await held.ask('/v1/players/p$i/career', () async => i);
    }
    expect(
      [
        for (final i in [0, 119, 120, 199]) held.last('/v1/players/p$i/career'),
      ],
      [null, null, 120, 199],
    );
  });

  test('signing out empties everything', () async {
    final api = counting(['/v1/season', '/v1/gullyverse/world']), s = session(api);
    await api.get('/v1/season');
    await api.get('/v1/gullyverse/world');
    Room make() => Room(api, s.link, 7, me: 1);
    final left = s.cups.enter('7', make), shown = s.cups.enter('8', make);
    s.cups.leave(left);
    await s.signOut();
    expect([api.held.last('/v1/season'), api.held.last('/v1/gullyverse/world')], [null, null]);
    s.cups.leave(shown);
    expect(s.cups.enter('7', make), isNot(same(left)));
  });

  test('a cup that was left rests, and what comes about it empties what was read about it', () async {
    final api = counting(['/v1/cups/1/people', '/v1/me/fixtures', '/v1/season']), link = _Link(), s = session(api);
    Room make() => Room(api, link, 1, me: 1);
    final room = s.cups.enter('1', make)..receive(cupMessage());
    expect(s.cups.enter('1', make), same(room));
    s.cups.leave(room);
    expect(link.said, ['watch']);
    s.cups.leave(room);
    expect(link.said, ['watch', 'unwatch']);
    expect(s.cups.enter('1', make), same(room));
    expect(link.said.last, 'watch');
    expect(room.request['after'], 5);

    Future<void> read() async {
      for (final p in ['cups/1/people', 'me/fixtures', 'season']) {
        await api.get('/v1/$p');
      }
    }

    List<bool> has() => [
      for (final p in ['cups/1/people', 'me/fixtures', 'season']) api.held.last('/v1/$p') != null,
    ];
    await read();
    room.receive(cupMessage());
    expect(has(), [true, true, true]);
    room.receive(cupMessage(version: 6));
    expect(has(), [false, false, true]);
    room.receive({'type': 'statistics', 'cup': 1});
    expect(has(), [false, false, false]);

    // What was done elsewhere may concern it, so it is not shown as it was left.
    s.cups.leave(room);
    await api.call('PUT', '/v1/team');
    expect(s.cups.enter('1', make), isNot(same(room)));
  });

  test('a match that goes on to its next part empties the lists, and one that was left is still there', () async {
    final api = counting(['/v1/matches']), s = session(api);
    MatchRoom make() => MatchRoom(api, s.link, 5);
    final room = s.matches.enter('5', make);
    void state(int turn, String status) =>
        room.receive({'type': 'match', 'match': 5, 'turn': turn, 'event': 0, 'status': status, 'break': null, 'teams': <Json>[]});
    state(1, 'toss');
    await api.get('/v1/matches');
    state(2, 'toss');
    expect(api.held.last('/v1/matches'), isNotNull);
    state(3, 'teams');
    expect(api.held.last('/v1/matches'), isNull);
    s.matches.leave(room);
    expect(s.matches.enter('5', make), same(room));
    expect(room.game.status, 'teams');
  });

  Future<void> show(WidgetTester tester, Session s, Widget page) => tester.pumpWidget(
    SessionScope(
      session: s,
      child: MaterialApp(theme: theme, home: page),
    ),
  );

  testWidgets('a page is there at once when somebody comes back, also when its refresh fails, and new after a change', (tester) async {
    var n = 0;
    final answers = <String, dynamic Function(Json?)>{
      'GET /v1/season': (_) => {'n': ++n},
      'PUT /v1/team': (_) => <String, dynamic>{},
    };
    final api = FakeApi(answers)..held.clock = () => now;
    final s = session(api);
    Widget page() => Fetch('/v1/season', (_, answer, _) => Text('answer ${answer['n']}'), key: UniqueKey());
    await show(tester, s, page());
    expect(find.byType(Loading), findsOneWidget);
    await tester.pump();
    expect(find.text('answer 1'), findsOneWidget);

    await show(tester, s, page());
    expect(find.text('answer 1'), findsOneWidget);
    await tester.pump();
    expect(n, 1);

    now += late;
    final kept = answers.remove('GET /v1/season')!;
    await show(tester, s, page());
    await tester.pump();
    expect(find.text('answer 1'), findsOneWidget);
    expect(find.byType(Blank), findsNothing);

    answers['GET /v1/season'] = kept;
    await api.call('PUT', '/v1/team');
    await tester.pump();
    await tester.pump();
    expect(find.text('answer 2'), findsOneWidget);
  });

  testWidgets('a cup opened again is there without its loading state', (tester) async {
    final s = session(FakeApi());
    await show(tester, s, const CupPage(CupLink(1)));
    expect(find.byType(Loading), findsOneWidget);
    ((s.link as DeadLink).watcher as Room).receive(cupMessage(auction: lot()));
    await tester.pump();
    await show(tester, s, const SizedBox());
    await show(tester, s, const CupPage(CupLink(1)));
    expect(find.byType(Loading), findsNothing);
    expect(find.text('Granite Cup 1'), findsOneWidget);
    await show(tester, s, const SizedBox());
  });
}
