/// The pages of the Buzz in their states, on the smallest phone and with very large text, and what the manager sends from them.
library;

import 'package:cricket/buzz.dart';
import 'package:cricket/models.dart';
import 'package:cricket/room.dart';
import 'package:cricket/session.dart';
import 'package:cricket/stories.dart';
import 'package:cricket/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

const _long = 'The Extraordinarily Long Wanderers';

Json _fixture(int id, {int away = 2, DateTime? at, Json? result}) => {
  'id': id, 'stage': 'league', 'round': id, 'slot': 'night', 'home': 1, 'away': away, 'host': 1, //
  'ground': 'M. Chinnaswamy Stadium', 'pitch': 'flat', 'startsAt': at?.toUtc().toIso8601String(), 'result': result,
};

Json _message() {
  final m = cupMessage(
    status: 'league',
    me: you(auction: false),
    teams: [
      team(1, 'Bremen Badgers', manager: 'me'),
      team(2, _long, manager: 'rival'),
      team(3, 'Hampi Chariots'),
    ],
  );
  (m['state'] as Json).addAll({
    'trades': <Json>[],
    'rounds': [
      for (final round in [1, 2, 3]) {'round': round, 'stage': 'league', 'startsAt': null, 'open': true},
    ],
    'fixtures': [
      _fixture(
        1,
        at: DateTime(2026, 12, 20, 19, 30),
        result: {
          'winner': 2, 'text': '$_long won by 23 runs', 'abandoned': false, 'awarded': false, //
          'runs': [140, 163], 'wickets': [10, 7], 'balls': [113, 120], 'allOut': [true, false], //
        },
      ),
      _fixture(2, at: DateTime(2027, 1, 2, 19, 30)),
      _fixture(3, away: 3),
    ],
    'table': <Json>[],
  });
  return m;
}

int _count = 0;

Json _story(
  String kind,
  String type, {
  List<int> teams = const [1, 2],
  int weight = 60,
  int? fixture,
  Json facts = const {},
  Json? post,
}) => {
  'id': 'story ${_count++}', 'kind': kind, 'type': type, 'title': '$_long stun the Badgers', 'body': 'They won by 23 runs, 163 to 140.', //
  'teams': teams, 'at': '2026-12-23T19:00:00.000Z', 'importance': weight, 'fixture': fixture, 'facts': facts, 'post': post,
};

final Json _post = {
  'id': 4, 'kind': 'challenge', 'style': 'cold', 'body': 'See you at the toss.', 'team': 2, 'target': 1, 'author': 'rival', //
};

final _stories = [
  _story(
    'result',
    'Match report',
    weight: 90,
    fixture: 1,
    facts: {
      'scores': [
        {'runs': 163, 'wickets': 7, 'allOut': false},
        {'runs': 140, 'wickets': 10, 'allOut': true},
      ],
      'margin': {'runs': 23},
    },
  ),
  for (var i = 0; i < 12; i++)
    _story(
      'auction',
      'Auction',
      weight: 70 - i,
      facts: {'player': 'p1', 'name': 'Buyer ${i + 1}', 'price': 1200 - i, 'bids': 40 - i, 'buyer': 2},
    ),
  _story('streak', 'Form', weight: 40, teams: [1], fixture: 1, facts: {'row': 3}),
  for (var i = 0; i < 5; i++) _story('upset', 'Match report', weight: 30, fixture: 1),
];

Json _buzz({Json more = const {}}) => {
  'canPost': true, 'canModerate': true, 'muted': false, 'stories': _stories, //
  'rivalries': [
    {
      'teams': [1, 2], 'intensity': 64, 'status': 'Fierce rivalry', 'wins': [0, 1], 'ties': 0, //
      'events': [
        {'id': '1:close', 'label': 'Close finish', 'points': 12, 'at': null},
        {'id': 'auction:0:p1', 'label': 'Bidding duel for Tavish Merrow', 'points': 3, 'at': '2026-12-19T19:00:00.000Z'},
      ],
    },
    {
      'teams': [2, 3],
      'intensity': 20,
      'status': 'Regular opponents',
      'wins': [0, 0],
      'ties': 0,
      'events': <Json>[],
    },
  ],
  'previews': [
    {
      'fixture': 2, 'teams': [1, 2], 'title': 'Revenge on the menu', 'body': '', 'at': '2027-01-02T19:00:00.000Z', //
      'stage': 'League', 'rivalry': 64, 'wins': [0, 1], 'stakes': '', 'stars': <Json>[], 'quote': _post, //
    },
  ],
  'fans': [
    {'id': 'f', 'team': 1, 'handle': '@badger_for_life', 'personality': 'Optimist', 'body': 'Next year.', 'reactions': 12},
    {'id': 'g', 'team': null, 'handle': '@neutral', 'personality': 'Statistician', 'body': '23 runs.', 'reactions': 3},
  ],
  'computerQuotes': [
    {'id': 'q', 'team': 3, 'target': 1, 'body': 'We liked the pitch.', 'fixture': 1, 'style': 'confident'},
  ],
  'posts': [_post], 'morePosts': false, //
  'conferences': [
    {
      'fixture': 1, 'rival': 2, 'title': 'After Badgers v Wanderers', 'at': null, //
      'questions': [
        {
          'key': 'loss',
          'prompt': 'What went wrong?',
          'suggestions': ['We were outplayed.'],
        },
        {'key': 'next', 'prompt': 'What next?', 'suggestions': <String>[], 'answer': _post},
      ],
    },
  ],
  'reputations': [
    {'team': 1, 'titles': 0, 'played': 1, 'won': 0, 'label': 'The rebuilder', 'reason': 'Lost the first match.'},
  ],
  'legacy': null,
  'drafts': {
    'cold': ['Talk is cheap.'],
    'confident': ['We are ready.', 'Bring it on.'],
  },
  ...more,
};

