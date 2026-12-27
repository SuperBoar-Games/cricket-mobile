/// What the switches of the settings do to the sounds.
library;

import 'dart:io';

import 'package:cricket/session.dart';
import 'package:cricket/settings.dart';
import 'package:cricket/sounds.dart';
import 'package:cricket/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

void main() {
  final played = <String>[];

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    played.clear();
    FlutterSecureStorage.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('cricket/phone'), (
      call,
    ) async {
      if (call.method == 'play') played.add(call.arguments);
      return null;
    });
  });

  Set<String> of(Iterable<SoundGroup> groups) => {
    for (final s in Sound.values)
      if (groups.contains(s.group)) s.name,
  };

  Future<Set<String>> all(Session s) async {
    played.clear();
    for (final sound in Sound.values) {
      s.play(sound.name);
    }
    await pumpEventQueue();
    return played.toSet();
  }

  test('every sound has its file, and every file its sound', () {
    final files = [for (final f in Directory('assets/sounds').listSync()) f.uri.pathSegments.last.split('.').first];
    expect(files, unorderedEquals([for (final s in Sound.values) s.name]));
  });

  test('the bundled sounds are on but voice commentary is opt-in, including with older settings', () async {
    FlutterSecureStorage.setMockInitialValues({'cricket': '{"settings": {"sea": false}}'});
    final s = session(FakeApi({}));
    await s.restore();
    expect(await all(s), of(SoundGroup.values));
    expect(s.hears(SoundGroup.voices), isFalse);
  });

  for (final group in SoundGroup.values) {
    test('${group.title}: silent alone', () async {
      final s = session(FakeApi({}))..set(group.setting, false);
      expect(await all(s), of(SoundGroup.values.where((g) => g != group)));
      s.set(group.setting, true);
      expect(await all(s), of(SoundGroup.values));
    });
  }

  test('the auction goes with the matches', () async {
    final s = session(FakeApi({}))..set('soundMatches', false);
    const auction = ['lot', 'bid', 'own', 'outbid', 'tick', 'sold', 'unsold'];
    expect((await all(s)).intersection({...auction, 'bat1', 'toss'}), isEmpty);
  });

  test('Sound off silences all', () async {
    final s = session(FakeApi({}))..set('sound', false);
    expect(await all(s), isEmpty);
  });

  test('a climb that two pages show is heard once', () async {
    session(FakeApi({}))
      ..playOnce('up', 'division 4')
      ..playOnce('up', 'division 4')
      ..playOnce('up', 'division 3');
    await pumpEventQueue();
    expect(played, ['up', 'up']);
  });

  testWidgets('with Sound off the rows below it are grey and keep their state', (tester) async {
    final s = session(FakeApi({}))..set('soundMatches', false);
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: const SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    Switch at(String title) => tester.widget(
      find.descendant(
        of: find.ancestor(of: find.text(title), matching: find.byType(GestureDetector)).first,
        matching: find.byType(Switch),
      ),
    );
    expect(at('Matches and auctions').onChanged, isNotNull);

    await tester.tap(find.text('All sounds'));
    await tester.pumpAndSettle();
    expect(s.settings['sound'], isFalse);
    for (final (title, on) in [
      ('Menus and messages', true),
      ('Matches and auctions', false),
      ('Voice commentary', false),
      ('Waves on Home', true),
    ]) {
      expect((at(title).onChanged, at(title).value), (null, on));
      await tester.tap(find.text(title));
    }
    await tester.pumpAndSettle();
    expect([for (final g in SoundGroup.values) s.settings[g.setting]], [true, false, false, true]);
  });
}
