/// The regional guides stay distinct and use the same match controls on the phone.
library;

import 'package:cricket/immortal_playbook.dart';
import 'package:cricket/immortal_playbook_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('all eight regions have distinct advice for the three phases', () {
    expect(immortalPlaybooks.length, 8);
    expect(immortalPlaybooks.values.map((guide) => guide.plan).toSet().length, 8);
    for (final guide in immortalPlaybooks.values) {
      expect(guide.phases.length, 3);
      expect(guide.phases.every((phase) => phase.bat.isNotEmpty && phase.bowl.isNotEmpty), isTrue);
    }
    expect(playbookAction(immortal: false, region: 'veerabad', dominion: false), isNull);
    expect(playbookAction(immortal: true, region: null, dominion: true), isNull);
  });

  testWidgets('the region card opens with the plan for its mode at phone width', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: RegionPlaybook('veerabad', dominion: true))),
      ),
    );
    await tester.tap(find.text('Manager’s playbook'));
    await tester.pumpAndSettle();

    expect(find.text(immortalPlaybooks['veerabad']!.dominion!), findsOneWidget);
    expect(find.text('Powerplay'), findsOneWidget);
    expect(find.text('Against the champion'), findsOneWidget);
    expect(find.text('Replay results'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
