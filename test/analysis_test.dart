/// The analysis of a match in words: each code of the server, and what is left out when the server has nothing.
library;

import 'dart:convert';

import 'package:cricket/analysis.dart';
import 'package:cricket/game.dart';
import 'package:cricket/models.dart';
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

Json _phase(int phase, int runs, int wickets, double rate) => {
  'phase': phase, 'overs': [phase], 'surge': false, 'runs': runs, 'wickets': wickets, 'balls': 36, 'boundaries': 5, 'rate': rate, //
  'average': 8.25, 'needed': null, 'batting': 'neutral', 'bowling': 'neutral',
  'bowlers': [
    if (phase == 2) {'player': 'p1', 'runs': 7, 'balls': 6, 'wickets': 1},
  ],
  'plans': {
    'bat': {
      'used': [2, 1],
      'main': 2,
      'share': 0.6,
    },
    'bowl': {
      'used': [255],
      'main': 255,
      'share': 1,
    },
  },
};

Json _innings(int side, List<Json> phases) => {
  'batting': side,
  'overs': [
    {'over': 0, 'bowler': 'p1', 'runs': 8, 'wickets': 0, 'score': 8, 'down': 0, 'balls': 6, 'rate': 8.0, 'needed': null},
  ],
  'phases': phases, 'stands': <Json>[], 'falls': <Json>[], 'matchUps': <Json>[], 'kinds': <Json>[], 'bestBowler': null, 'afterSix': null, //
  'gaps': [
    if (side == 1) {'place': 'longOff', 'phase': 0, 'boundaries': 6, 'runs': 26},
  ],
};

const _over = {
  'kind': 'over', 'innings': 1, 'over': 13, 'bowler': 'p1', 'runs': 22, 'wickets': 1, 'balls': 6, 'target': 176, 'limit': 120, //
  'from': {'runs': 121, 'wickets': 0, 'balls': 84},
  'to': {'runs': 143, 'wickets': 1, 'balls': 90},
  'chance': {'side': 1, 'before': 0.82, 'after': 0.934},
};

Json _story({Json? decider, Json? turning, List<Json?> best = const [null, null]}) => {
  'result': {'kind': 'won', 'winner': 1},
  'decider': decider,
  'turning': turning,
  'best': best,
};

Json _kind(double? rate, double? moved, {int balls = 60}) => {
  'balls': balls, 'runs': 80, 'wickets': 1, 'rate': rate, 'usualRate': 9.76, 'moved': moved, 'usualMoved': 10.9, //
};

Json _pitch(String change, {List<double?> turn = const [8.1, 16.4], Json? spin}) => {
  'pitch': 'green', 'soil': 'red', 'bounce': {'value': 1.05, 'usual': 1.03}, 'score': null, //
  'pace': _kind(12.3, 5.9), 'spin': spin ?? _kind(8, 11), 'change': change, 'dew': [0, 0], 'turn': turn, //
};

