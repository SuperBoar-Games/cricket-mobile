/// The teams of a cup as cards, and the page of one.
library;

import 'package:cricket/cup_teams.dart';
import 'package:cricket/models.dart';
import 'package:cricket/room.dart';
import 'package:cricket/scene.dart';
import 'package:cricket/session.dart';
import 'package:cricket/team_report.dart';
import 'package:cricket/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

Json _grade(int team, String grade, num rating, int place, {num? before}) => {
  'team': team,
  'grade': grade,
  'assessment': 'A strong squad.',
  'rating': rating,
  'place': place,
  'beforeTrades': before,
  'parts': [
    {'name': 'Batting', 'weight': 15, 'score': 80},
  ],
};

Json _place(int team, int points) => {
  'team': team,
  'played': 5,
  'won': points ~/ 2,
  'lost': 5 - points ~/ 2,
  'noResult': 0,
  'points': points,
  'netRunRate': 0.5,
  'form': ['W', 'L', 'W', 'W', 'N'],
  'place': 'playoff',
};

Json _with(Json message, Json state) => message..['state'] = {...message['state'] as Json, 'purse': 10000, ...state};

void main() {
  setUpAll(() async {
    for (final font in ['InstrumentSans', 'RobotoCondensed']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });

  final graded = FakeApi({
    'GET /v1/cups/1/squad-grades': (_) => {
      'grades': [_grade(1, 'A−', 84.5, 2, before: 81.2), _grade(2, 'A+', 91, 1), _grade(3, 'C', 55, 3)],
    },
  });

  Future<Room> teams(WidgetTester tester, Json message, {Size size = const Size(390, 844), double text = 1, FakeApi? api}) async {
    tester.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final s = session(api ?? graded), room = Room(s.api, s.link, 1, me: 1)..receive(message);
    addTearDown(room.dispose);
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(
          theme: theme,
          home: ListenableBuilder(
            listenable: room,
            builder: (_, _) => ScenePage(title: 'Granite Cup 1', body: SquadsPage(room)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return room;
  }

  /// Opens the page of the first team, and there [name].
  Future<void> part(WidgetTester tester, String name) async {
    await tester.tap(find.byType(TeamCard).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(name));
    await tester.pumpAndSettle();
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
  }

  final states = <String, Json Function()>{
    'auction': () => _with(
      cupMessage(
        auction: lot(paused: true),
        me: you(can: ['finishBuying']),
      ),
      {},
    ),
    'trading': () => _with(cupMessage(status: 'trading', me: you(auction: false)), {}),
    'league': () => _with(cupMessage(status: 'league', me: you(auction: false)), {
      'table': [_place(3, 8), _place(1, 6), _place(2, 2)],
      'fixtures': <Json>[],
    }),
  };

  for (final MapEntry(key: name, value: message) in states.entries) {
    for (final size in const [Size(390, 844), Size(360, 640)]) {
      for (final text in [1.0, 2.0]) {
        testWidgets('$name at ${size.width.round()}, text x$text: every card, a team and back', (tester) async {
          await teams(tester, message(), size: size, text: text);
          final cards = find.byType(TeamCard), list = find.byType(Scrollable).last;
          expect(find.descendant(of: cards.first, matching: find.text('Bremen Badgers')), findsOneWidget);
          if (text == 1 && name != 'auction') expect(tester.getRect(cards.at(1)).bottom, lessThan(size.height));
          await tester.scrollUntilVisible(find.text('Hampi Chariots'), 100, scrollable: list);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Hampi Chariots'));
          await tester.pumpAndSettle();
          expect(find.byType(TeamCard), findsNothing);
          expect(find.byType(HungShirt), findsOneWidget);
          final ground = find.text('Home ground, flat pitch');
          await tester.scrollUntilVisible(ground, 200, scrollable: find.byType(Scrollable).last);
          Navigator.of(tester.element(ground)).pop();
          await tester.pumpAndSettle();
          expect(find.text('Hampi Chariots'), findsOneWidget);
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  }

  testWidgets('the shirt flies from its card to the page and grows on its way', (tester) async {
    await teams(tester, states['trading']!());
    final card = find.byType(TeamCard).at(1), before = tester.getSize(find.descendant(of: card, matching: find.byType(Hero)));
    await tester.tap(card);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    // Both places are left free while it is on its way.
    expect(find.byWidgetPredicate((w) => w is Hero && w.tag == ('shirt', 2), skipOffstage: false), findsNWidgets(2));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(Hero)).width, greaterThan(before.width * 1.5));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the most a team can bid is the number of the server, and how it stands', (tester) async {
    final all = [team(1, 'Granite Badgers', manager: 'me', left: 5280), team(2, 'Wanderers')..['mostToBid'] = 0, team(3, 'Harbour Herons')];
    await teams(tester, _with(cupMessage(auction: lot(price: 200, leader: 2, paused: true), teams: all), {}));
    expect(find.textContaining('₹52.8 Cr left, can bid ₹50 Cr', findRichText: true), findsOneWidget);
    expect(find.textContaining('can bid nothing', findRichText: true), findsOneWidget);
    expect(find.descendant(of: find.widgetWithText(TeamCard, 'Wanderers'), matching: find.text('Leads')), findsOneWidget);
    expect(find.descendant(of: find.widgetWithText(TeamCard, 'Harbour Herons'), matching: find.text('Passed')), findsOneWidget);
    expect(find.textContaining('of 16 players', findRichText: true), findsNWidgets(3));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the grade on the card, and on the page what it was before trades and what it is made of', (tester) async {
    await teams(tester, states['trading']!());
    expect(find.textContaining('Rating 91', findRichText: true), findsOneWidget);
    await part(tester, 'Ratings');
    final list = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(find.text('81.2 before trades'), 100, scrollable: list);
    expect(find.text('Rated 84.5 out of 100'), findsOneWidget);
    expect(find.text('2nd of 3'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('What it is made of'), 100, scrollable: list);
    await tester.ensureVisible(find.text('What it is made of'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('What it is made of'));
    await tester.pumpAndSettle();
    expect(find.text('15% of the rating'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('grades are not asked for during the auction, and a team shows without them', (tester) async {
    final api = FakeApi();
    await teams(tester, states['auction']!(), api: api);
    expect(api.asked.where((a) => a.$1.contains('squad-grades')), isEmpty);
    await tester.pumpWidget(const SizedBox());
    await teams(tester, states['league']!(), api: api);
    expect(find.textContaining('2nd', findRichText: true), findsOneWidget);
    await part(tester, 'Ratings');
    expect(find.textContaining('The squad grade could not be loaded.', skipOffstage: false), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('ratings stand against the average, and spending beside the count', (tester) async {
    final api = FakeApi({
      'GET /v1/cups/1/teams/1/squad-report': (_) => {
        'areas': [
          {'name': 'Batting depth', 'rating': 81.6, 'average': 74.2},
        ],
        'spending': [
          {'name': 'Finishers', 'count': 2, 'spent': 550},
        ],
        'spent': 550,
        'left': 9450,
        'gaps': ['No spin bowler.'],
      },
    });
    await teams(tester, states['trading']!(), api: api, size: const Size(390, 2000));
    await part(tester, 'Ratings');
    final [rating, spent] = tester.widgetList<BarRow>(find.byType(BarRow)).toList();
    expect((rating.value, rating.against?.value), ('82', '74'));
    expect((spent.title, spent.value, spent.share), ('Finishers,\u00a02', '₹5.5 Cr', 1));
    expect(find.text('No spin bowler.'), findsOneWidget);
    // Nothing was played yet.
    expect(find.text('Fitness'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the injured stand first, then the least fit, and morale says what the last matches did', (tester) async {
    Json fit(String id, num fitness, {String? injury}) => {
      'player': id, 'fitness': fitness, 'band': {'name': 'Fit'}, 'form': 'Good form', 'injury': injury == null ? null : {'text': injury}, //
    };
    final api = FakeApi({
      'GET /v1/cups/1/teams/1/condition': (_) => {
        'team': 1,
        'morale': {'rating': 73.8, 'text': 'Confident'},
        'lifts': <String>[],
        'players': [fit('p4', 88), fit('p3', 61.9), fit('p1', 95, injury: 'Back spasm')],
        'history': [
          {
            'match': 5,
            'events': ['Match defeat'],
            'before': 70,
            'after': 67.6,
          }, //
          {
            'match': 9,
            'events': ['Match victory'],
            'before': 67.6,
            'after': 73.6,
          }, //
        ],
      },
    });
    await teams(tester, states['league']!(), api: api, size: const Size(390, 2000));
    await part(tester, 'Fitness');
    expect([for (final row in tester.widgetList<BarRow>(find.byType(BarRow))) row.value], ['95', '61', '88']);
    expect(find.text('Back spasm, good form'), findsOneWidget);
    expect(find.text('Morale 74 of 100'), findsOneWidget);
    final [last, first] = [find.text('Match 2: victory'), find.text('Match 1: defeat')];
    expect(tester.getTopLeft(last).dy, lessThan(tester.getTopLeft(first).dy));
    expect(find.text('+6'), findsOneWidget);
    expect(find.text('−2.4'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  for (final onPage in [false, true]) {
    testWidgets('finish buying asks first, and only a yes is sent, ${onPage ? 'from the page of your team' : 'above the cards'}', (
      tester,
    ) async {
      const path = 'POST /v1/cups/1/auction/finish-buying';
      final api = FakeApi({
        path: (_) => {'version': 1},
      });
      Iterable<Object> sent() => api.asked.where((a) => a.$1 == path);
      final dialog = find.byType(AlertDialog);
      await teams(tester, states['auction']!(), api: api);
      if (onPage) {
        await tester.tap(find.byType(TeamCard).first);
        await tester.pumpAndSettle();
      }
      Future<void> answer(String word) async {
        await tester.ensureVisible(find.text('Finish buying').hitTestable().first);
        await tester.tap(find.text('Finish buying').hitTestable().first);
        await tester.pumpAndSettle();
        expect(find.text('You cannot buy more players in this auction.'), findsOneWidget);
        await tester.tap(find.descendant(of: dialog, matching: find.text(word)));
        await tester.pumpAndSettle();
        expect(dialog, findsNothing);
      }

      await answer('Cancel');
      expect(sent(), isEmpty);
      await answer('Finish buying');
      expect(sent(), hasLength(1));
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('touch areas, names and contrast', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final message in states.values) {
      await teams(tester, message());
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await tester.pumpWidget(const SizedBox());
    }
    semantics.dispose();
  });
}
