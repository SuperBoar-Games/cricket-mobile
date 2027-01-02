/// Matches of a cup and the way through a season, from a cup without dates to its champion.
library;

import 'dart:convert';

import 'package:cricket/cup.dart';
import 'package:cricket/cup_matches.dart';
import 'package:cricket/fixture.dart';
import 'package:cricket/fixtures.dart';
import 'package:cricket/match.dart';
import 'package:cricket/models.dart';
import 'package:cricket/room.dart';
import 'package:cricket/scene.dart';
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

const _names = [
  'Bremen Badgers', 'The Extraordinarily Long Wanderers', 'Hampi Chariots', 'Spiti Yetis', //
  'Harbour Herons', 'Jhansi Rebels', 'Tirupati Eagles', 'Kaziranga Rhinos',
];

/// Home and away in every round, so that each team plays once in it.
List<(int, int)> _round(int teams, int round) {
  final others = [for (var i = 2; i <= teams; i++) i], turn = (round - 1) % (teams - 1);
  final ring = [1, ...others.skip(turn), ...others.take(turn)];
  return [for (var i = 0; i < teams ~/ 2; i++) round.isOdd ? (ring[i], ring[teams - 1 - i]) : (ring[teams - 1 - i], ring[i])];
}

Json _fixture(int id, int round, int home, int away, {String stage = 'league', DateTime? at, int? winner}) => {
  'id': id, 'stage': stage, 'round': round, 'slot': round.isOdd ? 'night' : 'day', 'home': home, 'away': away, 'host': home, //
  'ground': 'M. Chinnaswamy Stadium', 'pitch': 'flat', 'strip': null, 'startsAt': at?.toUtc().toIso8601String(), //
  'proposal': null, 'startedAt': null, 'match': winner == null ? null : 100 + id, //
  'result': winner == null
      ? null
      : {
          'winner': winner, 'text': '${_names[winner - 1]} won by ${id + 1} runs', 'abandoned': false, 'awarded': false, //
          'runs': [181, 163], 'wickets': [4, 10], 'balls': [120, 113], 'allOut': [false, true], //
        },
};

/// A cup with [played] rounds behind it. The team of the manager wins the even rounds.
Json _cup({
  int teams = 8,
  int played = 6,
  bool dated = true,
  String status = 'league',
  List<Json> more = const [],
  int? champion,
  Json? me,
}) {
  final rounds = 2 * (teams - 1), start = DateTime.now().add(const Duration(hours: 20));
  DateTime? at(int round) => dated ? start.add(Duration(days: round - played - 1)) : null;
  final m = cupMessage(
    status: status,
    me: me ?? you(can: ['times'], auction: false),
    teams: [for (var i = 1; i <= teams; i++) team(i, _names[i - 1], manager: i == 1 ? 'me' : null)],
  );
  (m['state'] as Json).addAll({
    'champion': champion,
    'trades': <Json>[],
    'rounds': [
      for (var r = 1; r <= rounds; r++) {'round': r, 'stage': 'league', 'startsAt': at(r)?.toUtc().toIso8601String(), 'open': r > played},
      for (final (i, stage) in ['q1', 'elim', 'q2', 'final'].indexed)
        {'round': rounds + 1 + i, 'stage': stage, 'startsAt': at(rounds + 1 + i)?.toUtc().toIso8601String(), 'open': false},
    ],
    'fixtures': [
      for (var r = 1; r <= rounds; r++)
        for (final (i, (home, away)) in _round(teams, r).indexed)
          _fixture(r * 10 + i, r, home, away, at: at(r), winner: r > played ? null : (r.isEven == (home == 1) ? home : away)),
      ...more,
    ],
    'table': [
      for (var i = 1; i <= teams; i++)
        {
          'team': i, 'played': played, 'won': played ~/ 2, 'lost': played - played ~/ 2, 'tied': 0, 'noResult': 0, 'points': played, //
          'netRunRate': 0.4,
          'form': [for (var r = 0; r < played && r < 5; r++) r.isEven ? 'L' : 'W'],
          'streak': 1,
          'behind': 0,
          'place': '', //
        },
    ],
  });
  return m;
}

