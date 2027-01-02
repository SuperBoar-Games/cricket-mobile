/// What is yours across the cups: matches to play, results, and the home page offline or at rest.
library;

import 'package:cricket/frame.dart';
import 'package:cricket/map.dart';
import 'package:cricket/models.dart';
import 'package:cricket/my_matches.dart';
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

Json _match(int id, String against, {String cup = 'Sunday Cup', DateTime? at, String? text}) => {
  'id': id,
  'cup': {'id': cup == 'Sunday Cup' ? 1 : 2, 'name': cup, 'competition': null},
  'stage': 'league',
  'round': 1,
  'slot': 'day',
  'startsAt': at?.toUtc().toIso8601String(),
  'team': {'name': 'Bremen Badgers', 'jersey': 'yetis', 'emblem': 'Rhino'},
  'against': against,
  'home': true,
  'match': null,
  'waitingFor': text == null ? 'you' : null,
  'result': text == null ? null : {'text': text, 'outcome': 'won', 'scorecard': true},
};

final _answers = <String, dynamic Function(Json?)>{
  'GET /v1/gullyverse': (_) => {
    'franchise': {
      'name': 'Lantern Lane Larks', 'jersey': 'grove', 'emblem': 'Banyan', 'division': 8, 'bestDivision': 8, 'season': 3, //
      'title': 'The Challenger', 'squad': <Json>[], //
    },
    'tournaments': <Json>[],
    'current': {'glory': null, 'immortal': null},
    'crowns': <String>[],
    'waiting': {'division': 0, 'since': null, 'champions': 0, 'championsSince': null},
    'you': <String, dynamic>{},
  },
  'GET /v1/cups?limit=50': (_) => {'cups': <Json>[], 'more': false},
  'GET /v1/matches': (_) => {'matches': <Json>[]},
  'GET /v1/me/fixtures': (_) {
    final now = DateTime.now();
    return {
      'fixtures': [
        _match(4, 'Hampi Chariots', at: DateTime(now.year, now.month, now.day - 1, 13, 10)),
        _match(5, 'Jhansi Rebels', at: DateTime(now.year, now.month, now.day + 1, 13, 10)),
      ],
      'cups': [
        {'id': 1, 'name': 'Sunday Cup', 'competition': null},
        {'id': 2, 'name': 'Monday Cup', 'competition': null},
      ],
    };
  },
  'GET /v1/me/results': (_) => {
    'results': [_match(3, 'Spiti Yetis', text: 'Bremen Badgers won by 12 runs')],
    'more': true,
  },
  'GET /v1/me/results?before=3': (_) => {
    'results': [_match(2, 'Harbour Herons', cup: 'Monday Cup', text: 'Bremen Badgers won by 3 wickets')],
    'more': false,
  },
  'GET /v1/me/results?cup=2': (_) => {
    'results': [_match(2, 'Harbour Herons', cup: 'Monday Cup', text: 'Bremen Badgers won by 3 wickets')],
    'more': false,
  },
};