final _nothing = _buzz(
  more: {
    for (final part in ['stories', 'rivalries', 'previews', 'fans', 'computerQuotes', 'posts', 'conferences', 'reputations'])
      part: <Json>[],
  },
);

void main() {
  setUpAll(() async {
    for (final font in ['InstrumentSans', 'RobotoCondensed']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });

  Future<Room> show(WidgetTester tester, FakeApi api, [double text = 1]) async {
    tester.view
      ..physicalSize = const Size(720, 1280)
      ..devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final s = session(api), r = Room(s.api, DeadLink(), 1, me: 1)..receive(_message());
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: BuzzPage(r)),
      ),
    );
    await tester.pumpAndSettle();
    return r;
  }

  Finder list() => find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable().last;

  Future<void> tab(WidgetTester tester, String name) async {
    await tester.tap(find.text(name).first);
    await tester.pumpAndSettle();
  }

  Future<void> end(WidgetTester tester, Room r) async {
    await tester.pumpWidget(const SizedBox());
    r.dispose();
  }

  FakeApi answering(Json buzz) => FakeApi({'GET /v1/cups/1/buzz': (_) => buzz});

  final states = {
    'in a league': _buzz(),
    'before anything happened': _nothing,
    'muted': _buzz(more: {'muted': true}),
    'for somebody who only watches': _buzz(more: {'canPost': false, 'canModerate': false}),
  };
  for (final MapEntry(key: name, value: buzz) in states.entries) {
    for (final text in [1.0, 2.0]) {
      testWidgets('all four pages $name, text x$text', (tester) async {
        final r = await show(tester, answering(buzz), text);
        for (final part in ['Newsroom', 'Rivalries', 'Press room', 'Legacy']) {
          await tab(tester, part);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          // Everything is built on the way: an overflow anywhere fails the test.
          for (var i = 0; i < 12; i++) {
            await tester.fling(list(), const Offset(0, -500), 1500, warnIfMissed: false);
            await tester.pumpAndSettle();
          }
        }
        await end(tester, r);
      });
    }
  }

  final campaign = _buzz(
    more: {
      'campaign': {'region': 'Amberfell', 'chapter': 'The road to the crown', 'respect': 'Curious', 'attempt': 2},
      'stories': [
        {
          ..._story('council', 'Council', teams: [2]),
          'id': 'crown:finish',
          'title': 'The crown is taken',
        },
        {
          ..._story('council', 'Council', teams: [2], weight: 95),
          'id': 'council:arrival',
          'title': 'The council looks up',
          'voices': [
            {'team': 2, 'manager': 'Corvin Ashdale', 'body': 'They will not last a week.'},
          ],
        },
      ],
      'conferences': [
        {
          'fixture': null, 'rival': 2, 'title': 'Arrival in Amberfell', 'at': null, //
          'questions': [
            {
              'key': 'arrival',
              'prompt': 'Why have you come?',
              'suggestions': ['For the crown.'],
            },
          ],
        },
      ],
    },
  );
  for (final text in [1.0, 2.0]) {
    testWidgets('a campaign has its chapter, its voices and its archive, text x$text', (tester) async {
      final r = await show(tester, answering(campaign), text);
      expect(find.text('The road to the crown'), findsOneWidget);
      expect(find.text('Amberfell · Attempt 2'), findsOneWidget);
      final voices = find.text('Read the manager’s remarks').first;
      await tester.ensureVisible(voices);
      await tester.pumpAndSettle();
      await tester.tap(voices);
      await tester.pumpAndSettle();
      expect(find.text('They will not last a week.'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tab(tester, 'Legacy');
      await tester.scrollUntilVisible(find.text('Campaign archive'), 200, scrollable: list());
      await end(tester, r);
    });
  }

  testWidgets('a question of the campaign is answered in a tone', (tester) async {
    Json? sent;
    final api = FakeApi({'GET /v1/cups/1/buzz': (_) => campaign, 'POST /v1/cups/1/buzz/posts': (body) => sent = body});
    final r = await show(tester, api);
    await tab(tester, 'Press room');
    expect(find.text('Optional statement · Arrival in Amberfell'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Answer').first);
    await tester.pumpAndSettle();
    expect(find.text('Response style'), findsOneWidget);
    await tester.tap(find.text('For the crown.'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Publish answer'));
    await tester.pumpAndSettle();
    expect((sent!['kind'], sent!['style'], sent!['question'], sent!['body']), ('press', 'respectful', 'arrival', 'For the crown.'));
    expect(sent!.containsKey('fixture'), isFalse);
    await end(tester, r);
  });

  testWidgets('with rivalries off their page turns them on again, or leads to the newsroom', (tester) async {
    var muted = true;
    final api = FakeApi({
      'GET /v1/cups/1/buzz': (_) => _buzz(more: {'muted': muted}),
      'PUT /v1/cups/1/buzz/mute': (body) => muted = body!['muted'],
    });
    final r = await show(tester, api);
    await tab(tester, 'Rivalries');
    await tester.ensureVisible(find.text('Read the newsroom'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Read the newsroom'));
    await tester.pumpAndSettle();
    expect(find.text('Rivalries are off').hitTestable(), findsNothing);
    await tab(tester, 'Rivalries');
    await tester.tap(find.text('Turn them on'));
    await tester.pumpAndSettle();
    expect(muted, isFalse);
    expect(find.text('Rivalries are off'), findsNothing);
    expect(find.textContaining('Fierce rivalry'), findsWidgets);
    await end(tester, r);
  });

  testWidgets('a page keeps its place while another is read', (tester) async {
    final r = await show(tester, answering(_buzz()));
    await tester.drag(list(), const Offset(0, -700));
    await tester.pumpAndSettle();
    double at() => tester.state<ScrollableState>(list()).position.pixels;
    final before = at();
    expect(before, greaterThan(300));
    await tab(tester, 'Legacy');
    await tab(tester, 'Newsroom');
    expect(at(), before);
    await end(tester, r);
  });

  testWidgets('many bidding wars are one row that opens to a table', (tester) async {
    final r = await show(tester, answering(_buzz()));
    final wars = find.textContaining(RegExp(r'^\d+ bidding wars$'));
    await tester.scrollUntilVisible(wars, 200, scrollable: list(), maxScrolls: 60);
    await Scrollable.ensureVisible(tester.element(wars), alignment: 0.5);
    await tester.pumpAndSettle();
    expect(find.text('Bids'), findsNothing);
    await tester.tap(wars);
    await tester.pumpAndSettle();
    expect(find.text('Bids'), findsOneWidget);
    await end(tester, r);
  });

  testWidgets('a statement is suggested, changed and published once', (tester) async {
    final api = FakeApi({
      'GET /v1/cups/1/buzz': (_) => _buzz(),
      'POST /v1/cups/1/buzz/posts': (_) => {'published': true},
    });
    final r = await show(tester, api);
    await tab(tester, 'Press room');
    final open = find.text('Make a manager statement');
    await tester.scrollUntilVisible(open, 200, scrollable: list(), maxScrolls: 60);
    await tester.drag(list(), const Offset(0, -100));
    await tester.pumpAndSettle();
    await tester.tap(open);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Suggest a statement'));
    await tester.tap(find.text('Suggest a statement'));
    await tester.pumpAndSettle();
    expect(find.text('We are ready.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'We are ready for you.');
    await tester.pumpAndSettle();

    // Closed and opened again, the words are still there.
    Navigator.of(tester.element(find.byType(TextField))).pop();
    await tester.pumpAndSettle();
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.text('We are ready for you.'), findsOneWidget);

    await tester.ensureVisible(find.text('Publish'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();
    final sent = [...api.asked.where((a) => a.$1.startsWith('POST'))];
    expect(sent, hasLength(1));
    final body = sent.single.$2!;
    expect((body['kind'], body['style'], body['body'], body['target']), ('challenge', 'confident', 'We are ready for you.', 2));
    expect(find.text('Statement published'), findsOneWidget);
    await end(tester, r);
  });

  test('every story is on the front page once', () {
    final all = storiesOf(_stories);
    final (:lead, :cards, :rest) = frontPage(all);
    expect(lead?.id, all.first.id);
    expect({lead!.id, ...cards.map((s) => s.id), ...rest.map((s) => s.id)}, {for (final s in all) s.id});
    expect(1 + cards.length + rest.length, all.length);
  });
}