List<Json> _all(Json m) => (m['state']['fixtures'] as List).cast<Json>();
Json _own(Json m, int round) => _all(m).firstWhere((f) => f['round'] == round && (f['home'] == 1 || f['away'] == 1));

final _soon = DateTime.now().add(const Duration(hours: 3)), _ago = DateTime.now().subtract(const Duration(hours: 40));

Json _live() {
  final m = _cup();
  _own(m, 7)
    ..['startedAt'] = DateTime.now().toUtc().toIso8601String()
    ..['match'] = 77;
  return m;
}

Json _asked() {
  final m = _cup(), f = _own(m, 7);
  f['proposal'] = {'team': f['home'] == 1 ? f['away'] : f['home'], 'at': _soon.toUtc().toIso8601String()};
  return m;
}

final _playoffs = [_fixture(901, 15, 2, 1, stage: 'q1', at: _ago, winner: 1), _fixture(902, 16, 3, 4, stage: 'elim', at: _soon)];

final _states = <String, Json Function()>{
  'undated': () => _cup(played: 0, dated: false),
  'first round': () => _cup(played: 0),
  'middle': _cup,
  'last round': () => _cup(played: 13),
  'playoffs': () => _cup(played: 14, status: 'playoffs', more: _playoffs),
  'finished': () => _cup(
    played: 14,
    status: 'finished',
    champion: 1,
    more: [
      _playoffs.first,
      _fixture(904, 18, 1, 2, stage: 'final', at: _ago.add(const Duration(days: 1)), winner: 1),
    ],
  ),
  'four teams': () => _cup(teams: 4, played: 2),
  'watcher': () => _cup(me: {'team': null, 'organiser': false, 'actions': <String, dynamic>{}}),
  'live': _live,
  'asked for a new time': _asked,
};

