/// A whole friendly match as the server sent it, played through the app; and the pages of a match in their states.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cricket/api.dart';
import 'package:cricket/ball_view.dart';
import 'package:cricket/game.dart';
import 'package:cricket/link.dart';
import 'package:cricket/match.dart';
import 'package:cricket/match_room.dart';
import 'package:cricket/models.dart';
import 'package:cricket/motion.dart' show Press;
import 'package:cricket/orders.dart';
import 'package:cricket/report.dart';
import 'package:cricket/scene.dart' show Sign;
import 'package:cricket/scorecard.dart' show CardTab, FigureLine;
import 'package:cricket/session.dart';
import 'package:cricket/settings.dart';
import 'package:cricket/team_sheet.dart' show PlanPage;
import 'package:cricket/theme.dart';
import 'package:cricket/versus.dart' show BestOfBoth;
import 'package:cricket/widgets.dart' show Fits, Sheet, Way;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

Json _phase(int phase, List<int> overs, String? batting, String? bowling, {double? needed}) => {
  'phase': phase,
  'overs': overs,
  'surge': overs.length > 2,
  'runs': 48,
  'wickets': 2,
  'balls': 6 * overs.length,
  'boundaries': 5,
  'rate': 8.0,
  'average': 7.25,
  'needed': needed,
  'batting': batting,
  'bowling': bowling,
  'bowlers': <Json>[],
};

Json _batted(int side, List<Json> phases) => {
  'batting': side,
  'overs': [
    for (final (i, score) in [11, 14, 30, 31].indexed)
      {
        'over': i,
        'bowler': 'r253',
        'runs': 11,
        'wickets': i % 2,
        'score': score,
        'down': 1,
        'balls': 6 * i + 6,
        'rate': 8.0,
        'needed': null,
      },
  ],
  'afterSix': phases.length > 1 ? {'runs': 53, 'wickets': 2} : null,
  'phases': phases,
  'stands': [
    {
      'wicket': 1,
      'batters': ['r123', 'r32'],
      'batterRuns': [20, 18],
      'batterBalls': [15, 15],
      'runs': 40,
      'balls': 30,
    },
  ],
  'falls': [
    {'wicket': 1, 'player': 'r32', 'score': 12, 'over': 1, 'ball': 3},
  ],
  'matchUps': [
    for (final batter in ['r123', 'r32'])
      {'batter': batter, 'bowler': 'r253', 'balls': 12, 'runs': 19, 'dots': 3, 'fours': 2, 'sixes': 1, 'outs': 1},
  ],
  'kinds': <Json>[],
  'gaps': <Json>[],
  'bestBowler': null,
};

final Json _analysis = {
  'event': 400,
  'story': {
    'result': {'kind': 'won', 'winner': 1},
    'decider': null,
    'turning': null,
    'best': [null, null],
  },
  'innings': [
    _batted(0, [
      _phase(0, [0, 1, 3], 'cost runs', 'worked'),
      _phase(1, [2], 'neutral', 'neutral'),
    ]),
    _batted(1, [
      _phase(0, [0], null, null, needed: 9.5),
    ]),
    _batted(1, []),
  ],
};

final _text = utf8.decode(gzip.decode(File('test/friendly.jsonl.gz').readAsBytesSync()));
List<Json> _record() => [for (final line in const LineSplitter().convert(_text)) jsonDecode(line)];
int _ms(Object? time) => DateTime.parse(time! as String).millisecondsSinceEpoch;

/// What makes a ball of the record one that took a wicket.
Json _outBy(String how, String contact) => {
  'boundary': 0,
  'contact': contact,
  'dismissal': {'how': how, 'batter': 'r123'},
};

/// Ids of the record with made-up names.
final _players = {
  for (final id in {for (final t in _record().first['teams']) ...(t['squad'] as List).cast<String>()})
    id: Player(player(id, name: 'First Name$id', role: id.hashCode.isEven ? 'Batter' : 'Bowler')),
};

/// A finished message of the [kind] of break, or of plain play, as the only thing the app knows.
Json _at(String? kind) {
  final all = _record(), whole = all.first;
  final m = all.firstWhere((m) => m['type'] == 'turn' && m['play'] != null && m['break']?['kind'] == kind);
  return {...whole, ...m, 'type': 'match', 'endsAt': null};
}

