import 'package:cricket/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a destructive dialog starts on the choice that keeps the cup', (tester) async {
    bool? approved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                approved = await confirm(
                  context,
                  title: 'Cancel the cup?',
                  body: 'All teams would be affected.',
                  yes: 'Cancel the cup',
                  no: 'Keep the cup',
                  danger: true,
                );
              },
              child: const Text('Open confirmation'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open confirmation'));
    await tester.pumpAndSettle();
    final keep = find.widgetWithText(FilledButton, 'Keep the cup');
    final button = tester.element(keep);
    var focused = false;
    FocusManager.instance.primaryFocus?.context?.visitAncestorElements((ancestor) {
      if (ancestor == button) focused = true;
      return !focused;
    });
    expect(focused, isTrue);
    await tester.tap(keep);
    await tester.pumpAndSettle();
    expect(approved, isFalse);
  });
}
