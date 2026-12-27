/// What the page of licences in the settings shows, from the file that the build makes for it.
library;

import 'dart:convert';
import 'dart:io';

import 'package:cricket/licences.dart';
import 'package:cricket/theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the tiger on the jersey and the films behind the sounds are credited as their licences ask', () async {
    final packed = await rootBundle.load('NOTICES.Z');
    final all = utf8.decode(gzip.decode(Uint8List.sublistView(packed)));
    final credit = all.split('-' * 80).firstWhere((l) => l.contains('Jerseys and emblems'), orElse: () => '');
    for (final part in [
      '© 2026 Superboar Pvt Ltd.',
      'Tiger head by Delapouite',
      'https://game-icons.net/',
      'CC BY 3.0',
      'https://creativecommons.org/licenses/by/3.0/',
      'changed',
    ]) {
      expect(credit, contains(part));
    }
    final films = all.split('-' * 80).firstWhere((l) => l.contains('Hits on the bat'), orElse: () => '');
    final moves = all.split('-' * 80).firstWhere((l) => l.contains('The match in 3D'), orElse: () => '');
    for (final part in ['ACCAD, The Ohio State University', 'CC BY 3.0', 'changed', 'mocap.cs.cmu.edu', 'NSF EIA-0196217']) {
      expect(moves, contains(part));
    }
    for (final part in ['by Pattman Sport', 'CC BY 3.0', 'by BobbyB', 'CC BY 2.5', 'changed']) {
      expect(films, contains(part));
    }
  });

  testWidgets('a licence opens below its own name, and the software is one row', (tester) async {
    LicenseRegistry.addLicense(
      () => Stream.fromIterable([
        const LicenseEntryWithLineBreaks(['zlib'], 'Text of zlib'),
        const LicenseEntryWithLineBreaks(['Some Sans (font)'], 'Text of the font'),
        const LicenseEntryWithLineBreaks(['Jerseys and emblems'], '© 2026 Superboar Pvt Ltd.\n'),
      ]),
    );
    addTearDown(LicenseRegistry.reset);
    await tester.pumpWidget(MaterialApp(theme: theme, home: const LicencesPage()));
    await tester.pumpAndSettle();
    final names = ['Jerseys and emblems', 'Some Sans, font', 'Software'].map(find.text).toList();
    final before = [for (final n in names) tester.getTopLeft(n)];
    expect(before[0].dy < before[1].dy && before[1].dy < before[2].dy, isTrue);
    await tester.tap(names[1]);
    await tester.pumpAndSettle();
    final text = tester.getTopLeft(find.text('Text of the font')).dy;
    expect([tester.getTopLeft(names[0]), tester.getTopLeft(names[1])], before.take(2));
    expect(text > before[1].dy && text < tester.getTopLeft(names[2]).dy, isTrue);
    expect(find.text('zlib'), findsNothing);
  });
}
