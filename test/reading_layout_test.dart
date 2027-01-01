/// Long form guidance stays readable when the phone uses larger text.
library;

import 'package:cricket/theme.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async {
    await (FontLoader('InstrumentSans')..addFont(rootBundle.load('assets/fonts/InstrumentSans.ttf'))).load();
  });
  testWidgets('form guidance wraps without truncation at double text size', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    const help = 'Use a team name that everyone can recognise easily.';
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(24),
            child: TextField(
              decoration: InputDecoration(labelText: 'Team name', helperText: help),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final words = tester.renderObject<RenderParagraph>(find.text(help));
    expect(words.didExceedMaxLines, isFalse);
    expect(tester.takeException(), isNull);
  });
}
