/// The analysis of a match in words: each code of the server, and what is left out when the server has nothing.
library;

import 'dart:convert';

import 'package:cricket/analysis.dart';
import 'package:cricket/game.dart';
import 'package:cricket/models.dart';
import 'package:cricket/sections.dart' show Segments;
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

  testWidgets('the bowling team owns the field gaps in the other innings', (tester) async {
    await show(tester);
    final gap = find.text('Powerplay · long-off');
    expect(gap, findsOneWidget);
    await tester.ensureVisible(find.text('Wanderers').last);
    await tester.tap(find.descendant(of: find.byType(Segments), matching: find.text('Wanderers')));
    await tester.pumpAndSettle();
    expect(gap, findsNothing);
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
    expect(tester.takeException(), isNull);
  });
}
