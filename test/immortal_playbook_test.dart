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
    expect(immortalPlaybooks.values.map((guide) => guide.surge).toSet().length, 8);
    expect(immortalPlaybooks.values.map((guide) => guide.impact).toSet().length, 8);
    for (final guide in immortalPlaybooks.values) {
      expect(guide.squad.length, 3);
      expect(guide.phases.length, 3);
      expect(guide.phases.every((phase) => phase.bat.isNotEmpty && phase.bowl.isNotEmpty), isTrue);
    }
    expect(playbookAction(immortal: false, region: 'veerabad', dominion: false), isNull);
    expect(playbookAction(immortal: true, region: null, dominion: true), isNull);
  });

  test('the region advice separates the slower-ball call from Dominion defaults', () {
    final agnipath = immortalPlaybooks['agnipath']!;
    expect(agnipath.conquest, contains('Pace-off'));
    expect(agnipath.dominion, contains('Their own'));
    expect(immortalPlaybooks['mayavan']!.dominion, contains('Keep it through the middle overs'));
    expect(immortalPlaybooks['mayavan']!.squad, contains('Off spin with high Control and leg spin with high Turn and Threat.'));
    expect(immortalPlaybooks['mayavan']!.conquest, contains('high Control seamer'));
    expect(immortalPlaybooks['mayavan']!.surge, contains('5–6'));
    expect(immortalPlaybooks['mayavan']!.phases.last.bat, isNot(contains('Power Surge')));
  });

  testWidgets('the region card opens with the plan for its mode at phone width', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: RegionPlaybook('neelapur', dominion: true))),
      ),
    );
    await tester.tap(find.text('Manager’s playbook'));
    await tester.pumpAndSettle();

    expect(find.text(immortalPlaybooks['neelapur']!.dominion!), findsOneWidget);
    expect(find.text('Powerplay'), findsOneWidget);
    expect(find.text('Against the champion'), findsOneWidget);
    expect(find.text('Impact Player'), findsOneWidget);
    expect(find.textContaining(immortalPlaybooks['neelapur']!.impactFor(dominion: true)), findsOneWidget);
    expect(find.textContaining('has finished batting and has no bowling left to offer'), findsOneWidget);
    expect(find.text('Replay results'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('the three follow-up recommendations apply to the intended modes', () {
    expect(immortalPlaybooks['himadri']!.conquest, contains('last four overs'));
    expect(immortalPlaybooks['haritpur']!.dominion, contains('default Bowling order'));
    expect(immortalPlaybooks['haritpur']!.conquest, contains('before the toss'));
    expect(immortalPlaybooks['neelapur']!.dominion, contains('default Bowling order'));
    expect(immortalPlaybooks['neelapur']!.conquest, contains('Bowling order'));
  });

  testWidgets('Conquest shows the recruitment profiles before expanding regional tactics', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: RegionPlaybook('mayavan', dominion: false, featured: true))),
      ),
    );
    expect(find.text('Manager’s playbook'), findsOneWidget);
    for (final profile in immortalPlaybooks['mayavan']!.squad) {
      expect(find.text(profile), findsOneWidget);
    }
    expect(find.text('Set your XI'), findsNothing);
    expect(find.text('Adjust live'), findsNothing);
    expect(find.text('Regional tactics'), findsOneWidget);
    expect(find.text(immortalPlaybooks['mayavan']!.conquest!), findsNothing);
    await tester.tap(find.text('Regional tactics'));
    await tester.pumpAndSettle();
    expect(find.text('Who to recruit'), findsOneWidget);
    expect(find.text(immortalPlaybooks['mayavan']!.conquest!), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
