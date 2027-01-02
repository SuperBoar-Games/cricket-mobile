/// The pages around a match: what is chosen in the tactics, the figures of the awards, and a home ground of which a part does
/// not load.
library;

import 'dart:convert';
import 'dart:io';

import 'package:cricket/api.dart';
import 'package:cricket/ground.dart';
import 'package:cricket/match_room.dart';
import 'package:cricket/models.dart';
import 'package:cricket/plan.dart';
import 'package:cricket/report.dart';
import 'package:cricket/room.dart';
import 'package:cricket/scene.dart';
import 'package:cricket/session.dart';
import 'package:cricket/team_sheet.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

Json _ground() => {
  'team': 1, 'name': 'Weser', 'climate': 3, //
  'shape': {'edge': List.filled(40, 68.5), 'altitude': 920, 'outfield': 0.1},
  'strips': [
    {
      'id': 4, 'type': 'dry', 'soil': 'red', 'soilFixed': false, 'condition': 80, 'rest': 0, 'used': 1, 'reserved': false, //
      'usable': true, 'warning': true, 'attributes': [8.6, 2.8, 2.8, 7.9, 9.3, 8.7],
    },
  ],
  'record': {
    'matches': 0,
    'won': 0,
    'lost': 0,
    'tied': 0,
    'firstInnings': null,
    'battingFirst': 0,
    'chasing': 0,
    'paceWickets': 0,
    'spinWickets': 0, //
  },
};