void main() {
  setUpAll(() async {
    for (final font in ['InstrumentSans', 'RobotoCondensed']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('cricket/phone'),
      (_) async => null,
    );
  });

  Future<Session> show(WidgetTester tester, FakeApi api, {Widget page = const Frame(), double text = 1}) async {
    tester.view
      ..physicalSize = const Size(720, 1280)
      ..devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final s = session(api);
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: page),
      ),
    );
    await tester.pump();
    return s;
  }

  FrameState frame(WidgetTester tester) => tester.state<FrameState>(find.byType(Frame));

  for (final text in [1.0, 2.0]) {
    testWidgets('matches to play say when they are late, and results come from all cups or one, text x$text', (tester) async {
      await show(tester, FakeApi(_answers), text: text);
      Finder page() => find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable().last;
      frame(tester).go(Place.matches);
      await tester.pumpAndSettle();
      expect(find.text('Was due 1:10\u00a0PM'), findsOneWidget);

      await tester.tap(find.text('Results').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Spiti Yetis'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Show more'), 100, scrollable: page());
      await tester.ensureVisible(find.text('Show more'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show more'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Harbour Herons'), 100, scrollable: page());
      expect(find.text('Show more'), findsNothing);

      await tester.scrollUntilVisible(find.text('All matches'), -100, scrollable: page());
      await Scrollable.ensureVisible(tester.element(find.text('All matches')), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(find.text('All matches'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Monday Cup').last);
      await tester.pumpAndSettle();
      expect(find.text('Harbour Herons'), findsOneWidget);
      expect(find.text('Spiti Yetis'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('the shirt of the rival and the score come with the match, and an older server sends neither', (tester) async {
    Json side(int runs, int wickets, int balls, {bool allOut = false}) => {
      'runs': runs,
      'wickets': wickets,
      'balls': balls,
      'allOut': allOut,
    };
    final told = _match(9, 'Harbour Herons', text: 'Bremen Badgers won by 12 runs');
    told['rival'] = {'jersey': 'pines', 'emblem': 'Fort'};
    (told['result'] as Json)['score'] = {'you': side(163, 7, 120), 'them': side(151, 9, 111, allOut: true)};
    final washedOut = _match(8, 'Hampi Chariots', text: 'Abandoned');
    washedOut['rival'] = {'jersey': 'tea', 'emblem': 'Dunes'};
    washedOut['result'] = {...washedOut['result'] as Json, 'score': null};
    await show(
      tester,
      FakeApi({
        ..._answers,
        'GET /v1/me/results': (_) => {
          'results': [told, washedOut, _match(3, 'Spiti Yetis', text: 'Bremen Badgers won by 12 runs')],
          'more': false,
        },
      }),
    );
    frame(tester).go(Place.matches);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Results').hitTestable());
    await tester.pumpAndSettle();
    for (final (name, shirt, score) in [
      (
        'Harbour Herons',
        ('pines', 'Fort'),
        ((runs: 163, wickets: 7, balls: 120, out: false), (runs: 151, wickets: 9, balls: 111, out: true)),
      ),
      ('Hampi Chariots', ('tea', 'Dunes'), null),
      ('Spiti Yetis', null, null),
    ]) {
      await tester.scrollUntilVisible(find.widgetWithText(Stop, name), 100, scrollable: find.byType(Scrollable).last);
      final stop = tester.widget<Stop>(find.widgetWithText(Stop, name));
      expect(stop.shirts, [shirt]);
      expect(stop.score, score);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('of forty matches only those near the screen are built, and only the first has its button', (tester) async {
    final now = DateTime.now();
    await show(
      tester,
      FakeApi({
        ..._answers,
        'GET /v1/me/fixtures': (_) => {
          'fixtures': [for (var i = 1; i <= 40; i++) _match(i, 'Rival $i', at: DateTime(now.year, now.month, now.day + i, 13, 10))],
          'cups': <Json>[],
        },
      }),
    );
    frame(tester).go(Place.matches);
    await tester.pumpAndSettle();
    expect(tester.widgetList<Stop>(find.byType(Stop)).length, lessThan(12));
    expect(find.descendant(of: find.byType(Stop), matching: find.byType(FilledButton)), findsOneWidget);
    final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    await tester.scrollUntilVisible(find.text('Rival 40'), 600, scrollable: list.last);
    expect(find.text('Rival 1'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('home without a server: a way to try again, and what was there stays', (tester) async {
    final answers = <String, dynamic Function(Json?)>{};
    await show(tester, FakeApi(answers));
    await tester.pumpAndSettle();
    expect(find.text('No answer from the server. Check your connection.'), findsOneWidget);
    answers.addAll(_answers);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Lantern Lane Larks'), findsOneWidget);
    answers.clear();
    final mine = frame(tester).mine;
    mine.session.api.held.forget();
    await mine.load();
    await tester.pumpAndSettle();
    expect(find.text('Lantern Lane Larks'), findsOneWidget);
    expect(find.widgetWithText(Notice, 'No answer from the server. Check your connection.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('home without animations is at rest at once', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    await show(tester, FakeApi(_answers));
    await tester.pump();
    expect(find.byType(Climber), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
