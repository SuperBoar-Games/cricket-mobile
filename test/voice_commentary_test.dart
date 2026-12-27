import 'package:cricket/game.dart';
import 'package:cricket/match_room.dart';
import 'package:cricket/session.dart';
import 'package:cricket/sounds.dart';
import 'package:cricket/voice_commentary.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

void main() {
  testWidgets('the server caption is shown only during playback and is cleared when sound is off', (tester) async {
    final calls = <String>[];
    final phone = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    phone.setMockMethodCallHandler(const MethodChannel('cricket/phone'), (call) async {
      calls.add(call.method);
      return call.method == 'playCommentary' ? 2400 : null;
    });
    final active = session(FakeApi({}))..set(SoundGroup.voices.setting, false);
    final room = MatchRoom(active.api, active.link, 1);
    await tester.pumpWidget(
      SessionScope(
        session: active,
        child: MaterialApp(home: VoiceCommentary(room)),
      ),
    );
    const clip = 'arjun-four-0123456789abcdef.m4a';
    room.moment.value = const Event({
      'number': 1,
      'voice': {'clip': clip, 'speaker': 'Arjun Menon', 'text': 'That races away for four.'},
    });
    await tester.pump();
    expect(calls, isNot(contains('playCommentary')));

    active.set(SoundGroup.voices.setting, true);
    await tester.pump();
    room.moment.value = const Event({'number': 2});
    await tester.pump();
    expect(calls, isNot(contains('playCommentary')));

    room.moment.value = const Event({
      'number': 3,
      'voice': {'clip': clip, 'speaker': 'Arjun Menon', 'text': 'That races away for four.'},
    });
    await tester.pump();
    await tester.pump();
    expect(calls, contains('playCommentary'));
    expect(find.textContaining('Arjun Menon', findRichText: true), findsOneWidget);
    expect(find.textContaining('That races away for four.', findRichText: true), findsOneWidget);

    room.moment.value = const Event({
      'number': 4,
      'voice': {'clip': clip, 'speaker': 'Arjun Menon & Rajeev Sharma', 'text': 'A second exchange.'},
    });
    await tester.pump();
    expect(calls.where((call) => call == 'playCommentary'), hasLength(1));
    expect(find.textContaining('That races away for four.', findRichText: true), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2400));
    room.moment.value = const Event({
      'number': 5,
      'voice': {'clip': clip, 'speaker': 'Arjun Menon & Rajeev Sharma', 'text': 'The next exchange.'},
    });
    await tester.pump();
    await tester.pump();
    expect(calls.where((call) => call == 'playCommentary'), hasLength(2));
    expect(find.textContaining('The next exchange.', findRichText: true), findsOneWidget);

    active.set('sound', false);
    await tester.pump();
    expect(calls, contains('stopCommentary'));
    expect(find.textContaining('The next exchange.', findRichText: true), findsNothing);

    active.set('sound', true);
    await tester.pump();
    room.moment.value = const Event({
      'number': 6,
      'voice': {'clip': clip, 'speaker': 'Arjun Menon', 'text': 'The last call.'},
    });
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('The last call.', findRichText: true), findsOneWidget);
    calls.clear();
    room.film.value = Film(
      const Event({
        'number': 7,
        'takes': 6000,
        'ball': {'boundary': 0},
      }),
    );
    await tester.pump();
    expect(calls, contains('stopCommentary'));
    expect(find.textContaining('The last call.', findRichText: true), findsNothing);
  });
}
