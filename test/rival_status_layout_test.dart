/// Rivalry labels keep room for complete words at the phone's large text setting.
library;

import 'package:cricket/buzz.dart';
import 'package:cricket/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async {
    await (FontLoader('InstrumentSans')..addFont(rootBundle.load('assets/fonts/InstrumentSans.ttf'))).load();
  });
  testWidgets('large rivalry status stands above its score', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: const Scaffold(
          body: Padding(padding: EdgeInsets.all(32), child: Heat('Established rivalry', 64)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final label = tester.getRect(find.text('Established rivalry'));
    final score = tester.getRect(find.text('64 of 100'));
    expect(label.width, greaterThanOrEqualTo(296));
    expect(score.top, greaterThanOrEqualTo(label.bottom));
    expect(tester.takeException(), isNull);
  });
}