void main() {
  setUpAll(() async {
    for (final font in ['InstrumentSans', 'RobotoCondensed']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  FakeApi apiOf(Json m, {List<String> can = const ['saveTeam']}) => FakeApi({
    for (final f in _all(m))
      'GET /v1/cups/1/fixtures/${f['id']}': (_) => {
        'fixture': f,
        'you': {
          'team': 1,
          'saved': null,
          'actions': {
            for (final a in can) a: {'allowed': true},
          },
        },
      },
  });

  Future<Session> show(
    WidgetTester tester,
    Json m, {
    FakeApi? api,
    double text = 1,
    Size size = const Size(360, 640),
    bool cup = false,
  }) async {
    tester.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final message = jsonDecode(jsonEncode(m)) as Json, s = session(api ?? apiOf(message));
    final page = cup
        ? const CupPage(CupLink(1))
        : ScenePage(title: 'Granite Cup 1', body: CupMatches(Room(s.api, DeadLink(), 1, me: 1)..receive(message)));
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: page),
      ),
    );
    if (cup) ((s.link as DeadLink).watcher as Room).receive(message);
    await tester.pumpAndSettle();
    return s;
  }

  ScrollPosition along(WidgetTester tester) =>
      tester.state<ScrollableState>(find.descendant(of: find.byType(CupMatches), matching: find.byType(Scrollable)).first).position;

  /// Everything of the page once, screen by screen: what the rows show, and the names of the cards.
  Future<(Set<int>, List<String>)> through(WidgetTester tester) async {
    final rows = <int>{}, cards = <Element, String>{};
    for (var i = 0; i < 80; i++) {
      rows.addAll(tester.widgetList<MatchRow>(find.byType(MatchRow)).map((r) => r.fixture.id));
      for (final e in find.byType(RoundCard).evaluate()) {
        cards[e] = (e.widget as RoundCard).title;
      }
      final p = along(tester);
      if (p.pixels >= p.maxScrollExtent) break;
      p.jumpTo((p.pixels + 400).clamp(0, p.maxScrollExtent));
      await tester.pumpAndSettle();
    }
    return (rows, cards.values.toList());
  }

  /// The page builds only what is near, so it is scrolled until [there] is.
  Future<void> reach(WidgetTester tester, Finder there) async {
    for (var i = 0; i < 20 && there.evaluate().isEmpty; i++) {
      along(tester).jumpTo(along(tester).pixels + 200);
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(there.first);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await reach(tester, find.text(text));
    await tester.tap(find.text(text).first);
    await tester.pumpAndSettle();
  }

  for (final MapEntry(key: name, value: make) in _states.entries) {
    for (final text in [1.0, 2.0]) {
      testWidgets('$name, text x$text: each match stands in one view, and each round is named once in it', (tester) async {
        final m = make(), open = <int>{}, over = <int>{};
        for (final f in _all(m)) {
          (f['result'] == null ? open : over).add(f['id']);
        }
        await show(tester, m, text: text);
        for (final (view, matches) in [('Results', over), ('To come', open)]) {
          await tap(tester, view);
          final (rows, cards) = await through(tester);
          expect(rows, matches, reason: view);
          expect(cards.toSet(), hasLength(cards.length), reason: '$view: $cards');
        }
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('wrapped next-match names keep standings and recent results aligned', (tester) async {
    final m = _cup(teams: 2, played: 0);
    final state = m['state'] as Json;
    state['teams'][0]['name'] = 'Foxes';
    final table = (state['table'] as List).cast<Json>();
    table[0].addAll(<String, Object>{
      'played': 6,
      'points': 10,
      'form': ['T', 'W', 'N', 'L', 'W', 'W'],
    });
    table[1].addAll(<String, Object>{
      'played': 2,
      'points': 2,
      'form': ['W', 'L'],
    });
    await show(tester, m, size: const Size(390, 844));
    final card = find.byType(NextMatch);
    Finder within(Finder child) => find.descendant(of: card, matching: child);
    expect(tester.getSize(within(find.text(_names[1]))).height, greaterThan(tester.getSize(within(find.text('Foxes'))).height));
    expect(tester.getTopLeft(within(find.textContaining('1st, 10'))).dy, tester.getTopLeft(within(find.textContaining('2nd, 2'))).dy);
    expect(tester.getTopLeft(within(find.text('Last 5'))).dy, tester.getTopLeft(within(find.text('Last 2'))).dy);
    expect(within(find.text('T')), findsNothing);
    expect(within(find.text('N')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('what can be tapped is large enough for a finger', (tester) async {
    final handle = tester.ensureSemantics();
    for (final m in [_cup(), _asked(), _cup(played: 0, dated: false)]) {
      await show(tester, m, size: const Size(390, 844));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      along(tester).jumpTo(500);
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await tester.pumpWidget(const SizedBox());
    }
    handle.dispose();
  });

  testWidgets('the choices above the lists stay where they are, and a list begins at its head', (tester) async {
    for (final m in [_cup(), _cup(played: 0), _cup(teams: 4, played: 5)]) {
      await show(tester, m, size: const Size(390, 844));
      along(tester).jumpTo(along(tester).maxScrollExtent);
      await tester.pumpAndSettle();
      final before = tester.getTopLeft(find.text('Results'));
      for (final view in ['Results', 'To come']) {
        await tester.tap(find.text(view));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(find.text('Results')), before);
        final under = tester.getBottomLeft(find.text('All teams')).dy;
        final first = find.descendant(of: find.byType(SliverList), matching: find.byType(SandCard)).first;
        expect(tester.getTopLeft(first).dy, greaterThan(under));
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('one team alone: its matches in one card, each with its round', (tester) async {
    await show(tester, _cup(), size: const Size(390, 844));
    await tap(tester, 'All teams');
    await tester.tap(find.text('Spiti Yetis').last);
    await tester.pumpAndSettle();
    expect(find.byType(RoundCard), findsNothing);
    final rows = tester.widgetList<MatchRow>(find.byType(MatchRow));
    expect(rows.map((r) => r.fixture.round), [for (var r = 7; r <= 14; r++) r]);
    expect(rows.every((r) => r.fixture.has(4)), isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the season: a tap shows the sign, the next one opens the match', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, _cup(), size: const Size(390, 844));
    final played = _own(_cup(), 6), rival = _names[(played['home'] == 1 ? played['away'] : played['home'] as int) - 1];
    final about = 'Round 6, $rival, won by ${played['id'] + 1} runs';
    final stop = find.bySemanticsLabel(about);
    await tester.ensureVisible(find.byType(SeasonWay));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('^Round 5, .*, lost by')), findsOneWidget);
    final place = tester.getRect(stop);
    await tester.tap(stop);
    await tester.pumpAndSettle();
    expect(find.text(about, findRichText: true).hitTestable(), findsOneWidget);
    expect(tester.getRect(stop), place);
    await tester.tap(find.text(about, findRichText: true));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(MatchPage), findsOneWidget);
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('a season is won only by the champion', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, _states['finished']!());
    expect(find.text('Winners'), findsOneWidget);
    expect(find.text('Bremen Badgers are champions'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await show(tester, _states['playoffs']!());
    expect(find.text('Winners'), findsNothing);
    expect(find.bySemanticsLabel('The trophy, still to be won'), findsOneWidget);
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the one button follows what counts now', (tester) async {
    Future<void> only(Json m, List<String> there, List<String> gone, {List<String> can = const ['saveTeam']}) async {
      await show(tester, m, api: apiOf(m, can: can));
      for (final text in there) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      for (final text in gone) {
        expect(find.text(text), findsNothing, reason: text);
      }
      if (there.contains('Invitation sent')) {
        final sent = find.widgetWithText(FilledButton, 'Invitation sent');
        expect(sent, findsOneWidget);
        expect(tester.widget<FilledButton>(sent).onPressed, isNull);
      }
      await tester.pumpWidget(const SizedBox());
    }

    await only(_cup(played: 0, dated: false), ['Set the match dates', 'Play this match'], ['Match dates']);
    await only(_cup(), ['Choose your team', 'Match dates', 'Play this match'], ['Set the match dates']);
    await only(_live(), ['Go to the match'], ['Play this match', 'Choose your team']);
    await only(_asked(), ['Accept new time', 'Decline'], ['Choose your team'], can: ['acceptMove', 'declineMove']);
    await only(_states['watcher']!(), ['Open the match'], ['Play this match', 'Match dates', 'Your season']);

    final invited = _cup(), fixture = _own(invited, 7);
    fixture['invitedBy'] = fixture['home'] == 1 ? fixture['away'] : fixture['home'];
    await only(invited, ['Play this match'], ['Send invitation']);
    fixture['invitedBy'] = 1;
    await only(invited, ['Invitation sent'], ['Send invitation', 'Play this match']);
  });

  testWidgets('a new time is accepted at the match', (tester) async {
    final m = _asked(), id = _own(m, 7)['id'], path = 'POST /v1/cups/1/fixtures/$id/move/answer';
    final api = FakeApi({
      ...apiOf(m, can: ['acceptMove', 'declineMove']).answers,
      path: (_) => {'version': 6},
    });
    await show(tester, m, api: api);
    await tap(tester, 'Accept new time');
    final (_, body) = api.asked.firstWhere((a) => a.$1 == path);
    expect(body?['answer'], 'acceptMove');
    expect(DateTime.parse(body?['at']), DateTime.parse(_soon.toUtc().toIso8601String()));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('a match to come opens the page to get ready for it', (tester) async {
    await show(tester, _cup(), api: FakeApi(), size: const Size(390, 844));
    await reach(tester, find.byType(MatchRow));
    await tester.tap(find.byType(MatchRow).first);
    await tester.pumpAndSettle();
    expect(find.byType(FixturePage), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Home shows the playoffs once one is played, also when a league match was set for a later time', (tester) async {
    final m = _states['finished']!(), late = DateTime.now().toUtc().add(const Duration(days: 9)).toIso8601String();
    ((m['state']['fixtures'] as List).firstWhere((f) => f['stage'] == 'league') as Map)['startsAt'] = late;
    await show(tester, m, size: const Size(390, 844), cup: true);
    expect(find.text('Playoff results', skipOffstage: false), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('in the cup: the season is on Home, and Matches keeps its place while another part is open', (tester) async {
    await show(tester, _cup(), size: const Size(390, 844), cup: true);
    Future<void> part(String name) async {
      await tester.tap(find.text(name).hitTestable().last);
      await tester.pumpAndSettle();
    }

    expect(find.byType(SeasonWay, skipOffstage: false), findsOneWidget);
    await part('Matches');
    along(tester).jumpTo(900);
    await tester.pumpAndSettle();
    await part('Table');
    await part('Matches');
    expect(along(tester).pixels, 900);
    await tester.pumpWidget(const SizedBox());
  });
}
