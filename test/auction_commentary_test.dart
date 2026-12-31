import 'package:cricket/auction_audio.dart';
import 'package:cricket/auction_commentary.dart';
import 'package:cricket/models.dart';
import 'package:cricket/room.dart';
import 'package:cricket/session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

Json phrase(String id, String event, {String text = 'A good contest.', int priority = 4, Json timing = const {}}) => {
  'commentaryId': id,
  'text': text,
  'triggerEvent': event,
  'category': 'BIDDING',
  'priority': priority,
  'maximumDurationMs': 2000,
  'cooldownSeconds': 300,
  'oncePerPlayer': true,
  'timing': timing,
};

void main() {
  test('an extension, duplicate or pause cannot become a bid; the following lot is introduced once', () {
    AuctionFrame snapshot(int version, Json lotData) {
      final cup = Cup(cupMessage(auction: lotData)['state']);
      return AuctionFrame((cup: cup, lot: cup.auction, version: version));
    }

    final start = snapshot(1, lot(price: 200, leader: 1));
    final extended = snapshot(2, lot(price: 200, leader: 1, endsAt: DateTime.now().add(const Duration(minutes: 1))));
    expect(extended.changes(start), isEmpty);
    expect(extended.changes(extended), isEmpty);
    expect(snapshot(3, lot(price: 200, leader: 1, paused: true)).changes(extended), isEmpty);
    expect(snapshot(3, lot(player: 'p2')).changes(extended), containsAll(['PLAYER_INTRODUCED', 'BIDDING_OPENED']));
  });
  test('recording selection requires eligible public IDs, matching events, sufficient time and cooldown', () {
    final calls = AuctionCalls.read({
      'version': 1,
      'config': {},
      'phrases': [
        phrase('A035', 'BID_ACCEPTED'),
        {...phrase('A045', 'BID_ACCEPTED', priority: 2), 'clip': '/v1/auction-commentary/audio/A045.wav', 'durationMs': 1200},
        phrase(
          'A079',
          'NO_BID_ACTIVITY',
          timing: {
            'idleMs': {'min': 10000},
          },
        ),
      ],
    })!;
    AuctionCall? select(Set<String> ids, String event, int now, {int available = 5000, String player = 'p1', int idle = 0}) =>
        calls.choose(ids, {event}, player: player, now: now, availableMs: available, idleMs: idle);
    final chosen = select({'A035', 'A045'}, 'BID_ACCEPTED', 0)!;
    expect((chosen.id, chosen.clip, chosen.budgetMs), ('A045', 'A045.wav', 1200));
    expect(select({'A035'}, 'BID_ACCEPTED', 0)!.clip, isNull);
    expect(select({'A045'}, 'PLAYER_SOLD', 0), isNull);
    expect(select({'A045'}, 'BID_ACCEPTED', 0, available: 1000), isNull);
    calls.played(chosen, 'p1', 0);
    expect(select({'A035'}, 'BID_ACCEPTED', 500), isNull);
    expect(select({'A045'}, 'BID_ACCEPTED', 310000), isNull);
    expect(select({'A045'}, 'BID_ACCEPTED', 310000, player: 'p2')?.id, 'A045');
    expect(select({'A079'}, 'NO_BID_ACTIVITY', 5000, idle: 9999), isNull);
    expect(select({'A079'}, 'NO_BID_ACTIVITY', 5000, idle: 10000)?.id, 'A079');
  });

  testWidgets('a confirmed bid speaks its exact server phrase, skips duplicates and stays quiet after mute', (tester) async {
    final api = FakeApi({
      'GET /v1/auction-commentary': (_) => {
        'version': 1,
        'config': {},
        'phrases': [phrase('A035', 'BID_ACCEPTED', text: 'Another table joins in.')],
      },
    });
    var now = DateTime.now().millisecondsSinceEpoch;
    final link = DeadLink(device: () => now);
    final s = Session(api, FakeAccounts(), link: link)
      ..user = User({'id': 1, 'name': 'me'})
      ..players = pool;
    final room = Room(api, link, 1, me: 1);
    Json message(int version, {int? price}) => cupMessage(
      version: version,
      auction: lot(price: price, leader: price == null ? null : 2, endsAt: DateTime.fromMillisecondsSinceEpoch(now + 30000))
        ..['commentaryIds'] = ['A035'],
    );
    room.receive(message(4));
    final core = <String>[], extras = <String>[];
    const phone = MethodChannel('cricket/phone');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(phone, (c) async {
      if (c.method == 'auctionSpeech') core.add(c.arguments['text']);
      if (c.method == 'auctionVoiceBusy') return false;
      if (c.method == 'auctionReaction') {
        extras.add(c.arguments['text']);
        return true;
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(phone, null));
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(home: Scaffold(body: AuctionAudio(room))),
      ),
    );
    await tester.pump();
    expect(find.text('Mute auctioneer'), findsOneWidget);
    expect(core.single, contains('Next in the set'));
    expect(extras, isEmpty);
    room.receive(message(5, price: 300));
    room.receive(message(5, price: 300));
    now += 600;
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(core, hasLength(2));
    expect(extras, ['Another table joins in.']);
    await tester.tap(find.text('Mute auctioneer'));
    await tester.pump();
    room.receive(message(6, price: 400));
    now += 5000;
    await tester.pump(const Duration(seconds: 5));
    expect(core, hasLength(2));
    expect(extras, hasLength(1));
    await tester.pumpWidget(const SizedBox());
    room.dispose();
  });
}
