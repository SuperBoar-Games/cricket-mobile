/// Every reserve remains reachable above the fixed team sign-off bar.
library;

import 'package:cricket/models.dart';
import 'package:cricket/session.dart';
import 'package:cricket/team_sheet.dart';
import 'package:cricket/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

void main() {
  setUpAll(() async {
    for (final font in ['InstrumentSans', 'RobotoCondensed']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });

  testWidgets('incomplete XI explains sign-off from another tab', (tester) async {
    final signed = session(FakeApi());
    await tester.pumpWidget(
      SessionScope(
        session: signed,
        child: MaterialApp(
          theme: theme,
          home: TeamSheetPage(
            initialTab: 1,
            rival: 'Meadow Falcons',
            players: const [],
            edge: List.filled(40, 68.5),
            from: const {
              'tactics': {
                'bat': [2, 2, 2],
                'bowl': [255, 255, 255],
              },
            },
            keep: (_) async {},
            save: (_, _) async => false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pick 11 more players in Eleven to sign off.'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Sign off team'));
    expect(button.onPressed, isNull);
  });

  for (final size in [const Size(411, 905), const Size(360, 800)]) {
    for (final text in [1.0, 2.0]) {
      testWidgets('last reserve clears the sign-off bar at ${size.width}px and ${text}x text', (tester) async {
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = text;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final signed = session(FakeApi());
        signed.players = {for (var i = 1; i <= 15; i++) 'p$i': Player(player('p$i', name: 'Meadow player $i', overseas: false))};
        final sheet = <String, dynamic>{
          'xi': [for (var i = 1; i <= 11; i++) 'p$i'],
          'leaders': {'captain': 'p1', 'vice': 'p2', 'keeper': 'p3'},
          'tactics': {
            'bat': [2, 2, 2],
            'bowl': [255, 255, 255],
            'fields': <Json>[],
          },
        };
        await tester.pumpWidget(
          SessionScope(
            session: signed,
            child: MaterialApp(
              theme: theme,
              home: TeamSheetPage(
                rival: 'Meadow Falcons',
                players: signed.players.keys.toList(),
                edge: List.filled(40, 68.5),
                from: sheet,
                previous: {...sheet},
                keep: (_) async {},
                save: (_, _) async => false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final list = find.byWidgetPredicate((widget) => widget is Scrollable && widget.axisDirection == AxisDirection.down).hitTestable();
        await tester.fling(list, const Offset(0, -5000), 5000);
        await tester.pumpAndSettle();
        final last = find.text('Meadow player 15', findRichText: true);
        final signOff = find.widgetWithText(FilledButton, 'Sign off team');
        expect(last.hitTestable(), findsOneWidget);
        expect(tester.getRect(last).bottom, lessThan(tester.getRect(signOff).top));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