void main() {
  setUpAll(() async {
    for (final font in ['InstrumentSans', 'RobotoCondensed']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('cricket/phone'),
      (_) async => null,
    );
  });

  testWidgets('the whole match: each ball at its time, and the figures those of the server', (tester) async {
    final record = _record();
    var now = _ms(record.first['now']);
    final link = DeadLink(device: () => now);
    final room = MatchRoom(FakeApi(), link, 2)..receive(record.first);
    final events = {
      for (final m in _record())
        if (m['type'] == 'event') m['number'] as int: Event(m),
    };
    void check() {
      final last = room.events.lastOrNull;
      if (last != null) expect(now, greaterThanOrEqualTo(last.at));
      final card = room.game.play?.cards.lastOrNull;
      final ball = room.events.lastWhere((e) => e.ball != null, orElse: () => const Event({'innings': -1}));
      if (card != null && ball.innings == room.game.play!.cards.length - 1) {
        expect(card.runs, ball.ball!.score);
        expect(card.wickets, ball.ball!.wickets);
      }
    }

    for (final m in record.skip(1)) {
      while (now < _ms(m['now'])) {
        now += 5;
        await tester.pump(const Duration(milliseconds: 5));
        check();
      }
      final Json? play = m['type'] == 'turn' ? jsonDecode(jsonEncode(m['play'])) : null;
      room.receive(m);
      check();
      if (play == null) continue;
      // What the app worked out itself up to here is what the server says.
      final mine = room.game.play;
      if (mine == null || room.events.lastOrNull?.number != m['event'] || mine.cards.isEmpty) continue;
      final Json theirs = (play['cards'] as List).last;
      final own = mine.cards.last;
      expect(own.runs, theirs['runs']);
      expect(own.extras, Innings(theirs).extras);
    }
    now += 3000;
    await tester.pump(const Duration(seconds: 3));
    expect(room.events.map((e) => e.number), events.keys);
    expect(room.game.status, 'finished');
    expect(room.game.play!.result!.text(room.game), 'Jhansi Rebels won by 3 wickets');
    expect(room.game.play!.cards, hasLength(2));
    room.dispose();
  });

  testWidgets('figures between two states follow the balls', (tester) async {
    final record = _record();
    var now = 0;
    final room = MatchRoom(FakeApi(), DeadLink(device: () => now), 2);
    var compared = 0;
    for (final (i, m) in record.indexed) {
      now = _ms(m['now']) + 100000;
      if (m['type'] != 'turn') {
        room.receive(m);
        continue;
      }
      final play = room.game.play;
      final Json said = m['play'];
      // A late state right behind its event: what the balls gave so far has to be the same.
      if (play != null &&
          room.events.lastOrNull?.number == m['event'] &&
          play.cards.last.batting == (said['cards'] as List).last['batting']) {
        final mine = play.cards.last, theirs = Innings((said['cards'] as List).last);
        expect(
          (mine.runs, mine.wickets, mine.balls, mine.extras),
          (theirs.runs, theirs.wickets, theirs.balls, theirs.extras),
          reason: '$i',
        );
        for (final b in theirs.bat) {
          // Whoever just came in is on the server's card before their first ball.
          expect((mine.batter(b.player)?.runs ?? 0, mine.batter(b.player)?.how), (b.runs, b.how), reason: '$i ${b.player}');
        }
        for (final b in theirs.bowl) {
          expect(mine.bowler(b.player)?.figures, b.figures);
        }
        // Only the state says who comes in after a wicket.
        if (m['break'] == null && room.events.last.ball?.out == null) {
          final crease = Crease(said['now']);
          expect((play.now.over, play.now.number), (crease.over, crease.number), reason: '$i');
          expect({play.now.striker, play.now.nonStriker}, {crease.striker, crease.nonStriker}, reason: '$i');
          expect(play.now.striker, crease.striker, reason: '$i');
        }
        compared++;
      }
      room.receive(m);
    }
    expect(compared, greaterThan(50));
    room.dispose();
  });

  test('a film fits between the balls, at the pace of the match, and is over only after the ball', () {
    for (final m in _record()) {
      final e = Event(m), b = e.ball;
      if (m['type'] != 'event' || b == null) continue;
      final lasts = max(Film.hit(b) + max(0.15, b.track('end')), b.track('dead'));
      // As the server gives it, and too short a time.
      for (final takes in [max(5500, 3200 + 1000 * lasts).ceil(), 3000]) {
        final film = Film(Event({...m, 'takes': takes + (b.j['review'] == null ? 0 : 8000)}));
        expect(film.pace, lessThanOrEqualTo(1));
        if (takes > 3000) expect(film.pace, 1, reason: '${e.number}');
        expect(film.settles, greaterThan(film.runUp + 1000 * lasts * film.pace), reason: '${e.number}');
        expect(film.settles, lessThanOrEqualTo(film.event.takes));
        expect(film.seconds(e.at + film.runUp), 0);
      }
    }
  });

  test('balls that were missed are caught up with at once', () {
    final record = _record();
    final balls = [
      for (final m in record)
        if (m['type'] == 'event') m,
    ].take(40).toList();
    final now = _ms(balls.last['at']) + 60000;
    final room = MatchRoom(FakeApi(), DeadLink(device: () => now), 2)..receive(record.first);
    room.receive({'type': 'events', 'match': 2, 'now': record.first['now'], 'events': balls});
    expect(room.events, hasLength(40));
    expect(room.settled, isTrue);
    expect(room.moment.value, isNull);
    room.dispose();
  });

  testWidgets('an order shows at once, and goes again with the same id until there is an answer', (tester) async {
    var tries = 0;
    final api = FakeApi({
      'POST /v1/matches/2/actions': (_) => ++tries < 3 ? throw const NoAnswer() : {'turn': 11},
    });
    final room = MatchRoom(api, DeadLink(), 2)..receive(_at('wicket'));
    final done = room.order({'kind': 'batter', 'player': 'r44'});
    expect(room.asked('batter'), isNotNull);
    expect(room.asked('batter')!.$2, isFalse);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    room.receive(_at('wicket'));
    await tester.pump(const Duration(seconds: 3));
    await done;
    final sent = [
      for (final (what, body) in api.asked)
        if (what.startsWith('POST')) body!['id'],
    ];
    expect(sent, hasLength(3));
    expect(sent.toSet(), hasLength(1));
    expect(room.asked('batter'), isNull);
    room.dispose();
  });

  testWidgets('an order sent as a break begins goes again for the new turn, a toss does not', (tester) async {
    final now = _at('wicket');
    final int turn = now['turn'];
    var refused = false;
    final api = FakeApi({
      'POST /v1/matches/2/actions': (_) {
        if (refused) return {'turn': turn + 1};
        refused = true;
        throw Refused(409, 'moved_on', 'The match has moved on.', {..._at('wicket'), 'turn': turn + 1});
      },
    });
    final room = MatchRoom(api, DeadLink(), 2)..receive(now);
    final done = room.order({'kind': 'batter', 'player': 'r44'});
    await tester.pump(const Duration(seconds: 5));
    await done;
    final sent = [
      for (final (what, body) in api.asked)
        if (what.startsWith('POST')) body!['turn'],
    ];
    expect(sent, [turn, turn + 1]);
    refused = false;
    await expectLater(room.act('toss', {'choice': 'bat'}), throwsA(isA<Refused>()));
    room.dispose();
  });

  var judged = true, analysed = true, early = 0;
  Future<(MatchRoom, FakeApi)> show(
    WidgetTester tester,
    Json message, {
    double text = 1,
    Size size = const Size(360, 640),
    int Function()? device,
  }) async {
    tester.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final events = [
      for (final m in _record())
        if (m['type'] == 'event' && m['number'] <= message['event']) m,
    ];
    final squads = [
      for (final (i, t) in (message['teams'] as List).indexed)
        if ((t['squad'] as List).isEmpty ? _players.keys.take(15).toList() : t['squad'] as List case final men)
          {
            'id': 's$i',
            'name': 'Squad $i',
            'jersey': t['jersey'],
            'players': men,
            'sheet': {
              'xi': men.take(11).toList(),
              'leaders': {'captain': men[0], 'vice': men[1], 'keeper': men[2]},
              'bowlers': List.filled(20, ''),
              'impact': <String>[],
              'substitute': '',
              'tactics': {
                'bat': [2, 2, 2],
                'bowl': [255, 255, 255],
                'fields': [
                  for (var i = 0; i < 3; i++)
                    {
                      for (final kind in ['pace', 'spin'])
                        kind: ['slip1', 'point', 'cover', 'midOff', 'midOn', 'midwicket', 'squareLeg', 'deepCover', 'deepSquare'],
                    },
                ],
              },
            },
          },
    ];
    final api = FakeApi({
      'GET /v1/matches/squads': (_) => {'squads': squads},
      'GET /v1/cups/7/players': (_) => {
        'players': [
          for (final t in message['teams'] as List)
            for (final id in t['squad'] as List) player(id, name: 'Orlo $id'),
        ],
      },
      'GET /v1/matches/2/events?after=0': (_) => {'events': events},
      'GET /v1/matches/2/events?after=${message['event'] - 14}': (_) => {'events': events.skip(events.length - 14).toList()},
      'GET /v1/matches/2/analysis': (_) =>
          analysed ? {..._analysis, if (early-- > 0) 'story': null} : throw const Refused(409, 'not_begun', 'The match has not begun.'),
      'GET /v1/matches/2/report': (_) => throw const Refused(404, 'none', 'There is none.'),
      'POST /v1/matches/2/actions': (_) => {'turn': message['turn']},
      'GET /v1/matches/2/timeouts': (_) => {
        'state': judged ? 'ready' : 'working',
        'timeouts': [
          if (judged)
            for (final (i, verdict) in ['helped', 'unclear'].indexed)
              {'side': 0, 'innings': i, 'over': 13, 'gain': 0.02, 'margin': 0.01, 'runs': 2000, 'verdict': verdict},
        ],
      },
    });
    final s = Session(api, FakeAccounts(), link: DeadLink(device: device))
      ..user = User({'id': 1, 'name': 'me'})
      ..players = _players;
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: const MatchPage(2)),
      ),
    );
    final room = (s.link as DeadLink).watcher as MatchRoom..receive(message);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    return (room, api);
  }

  Future<void> part(WidgetTester tester, String name) async {
    final there = find.descendant(of: find.byType(TabBar), matching: find.text(name));
    await tester.ensureVisible(there);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(there);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    // What changed during the way there is shown in the next frame.
    await tester.pump();
  }

  final whole = _record().first;
  final last = _record().last;
  final states = <String, Json>{
    'invited': {
      ...whole,
      'status': 'invited',
      'toss': null,
      'you': {
        'side': 0,
        'may': ['accept', 'withdraw'],
        'orders': <String>[],
        'sheet': null,
      },
    },
    'asked': {
      ...whole,
      'status': 'invited',
      'toss': null,
      'teams': [
        (whole['teams'] as List)[0],
        {...(whole['teams'] as List)[1] as Json, 'squad': <String>[]},
      ],
      'you': {
        'side': 1,
        'may': ['accept', 'withdraw'],
        'orders': <String>[],
        'sheet': null,
      },
    },
    'waiting': {
      ...whole,
      'status': 'invited',
      'toss': null,
      'you': {
        'side': 0,
        'may': ['withdraw'],
        'orders': <String>[],
        'sheet': null,
      },
    },
    'toss': {
      ...whole,
      'status': 'toss',
      'toss': {'winner': 0},
      'you': {
        ...whole['you'],
        'may': ['toss', 'withdraw'],
      },
    },
    'teams': whole,
    'playing': _at(null),
    for (final stop in ['wicket', 'timeout', 'injury', 'innings']) stop: _at(stop),
    'watching': {
      ..._at('wicket'),
      'you': null,
      'assistant': [true, false],
    },
    'finished': {...whole, ...last, 'type': 'match'},
    'super over': {
      ..._at(null),
      'play': {
        ..._at(null)['play'],
        'cards': [
          for (final limit in [120, 120, 6]) {...(_at(null)['play']['cards'] as List).first, 'limit': limit},
        ],
      },
    },
    'closed': {...whole, 'status': 'closed', 'reason': 'The invitation was withdrawn.'},
  };
  for (final MapEntry(key: name, value: message) in states.entries) {
    for (final text in [1.0, 2.0]) {
      testWidgets('$name at 360 by 640, text x$text', (tester) async {
        final (room, _) = await show(tester, jsonDecode(jsonEncode(message)), text: text);
        expect(room.error, isNull);
        for (final name in find.descendant(of: find.byType(TabBar), matching: find.byType(RichText)).evaluate()) {
          final box = name.renderObject! as RenderParagraph;
          expect(box.getMaxIntrinsicWidth(double.infinity), lessThanOrEqualTo(box.size.width + 0.1), reason: box.text.toPlainText());
        }
        for (final tab in ['Live', 'Scorecard', 'Analysis', 'Commentary', 'Shots']) {
          if (find.descendant(of: find.byType(TabBar), matching: find.text(tab)).evaluate().isEmpty) continue;
          await part(tester, tab);
          final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable();
          for (var i = 0; i < 3; i++) {
            await tester.drag(list.first, const Offset(0, -900));
            await tester.pump(const Duration(milliseconds: 600));
          }
        }
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('large enough for a thumb, labelled, and readable', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final name in ['invited', 'asked', 'toss', 'teams', 'playing', 'wicket', 'timeout', 'finished']) {
      await show(tester, jsonDecode(jsonEncode(states[name])));
      await tester.pump(const Duration(seconds: 2));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline), reason: name);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: name);
      await expectLater(tester, meetsGuideline(textContrastGuideline), reason: name);
      await tester.pumpWidget(const SizedBox());
    }

    for (final size in const [Size(360, 640), Size(390, 844)]) {
      await show(tester, jsonDecode(jsonEncode(states['finished'])), size: size);
      await tester.tap(find.bySemanticsLabel('Watch highlights'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Match highlights'), findsOneWidget, reason: '$size');
      expect(find.text('Next highlight'), findsOneWidget, reason: '$size');
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline), reason: '$size');
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: '$size');
      await expectLater(tester, meetsGuideline(textContrastGuideline), reason: '$size');
      await tester.tap(find.text('Back to scorecard'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpWidget(const SizedBox());
    }
    semantics.dispose();
  });

  testWidgets('how they bat is said with one tap in a break', (tester) async {
    final (_, api) = await show(tester, _at('timeout'));
    await tester.tap(find.text('Attack'));
    await tester.pump(const Duration(seconds: 3));
    final sent = api.asked.lastWhere((a) => a.$1.startsWith('POST')).$2!;
    expect(sent['commands'], [
      {'kind': 'aggression', 'phase': 1, 'level': 3},
    ]);
    await tester.pumpWidget(const SizedBox());
  });

  Json copy(Json message) => jsonDecode(jsonEncode(message));

  testWidgets('both Glory managers can open live controls at phone and tablet widths', (tester) async {
    for (final size in const [Size(360, 640), Size(1280, 850)]) {
      for (final side in [0, 1]) {
        final message = copy(_at(null))..['cup'] = 7;
        message['teams'][0]['name'] = 'Willow Pavilion Cricket Club';
        message['teams'][1]['name'] = 'Harbour Nets Cricket Club';
        message['you']['side'] = side;
        await show(tester, message, size: size);
        expect(find.byType(Orders), findsOneWidget);
        await part(tester, 'Scorecard');
        await part(tester, 'Live');
        expect(find.byType(Orders), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'side $side at ${size.width}');
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  for (final size in const [Size(360, 640), Size(390, 844)]) {
    for (final text in [1.0, 2.0]) {
      testWidgets('every order of the moment can be reached and tapped at ${size.width.round()}, text x$text', (tester) async {
        const orders = [
          'How to bat',
          'Next batter',
          'Next bowler',
          'Tactics',
          'Impact Player',
          'Timeout',
          'Power Surge',
          'Retire a batter',
        ];
        final bar = find.byType(Orders), five = find.descendant(of: bar, matching: find.text('All out'));
        Finder button(String label) => find.ancestor(
          of: find.descendant(of: bar, matching: find.byWidgetPredicate((w) => w is Fits && w.texts.first == label)),
          matching: find.byType(Press),
        );
        bool whole(Finder button) {
          final at = tester.getRect(button), room = tester.getRect(bar);
          return at.left >= room.left && at.right <= room.right;
        }

        for (final kind in [null, 'wicket', 'timeout', 'injury', 'innings']) {
          final message = copy(_at(kind)), reason = '$kind at $size';
          await show(tester, message, text: text, size: size);
          final there = [
            for (final label in orders)
              if (button(label).evaluate().isNotEmpty) label,
          ];
          expect(there, isNotEmpty, reason: reason);
          if (there.any((l) => !whole(button(l)))) {
            final edge = tester.getRect(find.descendant(of: bar, matching: find.byType(SingleChildScrollView))).right;
            final cut = there.map((l) => tester.getRect(button(l))).where((r) => r.left < edge - 30 && r.right > edge);
            expect(cut, isNotEmpty, reason: 'the row does not show that it goes on, $reason');
          }
          final you = Game(message).you!, bats = message['play']['now']['batting'] == you.side;
          final asked = kind != null && bats && you.team!.may('aggression') && you.orders('aggression');
          for (final tab in ['Scorecard', 'Live']) {
            await part(tester, tab);
            expect(five.evaluate().length + button('How to bat').evaluate().length, asked ? 1 : 0, reason: '$tab, $reason');
          }
          await tester.pumpWidget(const SizedBox());

          for (final label in there) {
            final why = '$label, $reason';
            final (_, api) = await show(tester, copy(message), text: text, size: size);
            for (var i = 0; i < 25 && !whole(button(label)); i++) {
              await tester.drag(find.descendant(of: bar, matching: find.byType(SingleChildScrollView)), const Offset(-60, 0));
              await tester.pump(const Duration(seconds: 1));
            }
            expect(whole(button(label)), isTrue, reason: why);
            final on = tester.widget<Press>(button(label)).onTap != null;
            await tester.tap(button(label));
            for (var i = 0; i < 4; i++) {
              await tester.pump(const Duration(milliseconds: 400));
            }
            final sent = api.asked.where((a) => a.$1.startsWith('POST'));
            if (label == 'Timeout') {
              expect(sent, on ? hasLength(1) : isEmpty, reason: why);
            } else if (label == 'Tactics') {
              expect(find.byType(PlanPage), on ? findsOneWidget : findsNothing, reason: why);
            } else {
              expect(find.byType(Sheet), findsOneWidget, reason: why);
            }
            if (label == 'How to bat') {
              final hardest = find.widgetWithText(Way, 'All out');
              await tester.ensureVisible(hardest);
              await tester.pump();
              await tester.tap(hardest);
              await tester.pump(const Duration(seconds: 1));
              expect(sent.last.$2!['commands'].single, containsPair('level', 4), reason: why);
            }
            await tester.pumpWidget(const SizedBox());
          }
        }
      });
    }
  }

  testWidgets('below the picture stand the last ball, the crease, the own tactics and the readings', (tester) async {
    final Json message = copy(_at(null));
    message['day']['first'] = {'wear': 0.12, 'damp': 0, 'outfield': 0, 'ball': 0, 'dew': 0, 'light': 1, 'rain': 0};
    message['play']['air'] = {'temperature': 19.4, 'humidity': 0.78};
    message['play']['powerplay'] = {'over': 2, 'of': 4};
    final next = _record().firstWhere((m) => m['type'] == 'event' && m['number'] > message['event'] && m['ball'] != null);
    var now = _ms(next['at']) - 1000;
    final (room, _) = await show(tester, message, device: () => now);
    for (final said in ['Over 2 of 4', 'Pressure', 'Reviews and timeouts', 'How you bat', 'The match', '19°C', '78%', '12%']) {
      expect(find.text(said, skipOffstage: false), findsWidgets, reason: said);
    }
    Finder head(Json e) => find.text('Ball ${e['ball']['over']}.${e['ball']['number'] + 1}');
    final before = Event(room.events.lastWhere((e) => e.ball != null).j);
    room.receive({...next, 'takes': 6000});
    now += 2000;
    await tester.pump(const Duration(seconds: 2));
    expect(head(before.j), findsOneWidget);
    expect(head(next), findsNothing);
    now += 6000;
    await tester.pump(const Duration(seconds: 6));
    expect(head(next), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('over the picture the part of the innings is named only while it has rules of its own', (tester) async {
    Future<void> look(int over, int fieldPhase, String? label, {Json? powerplay}) async {
      final Json message = copy(_at(null));
      (message['play'] as Json)['powerplay'] = powerplay;
      (message['play']['now'] as Json).addAll({'over': over, 'fieldPhase': fieldPhase, 'pressure': 0.0, 'freeHit': false});
      await show(tester, message);
      final signs = [for (final s in tester.widgetList<Sign>(find.byType(Sign))) s.text];
      expect(signs, label == null ? isEmpty : [label], reason: 'over $over');
      await tester.pumpWidget(const SizedBox());
    }

    await look(3, 0, 'Powerplay', powerplay: {'over': 4, 'of': 6});
    await look(10, 1, null);
    await look(10, 0, 'Power Surge', powerplay: {'over': 1, 'of': 2, 'surge': true});
    await look(18, 2, null);
  });

  for (final text in [1.0, 2.0]) {
    /// The last state while both innings are known.
    Json chase() {
      final Json m = {...whole, ..._record().lastWhere((m) => m['type'] == 'turn' && m['play'] != null), 'type': 'match'};
      final Json play = m['play'];
      return copy({
        ...m,
        'play': {
          ...play,
          'cards': [(last['play']['cards'] as List).first, (play['cards'] as List).last],
        },
      });
    }

    final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable();

    testWidgets('before the first ball it says who opens, text x$text', (tester) async {
      final message = copy(_at(null));
      (message['play']['cards'] as List).first.addAll({
        'runs': 0, 'wickets': 0, 'balls': 0, 'deliveries': 0, 'bat': <Json>[], 'bowl': <Json>[], //
      });
      message['event'] = 0;
      await show(tester, message, text: text);
      for (final said in ['They bat first, 20 overs', 'Who opens', 'Faces first', 'Other end']) {
        expect(find.text(said, skipOffstage: false), findsOneWidget, reason: said);
      }
      await part(tester, 'Commentary');
      expect(find.text('Before the first ball'), findsOneWidget);
      await part(tester, 'Scorecard');
      expect(find.text('Batting order'), findsOneWidget);
      expect(find.text('Bowling', skipOffstage: false), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the totals choose the innings while it is played, text x$text', (tester) async {
      final message = chase(), cards = message['play']['cards'] as List;
      await show(tester, message, text: text);
      await part(tester, 'Scorecard');
      for (final i in [0, 1]) {
        final Json card = cards[i];
        final total = find.bySemanticsLabel(RegExp('^${message['teams'][card['batting']]['name']}'));
        await tester.tap(total.first);
        await tester.pump(const Duration(seconds: 1));
        final Json batter = (card['bat'] as List).first;
        // The live part stays behind it, with figures of its own
        final row = find.descendant(
          of: find.byType(CardTab),
          matching: find.byWidgetPredicate((w) => w is FigureLine && w.who == batter['player'], skipOffstage: false),
          skipOffstage: false,
        );
        expect(row, findsWidgets, reason: 'innings $i');
        expect(tester.widget<FigureLine>(row.first).figures.first, '${batter['runs']}');
      }
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the commentary has the latest overs, and the earlier ones when asked, text x$text', (tester) async {
      await show(tester, chase(), text: text);
      await part(tester, 'Commentary');
      final older = find.text('Earlier overs');
      await tester.scrollUntilVisible(older, 400, scrollable: list.first, maxScrolls: 200);
      await tester.ensureVisible(older);
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('Over 1,', skipOffstage: false), findsNothing);
      await tester.tap(older);
      await tester.pump(const Duration(seconds: 1));
      expect(older, findsNothing);
      await tester.scrollUntilVisible(find.textContaining('Over 1,'), 400, scrollable: list.first, maxScrolls: 200);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the commentary says who comes in, how a side stands and who did best, text x$text', (tester) async {
      final message = copy(states['finished']!), cards = message['play']['cards'] as List, said = <String>{};
      for (final Json card in cards) {
        await show(tester, copy(message), text: text);
        await part(tester, 'Commentary');
        await tester.tap(find.bySemanticsLabel(RegExp('^${message['teams'][card['batting']]['name']}')).hitTestable().first);
        await tester.pump(const Duration(seconds: 1));
        final place = tester.state<ScrollableState>(list.first).position;
        for (var end = false; !end;) {
          end = place.pixels >= place.maxScrollExtent;
          said.addAll([for (final t in tester.widgetList<RichText>(find.byType(RichText))) t.text.toPlainText()]);
          place.jumpTo(min(place.pixels + 300, place.maxScrollExtent));
          await tester.pump();
        }
        await tester.pumpWidget(const SizedBox());
      }
      for (final words in [
        r'^First Name\w+ comes in\.$|^Name\w+ comes in\.$',
        r'^After \d+ overs, run rate \d+\.\d\d\. .+ in \d',
        r'^Strategic timeout, .+ are \d+/\d+ after [\d.]+ overs',
        r' end on .+ made \d+ from \d+ balls, .+ took \d for \d+\.',
        r'^.+ won by \d+ (run|wicket)s?\.$',
      ]) {
        expect(said.where(RegExp(words).hasMatch), isNotEmpty, reason: words);
      }
    });

    testWidgets('the best of both sides stand on the finished scorecard, text x$text', (tester) async {
      final message = copy(states['finished']!), cards = message['play']['cards'] as List;
      await show(tester, message, text: text);
      await tester.scrollUntilVisible(find.text('Best of both sides'), 200, scrollable: list.first);
      final best = tester.widget<BestOfBoth>(find.byType(BestOfBoth, skipOffstage: false)).feats!;
      for (final Json card in cards.take(2)) {
        final runs = [for (final b in card['bat'] as List) b['runs'] as int].reduce(max);
        expect(best[card['batting']].map((f) => f.figure), contains(startsWith('$runs')));
        final wickets = [for (final b in card['bowl'] as List) b['wickets'] as int].reduce(max);
        expect(best[1 - (card['batting'] as int)].map((f) => f.figure), contains(startsWith('$wickets/')));
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('who is invited chooses a team and wears its shirt', (tester) async {
    final (_, api) = await show(tester, copy(states['asked']!), size: const Size(390, 844));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Accept'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.bySemanticsLabel('Squad 1'));
    await tester.pump(const Duration(seconds: 1));
    final next = find.text('Set up your team');
    await tester.ensureVisible(next);
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Start match'));
    await tester.pump(const Duration(seconds: 3));
    expect(api.asked.lastWhere((a) => a.$1.endsWith('/accept')).$2, containsPair('squad', 's1'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the assistant finishes an innings when asked, and gives it back', (tester) async {
    Json now(List<String> more) {
      final m = copy(_at(null));
      m['you']['may'] = [...m['you']['may'] as List, ...more];
      m['assistant'] = [more.contains('back'), false];
      return m;
    }

    final button = find.text('Finish innings for me', skipOffstage: false);
    var (_, api) = await show(tester, now(const []));
    expect(button, findsNothing);
    await tester.pumpWidget(const SizedBox());
    (_, api) = await show(tester, now(['finish']));
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await tester.pump(const Duration(seconds: 3));
    expect(api.asked.lastWhere((a) => a.$1.startsWith('POST')).$2!['kind'], 'finish');
    await tester.pumpWidget(const SizedBox());

    (_, api) = await show(tester, now(['back']));
    expect(find.textContaining('Manager away'), findsNothing);
    expect(find.text('Timeout'), findsNothing);
    await tester.tap(find.text('Take over'));
    await tester.pump(const Duration(seconds: 3));
    expect(api.asked.lastWhere((a) => a.$1.startsWith('POST')).$2!['kind'], 'back');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a timeout keeps its place, and says when it cannot be called', (tester) async {
    for (final (change, says, works) in <(void Function(Json m), String, bool)>[
      ((_) {}, 'From over 6', false),
      ((m) => m['play']['now']['over'] = 6, 'Call it', true),
      ((m) => m['play']['sides'][0]['timeouts'] = {'left': 0, 'from': 0, 'to': 0}, 'Used', false),
    ]) {
      final m = copy(_at(null));
      change(m);
      final (_, api) = await show(tester, m);
      await tester.tap(find.byWidgetPredicate((w) => w is Fits && w.texts.first == 'More'));
      await tester.pump(const Duration(seconds: 1));
      final choice = find.text(says);
      expect(choice, findsOneWidget, reason: says);
      await tester.ensureVisible(choice);
      await tester.pump();
      await tester.tap(choice, warnIfMissed: false);
      await tester.pump(const Duration(seconds: 3));
      expect(api.asked.where((a) => a.$1.startsWith('POST')), works ? hasLength(1) : isEmpty, reason: says);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a match that is gone says so, and one that did not load can be tried again', (tester) async {
    final s = session(FakeApi());
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: const MatchPage(2)),
      ),
    );
    final again = find.widgetWithText(FilledButton, 'Try again');
    for (final (code, passes) in [('internal', true), ('no_match', false)]) {
      (s.link as DeadLink).watcher.receive({
        'type': 'error',
        'match': 2,
        'error': {'code': code, 'message': 'Why it is so.'},
      });
      await tester.pump();
      expect(find.text('Why it is so.'), findsOneWidget);
      expect(again, passes ? findsOneWidget : findsNothing);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a batter who also stands in the field of the other side is drawn twice', (tester) async {
    final next = _record().firstWhere((m) => m['type'] == 'event' && m['number'] > _at(null)['event'] && m['ball'] != null);
    final counts = <int>{};
    for (final same in [false, true]) {
      var now = _ms(next['at']) - 1000;
      final (room, _) = await show(tester, _at(null), device: () => now);
      final e = copy(next);
      if (same) e['ball']['batter'] = (e['ball']['field'] as List).first['player'];
      room.receive({...e, 'takes': 6000});
      now += 1500;
      await tester.pump(const Duration(milliseconds: 1500));
      final canvas = TestRecordingCanvas();
      final ball = find.descendant(of: find.byType(BallView), matching: find.byType(CustomPaint)).last;
      tester.renderObject<RenderCustomPaint>(ball).painter!.paint(canvas, tester.getSize(ball));
      counts.add(canvas.invocations.where((i) => i.invocation.memberName == #drawCircle).length);
      await tester.pumpWidget(const SizedBox());
    }
    expect(counts, hasLength(1));
  });

  testWidgets('while a ball is on its way only it is drawn again, not the ground below it nor the page', (tester) async {
    final next = _record().firstWhere((m) => m['type'] == 'event' && m['number'] > _at(null)['event'] && m['ball'] != null);
    var now = _ms(next['at']) - 1000;
    final (room, _) = await show(tester, _at(null), device: () => now);
    // The record was played at forty times the speed.
    room.receive({...next, 'takes': 6667});
    // Until the words of the new ball stand still.
    for (var i = 0; i < 18; i++) {
      now += 100;
      await tester.pump(const Duration(milliseconds: 100));
    }
    final view = find.byType(BallView);
    final layers = [
      for (final e in find.descendant(of: view, matching: find.byType(RepaintBoundary)).evaluate())
        e.renderObject! as RenderRepaintBoundary,
    ];
    final page = tester.renderObject<RenderRepaintBoundary>(
      find.descendant(of: find.byType(MatchPage), matching: find.byType(RepaintBoundary)).first,
    );
    final drawn = <RenderRepaintBoundary, int>{
      for (final l in [...layers, page]) l: l.debugSymmetricPaintCount + l.debugAsymmetricPaintCount,
    };
    for (var i = 0; i < 5; i++) {
      now += 16;
      await tester.pump(const Duration(milliseconds: 16));
    }
    int more(RenderRepaintBoundary l) => l.debugSymmetricPaintCount + l.debugAsymmetricPaintCount - drawn[l]!;
    expect(more(layers.last), greaterThanOrEqualTo(5));
    expect(layers.take(layers.length - 1).map(more), everyElement(0));
    expect(more(page), 0);
    // Once everybody stands still nothing is drawn any more.
    for (var i = 0; i < 40; i++) {
      now += 1000;
      await tester.pump(const Duration(seconds: 1));
    }
    final rests = more(layers.last);
    for (var i = 0; i < 5; i++) {
      now += 16;
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(more(layers.last), rests);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a ball is heard once, as it happens, and nothing of one that came late', (tester) async {
    var now = 0;
    final heard = <(Object?, int)>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('cricket/phone'), (call) async {
      if (call.method == 'play') heard.add((call.arguments, now));
      return null;
    });
    final four = _record().firstWhere((m) => m['ball']?['boundary'] == 4 && m['number'] > _at(null)['event']);
    final before = {..._at(null), 'event': four['number'] - 1}, starts = _ms(four['at']);
    // At 24 m/s: at the bat after .75 s, behind it or over the rope 2 s later. Without a run the server sends no `dead`.
    for (final (kind, late, change, sign, sounds) in <(String, int, Json, String?, List<(String, double)>)>[
      ('four', 0, {'boundary': 4, 'contact': 'bat'}, 'Four', [('pitch', 0.52), ('bat1', 0.75), ('four', 2.75)]),
      ('six', 0, {'boundary': 6, 'contact': 'bat'}, 'Six', [('pitch', 0.52), ('bat1', 0.75), ('six', 2.75)]),
      ('caught', 0, _outBy('caught', 'bat'), 'Wicket', [('pitch', 0.52), ('bat1', 0.75), ('wicket', 2.75)]),
      ('bowled', 0, _outBy('bowled', 'none'), 'Wicket', [('pitch', 0.52), ('wicket', 0.836)]),
      ('dot', 0, {'boundary': 0, 'contact': 'pad'}, null, [('pitch', 0.52)]),
      ('late', 60000, {'boundary': 4, 'contact': 'bat'}, null, []),
    ]) {
      now = starts - 500 + late;
      final (room, _) = await show(tester, before, device: () => now);
      heard.clear();
      final Json was = four['ball'];
      room.receive({
        ...four,
        'takes': 6000,
        'ball': <String, dynamic>{
          ...was,
          'shot': 'drive',
          ...change,
          'tracking': <String, dynamic>{...was['tracking'], 'pitched': true, 'bounceY': 6.0, 'speed': 24.0, 'end': 2.0, 'dead': 0},
        },
      });
      final there = starts + 900 + 2750;
      int? signed;
      for (var i = 0; i < 320; i++) {
        now += 25;
        await tester.pump(const Duration(milliseconds: 25));
        if (sign != null && signed == null && find.text(sign).evaluate().isNotEmpty) signed = now;
        if (late == 0 && now < there) expect(room.events.lastOrNull?.number, isNot(four['number']), reason: '$kind is known early');
      }
      expect(
        [for (final (name, _) in heard) (name! as String).replaceAll('Against', '')],
        [for (final (name, _) in sounds) name],
        reason: kind,
      );
      for (final (i, (name, seconds)) in sounds.indexed) {
        final at = heard[i].$2 - starts - 900;
        // A caught ball is a wicket only once the page may say so.
        expect(
          at,
          inInclusiveRange(1000 * seconds - 1, 1000 * seconds + (kind == 'caught' && name == 'wicket' ? 600 : 60)),
          reason: '$kind: $name',
        );
      }
      if (sign != null) expect(signed, greaterThanOrEqualTo(there), reason: kind);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('that a ball is reviewed is said once the ball is dead, and how it ended after the review', (tester) async {
    final next = _record().firstWhere((m) => m['ball'] != null && m['number'] > _at(null)['event']);
    final starts = _ms(next['at']);
    var now = starts - 500;
    final (room, _) = await show(tester, {..._at(null), 'event': next['number'] - 1}, device: () => now);
    final Json was = next['ball'];
    room.receive({
      ...next,
      'takes': 14000,
      'ball': <String, dynamic>{
        ...was,
        ..._outBy('lbw', 'pad'),
        'review': {'by': 0, 'asker': was['batter'], 'given': true, 'out': true, 'umpiresCall': false},
        'tracking': <String, dynamic>{...was['tracking'], 'speed': 24.0, 'end': 0.5, 'dead': 0},
      },
    });
    int? checking, out;
    for (; now < starts + 15000; now += 25) {
      await tester.pump(const Duration(milliseconds: 25));
      if (find.textContaining('third umpire').evaluate().isNotEmpty) checking ??= now - starts;
      if (find.textContaining('Out: ').evaluate().isNotEmpty) out ??= now - starts;
    }
    // Run-up of 1 s, at the bat after .75 s, dead .5 s later.
    expect(checking, inInclusiveRange(2250, 2350));
    expect(out, greaterThanOrEqualTo(12500));
    await tester.pumpWidget(const SizedBox());
  });

  for (final calm in [false, true]) {
    testWidgets('of a wicket, a six and a review one text is in sight at a time${calm ? ', also without animations' : ''}', (tester) async {
      if (calm) {
        tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      }
      final next = _record().firstWhere((m) => m['ball'] != null && m['number'] > _at(null)['event']);
      final Json was = next['ball'], before = {..._at(null), 'event': next['number'] - 1};
      final starts = _ms(next['at']);
      final band = find.byWidgetPredicate((w) => '${w.runtimeType}' == '_Band');
      final parts = find.descendant(of: band, matching: find.byType(FadeTransition));
      List<String> seen() => [
        for (final e in parts.evaluate())
          if ((e.widget as FadeTransition).opacity.value > 0)
            tester.widget<Text>(find.descendant(of: find.byElementPredicate((x) => x == e), matching: find.byType(Text)).first).data!,
      ];
      const checks = 'The third umpire is checking';
      for (final (kind, change, takes, said) in <(String, Json, int, List<Object>)>[
        ('wicket', _outBy('caught', 'bat'), 6000, ['Wicket', startsWith('Out: ')]),
        ('six', {'boundary': 6, 'contact': 'bat'}, 6000, ['Six', startsWith('Six, ')]),
        (
          'review',
          {
            ..._outBy('lbw', 'pad'),
            'review': {'by': 0, 'asker': was['batter'], 'given': true, 'out': true, 'umpiresCall': false},
          },
          14000,
          [checks, 'Wicket', startsWith('Out: ')],
        ),
      ]) {
        // Whether the next ball waits, or comes while the big moment is still there.
        for (final waits in [true, false]) {
          var now = starts - 500;
          final (room, _) = await show(tester, before, device: () => now);
          final first = {
            ...next,
            'takes': takes,
            'ball': <String, dynamic>{
              ...was,
              'review': null,
              ...change,
              'tracking': <String, dynamic>{...was['tracking'], 'speed': 24.0, 'end': 2.0, 'dead': 0},
            },
          };
          final then = starts + takes + (waits ? 4000 : 0);
          final second = {
            ...first,
            'number': next['number'] + 1,
            'at': DateTime.fromMillisecondsSinceEpoch(then, isUtc: true).toIso8601String(),
            'ball': <String, dynamic>{...was, 'review': null, 'bowler': was['batter'], 'batter': was['bowler']},
          };
          room
            ..receive(first)
            ..receive(second);
          final texts = <String>[];
          while (now < then + 1000) {
            now += 10;
            await tester.pump(const Duration(milliseconds: 10));
            final all = seen();
            expect(all.length, lessThan(2), reason: '$kind, ${now - starts} ms: $all');
            if (all.isNotEmpty && all.single != texts.lastOrNull) texts.add(all.single);
          }
          final from = texts.indexWhere((t) => t.contains(' to '));
          // Without a wait there may be no time left for the last of them.
          final shown = waits || texts.length == from + said.length + 2 ? said : said.take(said.length - 1);
          expect(texts.sublist(from), [contains(' to '), ...shown, contains(' to ')], reason: '$kind: $texts');
          await tester.pumpWidget(const SizedBox());
        }
      }
    });
  }

  /// The page just before the last ball, and what comes of the match after that.
  Future<(MatchRoom, void Function(int ms), List<Json>)> nearEnd(
    WidgetTester tester, {
    int slow = 6000,
    Size size = const Size(390, 844),
  }) async {
    final all = _record(), ball = all.lastWhere((m) => m['type'] == 'event' && m['ball'] != null);
    final before = all.lastWhere((m) => m['type'] == 'turn' && m['play'] != null && (m['event'] as int) < (ball['number'] as int));
    final starts = _ms(ball['at']);
    var now = starts - 500;
    final (room, _) = await show(
      tester,
      {...all.first, ...before, 'type': 'match', 'endsAt': null, 'break': null, 'event': ball['number'] - 1},
      size: size,
      device: () => now,
    );
    String later(Object? time) => DateTime.fromMillisecondsSinceEpoch(_ms(time) + slow, isUtc: true).toIso8601String();
    return (
      room,
      (int ms) => now += ms,
      [
        {...ball, 'takes': slow},
        for (final m in all.skip(all.indexOf(ball) + 1)) {...m, if (m['at'] != null) 'at': later(m['at'])},
      ],
    );
  }

  testWidgets('whoever saw the last ball stays on the ground, watches it and others of the over again, and asks for the report', (
    tester,
  ) async {
    final (room, wait, rest) = await nearEnd(tester);
    Future<void> pass(int ms) async {
      for (var i = 0; i < ms; i += 50) {
        wait(50);
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    final again = find.text('Watch again'), stop = find.text('Stop'), report = find.text('Match report');
    rest.forEach(room.receive);
    await pass(3000);
    expect(again, findsNothing);
    await pass(6000);
    expect(room.game.status, 'finished');
    expect(find.byType(BallView), findsOneWidget);
    final last = room.film.value!, events = room.events.length;

    await tester.tap(again);
    await pass(100);
    expect(room.shown.value!.event.number, last.event.number);
    expect(room.shown.value!.seconds(room.link.now), lessThan(0));
    expect(again, findsNothing);
    await tester.tap(stop);
    await pass(100);
    expect(room.shown.value, same(last));

    // By itself it is over after the time of the ball.
    await tester.tap(again);
    await pass(5800);
    expect(stop, findsOneWidget);
    await pass(400);
    expect(stop, findsNothing);
    expect(again, findsOneWidget);
    expect(room.shown.value, same(last));

    final first = room.events.firstWhere((e) => e.ball?.over == last.event.ball!.over && e.innings == last.event.innings);
    expect(first.number, isNot(last.event.number));
    await tester.tap(find.bySemanticsLabel(RegExp('^Replay: ')).first);
    await pass(100);
    expect(room.shown.value!.event.number, first.number);
    expect(find.text('Ball ${first.ball!.over}.${first.ball!.number + 1}'), findsOneWidget);
    expect(room.film.value, same(last));
    expect(room.events, hasLength(events));

    await tester.tap(report);
    await pass(600);
    expect(find.byType(BallView), findsNothing);
    expect(room.again, isNull);
    await tester.tap(find.bySemanticsLabel('Watch highlights'));
    await pass(600);
    expect(find.text('Match highlights'), findsOneWidget);
    expect(find.byType(BallView), findsOneWidget);
    await tester.tap(find.text('Commentary on'));
    await pass(100);
    expect(find.text('Commentary off'), findsOneWidget);
    await tester.tap(find.text('Full screen'));
    await pass(100);
    expect(find.text('Exit full screen'), findsOneWidget);
    expect(find.byType(BallView), findsOneWidget);
    await tester.tap(find.text('Exit full screen'));
    await pass(100);
    expect(find.text('Full screen'), findsOneWidget);
    await tester.tap(find.text('Next highlight'));
    await pass(100);
    expect(room.again?.event.number, isNot(first.number));
    await tester.tap(find.text('Back to scorecard'));
    await pass(600);
    expect(room.again, isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('highlights show batting and bowling for five seconds at the innings break', (tester) async {
    await show(tester, jsonDecode(jsonEncode(states['finished'])), size: const Size(390, 844));
    await tester.tap(find.bySemanticsLabel('Watch highlights'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final inningsBreak = find.textContaining('Innings break ·');
    for (var i = 0; i < 50 && inningsBreak.evaluate().isEmpty; i++) {
      await tester.tap(find.text('Next highlight'));
      await tester.pump();
    }
    expect(inningsBreak, findsOneWidget);
    expect(find.text('Batting'), findsOneWidget);
    expect(find.text('Bowling'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 4999));
    expect(inningsBreak, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    expect(inningsBreak, findsNothing);
    expect(find.byType(BallView), findsOneWidget);
    await tester.tap(find.text('Back to scorecard'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  });

  testWidgets('whoever was not there at the last ball finds the report', (tester) async {
    for (final away in ['late', 'put away', 'behind another page']) {
      final (room, wait, rest) = await nearEnd(tester);
      if (away == 'late') wait(60000);
      if (away == 'put away') {
        for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
      }
      if (away == 'behind another page') {
        Navigator.push(tester.element(find.byType(BallView)), MaterialPageRoute<void>(builder: (_) => const Scaffold())).ignore();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }
      rest.forEach(room.receive);
      for (var i = 0; i < 180; i++) {
        wait(50);
        await tester.pump(const Duration(milliseconds: 50));
      }
      if (away == 'put away') {
        for (final state in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pump();
      }
      if (away == 'behind another page') {
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }
      expect(room.game.status, 'finished', reason: away);
      expect(find.text('Match report', skipOffstage: false), findsNothing, reason: away);
      expect(find.text('Analysis', skipOffstage: false), findsOneWidget, reason: away);
      await tester.pumpWidget(const SizedBox());
    }
  });

  test('the next ball of the match ends what is watched again', () {
    final record = _record(),
        balls = [
          for (final m in record)
            if (m['type'] == 'event') m,
        ];
    var now = _ms(balls[20]['at']) + 60000;
    final room = MatchRoom(FakeApi(), DeadLink(device: () => now), 2)..receive(record.first);
    room.receive({'type': 'events', 'match': 2, 'events': balls.take(20).toList()});
    final last = room.film.value!;
    room.replay(room.events.firstWhere((e) => e.ball != null));
    expect(room.shown.value, isNot(same(last)));
    expect(room.film.value, same(last));
    final next = balls.skip(20).firstWhere((m) => m['ball'] != null);
    now = _ms(next['at']) - 10;
    room.receive({'type': 'events', 'match': 2, 'events': balls.sublist(20, balls.indexOf(next) + 1)});
    expect(room.again, isNotNull);
    now += 20;
    room.receive({'type': 'events', 'match': 2, 'events': <Json>[]});
    expect(room.again, isNull);
    expect(room.shown.value!.event.number, next['number']);
    room.dispose();
  });

  testWidgets('tactics are changed in a break and sent as the commands that changed', (tester) async {
    final (_, api) = await show(tester, _at('timeout'));
    await tester.tap(find.text('Tactics'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(TabBar), matching: find.text('Tactics')).last);
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getCenter(find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Batting, Middle overs')) +
          const Offset(120, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use these tactics'));
    await tester.pump(const Duration(seconds: 3));
    final sent = api.asked.lastWhere((a) => a.$1.startsWith('POST')).$2!;
    expect(sent['kind'], 'orders');
    expect(sent['commands'], [
      {'kind': 'aggression', 'phase': 1, 'level': 4},
    ]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the result stands above the card, and a match without an analysis shows the rest', (tester) async {
    addTearDown(() => analysed = true);
    final message = jsonEncode(states['finished']);
    final page = find.descendant(of: find.byType(ReportTab), matching: find.byType(Scrollable)).first;
    Future<void> to(Finder what) => tester.scrollUntilVisible(what, 100, scrollable: page);
    for (final text in [1.0, 2.0]) {
      await show(tester, jsonDecode(message), text: text);
      await part(tester, 'Analysis');
      await to(find.text('Worm'));
      await to(find.text('Best partnerships'));
      await to(find.text('Batter against bowler'));
      await tester.pumpWidget(const SizedBox());
    }

    analysed = false;
    await show(tester, jsonDecode(message));
    await part(tester, 'Analysis');
    await tester.pump(const Duration(seconds: 15));
    await to(find.text('Your timeouts'));
    expect(find.text('Worm'), findsNothing);
    expect(find.textContaining('not begun'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an analysis that came before the last ball was shown is asked for once more', (tester) async {
    for (final (times, asked) in [(1, 2), (9, 2), (0, 1)]) {
      early = times;
      final (_, api) = await show(tester, jsonDecode(jsonEncode(states['finished'])));
      await part(tester, 'Analysis');
      await tester.pump(const Duration(seconds: 20));
      expect(api.asked.where((a) => a.$1.endsWith('/analysis')), hasLength(asked));
      await tester.pumpWidget(const SizedBox());
    }
    early = 0;
  });

  testWidgets('time-outs are judged after the match', (tester) async {
    judged = false;
    final (room, _) = await show(tester, jsonDecode(jsonEncode({...states['finished']!, 'you': null})));
    await part(tester, 'Analysis');
    expect(find.textContaining('This takes some seconds'), findsOneWidget);
    judged = true;
    room.receive({'type': 'timeouts', 'match': 2});
    await tester.pump();
    await tester.pump();
    expect(find.text('Helped'), findsOneWidget);
    expect(find.text('No clear effect'), findsOneWidget);
    expect(find.textContaining('2000 times'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a match of a cup with its own players has their names', (tester) async {
    final Json message = jsonDecode(jsonEncode({..._at(null), 'cup': 7}));
    (message['teams'][0]['squad'] as List).add('own');
    final (_, api) = await show(tester, message);
    await tester.pump();
    expect(tester.element(find.byType(BallView)).session.players['own']?.name, 'Orlo own');
    expect(api.asked.where((a) => a.$1.endsWith('/players')).length, 1);
    await tester.pumpWidget(const SizedBox());
  });

  test('a match says its stage, and a friendly match none', () {
    for (final stage in ['league', 'final']) {
      final room = MatchRoom(FakeApi(), DeadLink(), 7)..receive({...whole, 'cup': 3, 'fixture': 9, 'stage': stage});
      expect(room.game.stage, stage);
      room.dispose();
    }
    expect(Game({...whole}..remove('stage')).stage, isNull);
  });

  test('players who share a surname are told apart', () {
    expect(callNames({'a': 'Orlo Fenwick', 'b': 'Dax Merrow', 'c': 'Milo Merrow', 'd': 'Tavi Thorn', 'e': 'Tomas Thorn'}).values, [
      'Fenwick',
      'D Merrow',
      'M Merrow',
      'Tavi Thorn',
      'Tomas Thorn',
    ]);
  });

  test('a computer team says who runs it, when it has a name', () {
    String runner(String manager, bool computer) => Side({'manager': manager, 'computer': computer}).runner;
    expect([runner('Orlo Fenwick', true), runner('', true), runner('rival', false)], ['Orlo Fenwick, computer', 'Computer', 'rival']);
  });

  test('a side that is all out has no ten behind its runs', () {
    final whole = Innings({'runs': 125, 'wickets': 10, 'end': 'all out'}), short = Innings({'runs': 8, 'wickets': 2, 'end': 'all out'});
    expect([whole.score, whole.at(125, 10, tight: true), whole.at(90, 7)], ['125 all out', '125', '90/7']);
    expect([short.score, short.at(3, 1)], ['8 all out', '3/1']);
    expect(Innings({'runs': 90, 'wickets': 7, 'end': 'overs'}).score, '90/7');
  });

  testWidgets('the setting for 3D is there only with a 3D view', (tester) async {
    addTearDown(() => scene3d = null);
    for (final view in [null, (MatchRoom _, Widget flat) => flat]) {
      scene3d = view;
      await tester.pumpWidget(
        SessionScope(
          key: UniqueKey(),
          session: session(FakeApi()),
          child: MaterialApp(theme: theme, home: const SettingsPage()),
        ),
      );
      expect(find.text('Sound'), findsOneWidget);
      expect(find.text('3D match'), view == null ? findsNothing : findsOneWidget);
    }
  });

  testWidgets('without the 3D view everything is there', (tester) async {
    expect(scene3d, isNull);
    await show(tester, _at(null));
    expect(find.byType(BallView), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('a match and its cup are told apart', () {
    final Watcher room = MatchRoom(FakeApi(), DeadLink(), 7);
    expect((room.kind, room.id), ('match', 7));
    expect(room.request, {'type': 'watch', 'match': 7});
  });
}