void main() {
  test('the previous plan keeps compatible roles, fields and intents for the next fixture', () {
    final tactics = {
      'bat': [2, 3, 4],
      'bowl': [1, 2, 3],
      'fields': [
        {
          'pace': ['point'],
          'spin': ['cover'],
        },
      ],
    };
    final prior = Sheet11.previousForFixture(
      {
        'xi': ['a', 'b', 'wk'],
        'leaders': {'captain': 'a', 'vice': 'b', 'keeper': 'wk'},
        'tactics': tactics,
        'impact': ['reserve', 'a'],
        'substitute': 'spare',
        'bowlers': ['b', 'a', 'b'],
        'against': [
          {'batter': 'old'},
          {'batter': 'rival'},
        ],
      },
      ['rival'],
    );
    final sheet = Sheet11.of(prior!, ['a', 'wk', 'reserve', 'spare']);
    expect(sheet.leaders, {'captain': 'a', 'vice': '', 'keeper': 'wk'});
    expect(sheet.impact, ['reserve']);
    expect(sheet.j['substitute'], 'spare');
    expect(sheet.bowlers.take(3), ['', 'a', '']);
    expect(sheet.against, [
      {'batter': 'rival'},
    ]);
    expect(sheet.tactics, tactics);
  });
  test('reusing previous orders keeps the selected XI and clears overs for unavailable bowlers', () {
    final sheet = Sheet11.of(
      {
        'xi': ['bowler', 'keeper', 'new'],
        'leaders': {'keeper': 'keeper'},
      },
      ['bowler', 'keeper', 'new', 'reserve'],
    );
    sheet.useBattingOrder(['reserve', 'keeper', 'bowler'], ['bowler', 'keeper', 'new', 'reserve']);
    expect(sheet.xi, ['keeper', 'bowler', 'new']);
    sheet.useBowlingOrder(['bowler', 'keeper', 'reserve', 'bowler'], {'bowler'});
    expect(sheet.bowlers.take(4), ['bowler', '', '', 'bowler']);
    expect(sheet.bowlers.skip(4), everyElement(''));
  });

  test('reusing a team leaves overs open for missing bowlers and the wicketkeeper', () {
    final sheet = Sheet11.of(
      {
        'xi': ['bowler', 'injured', 'keeper'],
        'leaders': {'keeper': 'keeper'},
        'bowlers': ['bowler', 'injured', 'bench', 'keeper', 'bowler'],
      },
      ['bowler', 'bench', 'keeper'],
    );
    expect(sheet.j['xi'], ['bowler', 'keeper']);
    expect(sheet.bowlers.take(5), ['bowler', '', '', '', 'bowler']);
  });

  Future<void> show(WidgetTester tester, Session s, Widget page) async {
    tester.view
      ..physicalSize = const Size(390, 844) * 2
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: page),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('tactics are chosen for the part of the innings that is shown', (tester) async {
    final sheet = Sheet11({
      'tactics': {
        'bat': [2, 2, 2],
        'bowl': [255, 255, 255],
      },
      'surge': 0, 'tossChoice': '', 'impact': ['p1'], 'captainBringsImpact': false, //
    });
    await show(
      tester,
      session(FakeApi()),
      Scaffold(
        body: OnSand(child: StatefulBuilder(builder: (_, set) => TacticsTab(sheet, ([what]) => set(() => what?.call()), surge: true))),
      ),
    );
    Future<void> choose(String text) async {
      await tester.scrollUntilVisible(find.text(text), 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text(text));
      await tester.pumpAndSettle();
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await choose('Death overs');
    await choose('Short ball');
    expect(sheet.tactics['bowl'], [255, 255, 4]);
    await choose('16–17');
    expect(sheet.j['surge'], 16);
    await choose('Choose later');
    expect(sheet.j['surge'], 19);
    await choose('5–6');
    expect(sheet.j['surge'], 5);
    await choose('Bowl first');
    expect(sheet.j['tossChoice'], 'field');
    await choose('Captain may bring one in without you');
    expect(sheet.j['captainBringsImpact'], true);
  });

  /// The figures of the awards that [teams] won, by title, in a match that went to a Super Over.
  Future<Map<String, String>> figures(WidgetTester tester, Map<String, (String, int)> won) async {
    final record = [
      for (final line in const LineSplitter().convert(utf8.decode(gzip.decode(File('test/friendly.jsonl.gz').readAsBytesSync()))))
        jsonDecode(line) as Json,
    ];
    final Json m = {...record.first, ...record.last, 'type': 'match'};
    for (final (i, t) in (m['teams'] as List).indexed) {
      t['id'] = i + 1;
    }
    Json bat(String id, int runs, int balls, String? how) => {
      'player': id, 'runs': runs, 'balls': balls, 'fours': 0, 'sixes': 0, 'how': how, //
    };
    Json bowl(String id, int wickets, int runs, int balls) => {
      'player': id, 'wickets': wickets, 'runs': runs, 'balls': balls, 'wides': 0, 'noBalls': 0, 'maidens': 0, 'dots': 0, //
    };
    final List cards = m['play']['cards'];
    Json card(int side, List<Json> bats, List<Json> bowls) => {...cards[side] as Json, 'bat': bats, 'bowl': bowls};
    m['play']['cards'] = [
      card(0, [bat('both', 12, 9, 'bowled'), bat('one', 55, 32, 'caught')], [bowl('both', 0, 40, 24), bowl('two', 2, 31, 22)]),
      card(1, [bat('both', 61, 30, null)], [bowl('both', 3, 20, 12)]),
      card(0, [bat('one', 9, 3, null), bat('late', 8, 3, null)], [bowl('two', 1, 17, 6)]),
      card(1, [bat('both', 18, 5, null)], [bowl('late', 0, 18, 5)]),
    ];
    final s = session(FakeApi())
      ..players = {
        for (final id in ['both', 'one', 'two', 'late']) id: Player(player(id)),
      };
    final room = MatchRoom(s.api, DeadLink(), 2)..receive(m);
    final Json answer = {
      'awards': {
        for (final MapEntry(:key, :value) in won.entries) key: value.$1,
        'teams': {for (final MapEntry(:key, :value) in won.entries) key: value.$2},
      },
      'points': [
        for (final (id, team, points) in [('both', 1, 40.2), ('both', 2, 95.4), ('one', 1, 70)])
          {'player': id, 'team': team, 'batPoints': 0, 'bowlPoints': 0, 'fieldPoints': 0, 'points': points},
      ],
    };
    await show(tester, s, Scaffold(body: OnSand(child: ReportTab(room, Future.value(answer)))));
    final rows = tester.widgetList<FigureRow>(find.byWidgetPredicate((w) => w is FigureRow && w.columns.first.$1 == 'Figure'));
    final got = {for (final r in rows) r.about!.split(',').first: r.cells.single};
    await tester.pumpWidget(const SizedBox());
    // Nothing answers for the analysis, so it is still waiting to ask again.
    await tester.pump(const Duration(seconds: 2));
    room.dispose();
    return got;
  }

  testWidgets('awards have the figures of the server, and the fielder has none', (tester) async {
    expect(await figures(tester, {'playerOfTheMatch': ('one', 1), 'batter': ('one', 1), 'bowler': ('two', 2), 'fielder': ('one', 1)}), {
      'Player of the match': '70 points',
      'Best batter': '55 (32)',
      'Best bowler': '2/31 (3.4)',
      'Best fielder': '',
    });
  });

  testWidgets('the award of a player in both squads has the figures for the team that won it', (tester) async {
    expect(await figures(tester, {'playerOfTheMatch': ('both', 2), 'batter': ('both', 2), 'bowler': ('both', 1)}), {
      'Player of the match': '95 points',
      'Best batter': '61* (30)',
      'Best bowler': '3/20 (2)',
    });
    expect(await figures(tester, {'playerOfTheMatch': ('both', 1), 'batter': ('both', 1), 'bowler': ('both', 2)}), {
      'Player of the match': '40 points',
      'Best batter': '12 (9)',
      'Best bowler': '0/40 (4)',
    });
  });

  testWidgets('a Super Over gives an award no figure', (tester) async {
    expect(await figures(tester, {'batter': ('late', 1), 'bowler': ('late', 1)}), {'Best batter': '', 'Best bowler': ''});
  });

  testWidgets('a home ground without its climate still shows its strips', (tester) async {
    final s = session(
      FakeApi({'GET /v1/cups/1/teams/1/ground': (_) => _ground(), 'GET /v1/climates': (_) => throw const Refused(500, '', 'A fault.')}),
    );
    final room = Room(s.api, DeadLink(), 1, me: 1)..receive(cupMessage(status: 'league'));
    await show(tester, s, GroundPage(room, 1));
    expect(find.text('Climate'), findsOneWidget);
    expect(find.widgetWithText(Notice, 'A fault.'), findsOneWidget);
    expect(find.text('Strip 4, crumbling'), findsOneWidget);
    expect(find.text('Not advised'), findsOneWidget);
    // As far on every side.
    expect(find.text('69 m'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    room.dispose();
  });
}