void main() {
  setUpAll(() async {
    for (final font in ['InstrumentSans', 'RobotoCondensed']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });

  final game = Game({
    'teams': [
      {'name': 'Granite Badgers', 'jersey': 'rhinos'},
      {'name': 'Wanderers', 'jersey': 'yetis'},
    ],
  });

  Future<void> show(WidgetTester tester, {Json? story, Json? pitch, List<List<Json>>? better, double text = 1}) async {
    tester.view
      ..physicalSize = const Size(720, 1280)
      ..devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final found = jsonDecode(
      jsonEncode({
        'event': 1,
        'story': story,
        'pitch': pitch,
        'better': better,
        'innings': [
          _innings(0, [_phase(0, 40, 1, 6.7), _phase(1, 50, 5, 5.6), _phase(2, 20, 4, 4)]),
          _innings(1, [_phase(0, 60, 0, 10), _phase(1, 70, 1, 7.8), _phase(2, 40, 1, 9)]),
        ],
      }),
    );
    await tester.pumpWidget(
      SessionScope(
        session: session(FakeApi()),
        child: MaterialApp(
          theme: theme,
          home: Scaffold(body: SingleChildScrollView(child: Analysis(game, found))),
        ),
      ),
    );
  }

  Future<void> says(WidgetTester tester, String text) async =>
      expect(find.textContaining(text, findRichText: true), findsOneWidget, reason: text);

  testWidgets('without the parts of the end there are no empty headings', (tester) async {
    await show(tester);
    await says(tester, 'Worm');
    for (final title in ['How it was won', 'How the pitch played', 'Could have been done better']) {
      expect(find.text(title), findsNothing);
    }
    await show(tester, story: _story());
    expect(find.text('How it was won'), findsNothing);
  });

  testWidgets('what decided it', (tester) async {
    for (final (kind, phase, text) in [
      ('big start', 0, 'Wanderers won it with a big powerplay: 60/0 at 10.0 an over, against 40/1 at 6.7 an over for Granite Badgers.'),
      ('wickets', 1, 'The middle overs decided it: Granite Badgers lost 5 wickets for 50, Wanderers 1 wicket for 70.'),
      ('collapse', 2, 'Granite Badgers collapsed at the death and lost 4 wickets for 20, while Wanderers made 40/1 at 9.0 an over.'),
      ('runs', 2, 'The death overs decided it: Wanderers made 40/1 at 9.0 an over, Granite Badgers 20/4 at 4.0 an over.'),
    ]) {
      await show(tester, story: _story(decider: {'phase': phase, 'kind': kind, 'runs': 20}));
      await says(tester, text);
    }
  });

  testWidgets('the turning point', (tester) async {
    for (final (more, text) in [
      (const <String, Object>{}, 'over 14 of the chase, bowled by'),
      (
        const <String, Object>{},
        '1 wicket for 22 runs. Wanderers went from needing 55 off 36 to 33 off 30. By an estimate, the chance of Wanderers to win went from 82% to 93%.',
      ),
      ({'innings': 0, 'target': 0, 'wickets': 0}, '22 runs, from 121/0 to 143/1.'),
      (
        {
          'over': 19,
          'from': {'runs': 170, 'wickets': 3, 'balls': 114},
          'to': {'runs': 174, 'wickets': 4, 'balls': 120},
        },
        'It came down to the last over, bowled by',
      ),
      (
        {
          'over': 19,
          'from': {'runs': 170, 'wickets': 3, 'balls': 114},
          'to': {'runs': 176, 'wickets': 4, 'balls': 118},
        },
        'Wanderers needed 6 off 6 and got there.',
      ),
      (
        {
          'kind': 'stand',
          'batters': ['p1', 'p2'],
          'runs': 22,
        },
        'The turning point was the stand of 22 off 6 balls between',
      ),
    ]) {
      await show(tester, story: _story(turning: {..._over, ...more}));
      await says(tester, text);
    }
  });

  testWidgets('the best of each side', (tester) async {
    await show(
      tester,
      story: _story(
        best: [
          {'player': 'p1', 'points': 90, 'runs': 95, 'balls': 38, 'out': true, 'wickets': 1, 'conceded': 30, 'bowled': 6},
          {'player': 'p2', 'points': 90, 'runs': 4, 'balls': 3, 'out': true, 'wickets': 3, 'conceded': 29, 'bowled': 24},
        ],
      ),
    );
    await says(tester, 'best for Granite Badgers, 95 off 38 balls and 1 for 30 in 1');
    await says(tester, 'best for Wanderers, 3 for 29 in 4');
  });

  testWidgets('the pitch', (tester) async {
    for (final (pitch, text) in [
      (_pitch('wear'), 'The pitch wore: the ball turned 8.1 cm in the first innings and 16.4 cm in the second.'),
      (_pitch('wear', turn: [null, 12]), 'The pitch wore, and the ball turned more in the second innings.'),
      (_pitch('rain'), 'Rain cut the match short.'),
      (_pitch('dew'), 'Dew came down in the second innings'),
      (_pitch('lights'), 'The lights came on for the second innings.'),
      (_pitch('none'), 'Little changed between the innings.'),
      (_pitch('none', spin: _kind(null, null, balls: 0)), 'Pace took 1 wicket for 80 in 10 overs.'),
    ]) {
      await show(tester, pitch: pitch);
      await says(tester, text);
      await says(tester, 'Green pitch, red soil');
      expect(find.text('First innings'), findsNothing);
      expect(find.text('Swing and seam, cm'), findsOneWidget);
    }
    expect(find.text('Turn, cm'), findsNothing);
  });

  final better = <(Json, String)>[
    (
      {'kind': 'pace or spin', 'runs': 16, 'bowl': 'spin', 'insteadOf': 'pace', 'overs': 4, 'rate': 9.5, 'insteadRate': 13.47},
      'Spin went at 9.5 an over, pace at 13.5. 4 more overs of spin might have saved about 16 runs.',
    ),
    (
      {'kind': 'bowler', 'runs': 9, 'bowl': 'p1', 'insteadOf': 'p2', 'overs': 1, 'rate': 5, 'insteadRate': 14},
      'might have saved about 9 runs.',
    ),
    (
      {'kind': 'death bowler', 'runs': 9, 'bowl': 'p1', 'insteadOf': 'p2', 'overs': 1, 'rate': 5, 'insteadRate': 14},
      'at 14.0 at the death. One more over of',
    ),
    (
      {'kind': 'bowling plan', 'runs': 13, 'phase': 2, 'plan': 0, 'try': 5, 'tryRuns': 8.6},
      'Attack in the death overs went for 9.0 an over, against 8.3 for both teams. Pace-off might have saved about 9 runs.',
    ),
    (
      {'kind': 'batting plan', 'runs': 11, 'phase': 1, 'plan': 3, 'try': 2},
      'Attack in the middle overs lost 5 wickets for 50. Balanced might have kept more wickets.',
    ),
    (
      {'kind': 'batting plan', 'runs': 11, 'phase': 0, 'plan': 1, 'try': 2},
      'Rotate in the powerplay made 40/1, 6.7 an over against 8.3 for both teams. Balanced might have brought more runs.',
    ),
    (
      {'kind': 'fielder', 'runs': 11, 'phase': 0, 'place': 'longOff'},
      'Posting a fielder at long-off in the powerplay could have saved about 11 runs.',
    ),
  ];

  testWidgets('what could have been done better', (tester) async {
    for (final (item, text) in better) {
      await show(
        tester,
        better: [
          [item],
          [],
        ],
      );
      await says(tester, text);
      await says(tester, 'Nothing in the numbers points to a clear change.');
    }
    await show(
      tester,
      better: [
        [
          {'kind': 'bowling plan', 'runs': 13, 'phase': 2, 'plan': 0, 'try': 5, 'tryRuns': 0.3},
        ],
        [],
      ],
    );
    expect(find.textContaining('might have'), findsNothing);
    expect(find.textContaining('13'), findsNothing);
  });

  testWidgets('the bowling team owns the field gaps in the other innings', (tester) async {
    await show(tester);
    await says(tester, 'Granite Badgers bowlers and field');
    await says(tester, 'Wanderers bowlers and field');
    expect(
      tester.getTopLeft(find.text('Powerplay · long-off')).dy,
      greaterThan(tester.getTopLeft(find.text('Granite Badgers bowlers and field')).dy),
    );
    expect(find.text('6 boundaries for 26 runs'), findsOneWidget);
    expect(find.text('1 over · 7.0 runs per over'), findsNWidgets(2));
  });

  testWidgets('plans in their phase, and everything at very large text', (tester) async {
    await show(
      tester,
      story: _story(turning: {..._over}),
      pitch: _pitch('wear'),
      better: [
        for (var i = 0; i < 2; i++) [for (final (item, _) in better.take(3)) item],
      ],
      text: 2,
    );
    expect(find.text('Bat: Balanced, then rotate. Ball: Each bowler’s own.'), findsNWidgets(6));
  });
}
