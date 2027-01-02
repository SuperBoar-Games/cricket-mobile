/// Shared sports surfaces keep their contrast and wrap headings with large text.
library;

import 'package:cricket/scene.dart';
import 'package:cricket/game.dart';
import 'package:cricket/match_room.dart';
import 'package:cricket/orders.dart';
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/widgets.dart' show Fits;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

class _BreakRoom extends Fake with ChangeNotifier implements MatchRoom {
  @override
  final link = DeadLink();
  @override
  final game = Game({
    'break': {'kind': 'impact'},
    'ready': [false, false],
    'play': {
      'now': {'batting': 0, 'over': 5, 'number': 0, 'phase': 1},
      'cards': <dynamic>[],
      'sides': [
        {
          'timeouts': {'left': 0, 'from': 6, 'to': 16},
        },
      ],
    },
    'you': {
      'side': 0,
      'may': ['orders'],
      'orders': ['impact'],
      'team': {
        'may': ['impact'],
        'impactIn': ['p1'],
        'impactOut': ['p2'],
      },
    },
  });
  @override
  (Map<String, dynamic>, bool)? asked(String command) => null;
}

void main() {
  setUpAll(() async {
    await (FontLoader('InstrumentSans')..addFont(rootBundle.load('assets/fonts/InstrumentSans.ttf'))).load();
  });

  test('shared text and selected controls retain readable contrast', () {
    for (final background in [Shade.sand, Shade.card, Shade.field]) {
      expect(contrast(Shade.dark, background), greaterThanOrEqualTo(4.5));
      expect(contrast(Shade.onSand, background), greaterThanOrEqualTo(4.5));
    }
    expect(contrast(Shade.card, Shade.pick), greaterThanOrEqualTo(4.5));
    expect(contrast(Shade.dark, Shade.accent), greaterThanOrEqualTo(4.5));
    expect(big(23).fontFamily, 'InstrumentSans');
  });

  testWidgets('table title and figures wrap at narrow double text size', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    const title = 'Tournament standings';
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: const OnSand(
          child: Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: FigureTable(
                title,
                [('Played', 48), ('Points', 48)],
                [
                  FigureRow('Lantern Larks', [('Played', 48), ('Points', 48)], ['7', '10']),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final heading = find.text(title, findRichText: true);
    expect(tester.renderObject<RenderParagraph>(heading).didExceedMaxLines, isFalse);
    expect(tester.getRect(heading).right, lessThanOrEqualTo(304));
    expect(find.text('7'), findsOneWidget);
    expect(find.text('10'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('break clock and label wrap in a narrow enlarged order sheet', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final room = _BreakRoom(), signed = session(FakeApi());
    await tester.pumpWidget(
      SessionScope(
        session: signed,
        child: MaterialApp(
          theme: theme,
          home: DefaultTabController(
            length: 1,
            child: Scaffold(
              body: Align(alignment: Alignment.bottomCenter, child: Orders(room)),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byWidgetPredicate((w) => w is Fits && w.texts.first == "More").first);
    await tester.pumpAndSettle();
    final choice = find.byWidgetPredicate((w) => w is Fits && w.texts.first == 'Impact Player');
    await tester.tap(choice);
    await tester.pumpAndSettle();
    expect(find.text('Impact Player break'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    room.link.dispose();
  });
}
