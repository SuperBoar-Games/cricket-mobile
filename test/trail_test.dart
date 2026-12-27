import 'package:cricket/trail.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('an address keeps words and numbers, and no code', () {
    expect(Trail.plain('/v1/matches/245/actions?code=abc'), '/v1/matches/245/actions');
    expect(Trail.plain('/watch/abcdef'), '/watch/…');
    expect(Trail.plain('/cups/a81f09c2'), '/cups/…');
  });

  test('the same step again is counted, and only the last 30 stay', () {
    final trail = Trail()
      ..note('one')
      ..note('one');
    expect('$trail', endsWith(' one (2 times)'));
    for (var i = 0; i < 40; i++) {
      trail.note('step $i');
    }
    expect('$trail'.split('\n'), hasLength(30));
    trail
      ..reporting = true
      ..note('the report');
    expect('$trail', endsWith('step 39'));
  });

  testWidgets('a tap is told by the words on the button, and a field without what is in it', (tester) async {
    final shown = FlutterError.onError;
    trail
      ..clear()
      ..reporting = false
      ..follow();
    FlutterError.onError = shown;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              FilledButton(onPressed: () {}, child: const Text('Highlights')),
              IconButton(onPressed: () {}, tooltip: 'Full screen', icon: const Icon(Icons.fullscreen)),
              TextField(controller: TextEditingController(text: 'a secret')),
              const Text('said by someone'),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Highlights'));
    await tester.tap(find.byType(IconButton));
    await tester.tap(find.byType(TextField));
    await tester.tap(find.text('said by someone'));
    final told = '$trail';
    expect(told, contains('tapped "Highlights" at'));
    expect(told, contains('tapped "Full screen" at'));
    expect(told, contains('tapped a text field at'));
    expect(told, isNot(contains('secret')));
    expect(told, isNot(contains('said by')));
    trail.clear();
  });
}
