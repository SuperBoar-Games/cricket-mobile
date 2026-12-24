/// The live connection and the room behind it, against a small server that can be slow, silent or gone.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cricket/api.dart';
import 'package:cricket/link.dart';
import 'package:cricket/models.dart';
import 'package:cricket/room.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures.dart';

/// The server: its clock runs [ahead] of the phone's, and each message takes [there] and [back] on its way.
class Server {
  Server(this._http) {
    _http.listen((request) async {
      if (refuse || !WebSocketTransformer.isUpgradeRequest(request)) {
        request.response.statusCode = 401;
        return request.response.close();
      }
      final socket = await WebSocketTransformer.upgrade(request);
      connections++;
      dialled.add(DateTime.now());
      if (hangUp) return socket.close(1001);
      live = socket;
      socket.listen((text) async {
        final Json m = jsonDecode(text);
        if (m['type'] == 'clock') {
          await Future<void>.delayed(there());
          final now = stamp();
          await Future<void>.delayed(back());
          if (socket == live) socket.add(jsonEncode({'type': 'clock', 'client': m['client'], 'now': now}));
        } else {
          asked.add(m);
          onWatch?.call(m);
        }
      });
    });
  }

  static Future<Server> start() async => Server(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _http;
  WebSocket? live;
  int connections = 0;
  bool refuse = false, hangUp = false;
  Duration ahead = Duration.zero;
  Duration Function() there = () => Duration.zero, back = () => Duration.zero;
  final asked = <Json>[], dialled = <DateTime>[];
  void Function(Json)? onWatch;

  String stamp() => DateTime.now().add(ahead).toUtc().toIso8601String();
  void send(Json message) => live!.add(jsonEncode({...message, 'now': stamp()}));
  Future<WebSocket> dial() => WebSocket.connect('ws://127.0.0.1:${_http.port}');
  void hang(int code) {
    live!.close(code);
    live = null;
  }

  Future<void> stop() => _http.close(force: true);
}

Future<void> when(Listenable thing, bool Function() ready) async {
  if (ready()) return;
  final done = Completer<void>();
  void look() {
    if (ready() && !done.isCompleted) done.complete();
  }

  thing.addListener(look);
  await done.future.timeout(const Duration(seconds: 8));
  thing.removeListener(look);
}

Future<void> soon(bool Function() ready) async {
  for (var i = 0; !ready(); i++) {
    if (i > 800) fail('it did not happen');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  late Server server;
  late Link link;
  var ended = 0;

  setUp(() async {
    server = await Server.start();
    ended = 0;
    link = Link(dial: server.dial, onEnded: () => ended++, pauses: const [0, 60, 120, 240]);
  });
  tearDown(() async {
    link.dispose();
    await server.stop();
  });

  Room room([Api? api]) => Room(api ?? FakeApi(), link, 1, me: 1);

  group('the clock', () {
    test('is right although the server is ahead and the way is slow and uneven', () async {
      final dice = Random(4);
      server.ahead = const Duration(seconds: 37);
      server.there = () => Duration(milliseconds: 20 + dice.nextInt(100));
      server.back = () => Duration(milliseconds: 20 + dice.nextInt(100));
      final end = DateTime.now().add(server.ahead + const Duration(seconds: 10));
      var trips = 0;
      server.onWatch = (_) {};
      link.addListener(() => trips++);
      link.open();
      await when(link, () => trips > 0);
      // Five trips of at most 240 ms.
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      final truth = end.difference(DateTime.now().add(server.ahead)).inMilliseconds;
      // Half the difference between the two ways is the most a clock check can be off.
      expect(link.until(end), closeTo(truth, 55));
    });

    test('never goes below zero', () => expect(link.until(DateTime(2020)), 0));

    test('is already close with the first message, before any check is answered', () async {
      server.ahead = const Duration(seconds: -20);
      server.there = () => const Duration(seconds: 3);
      server.onWatch = (_) => server.send(cupMessage(auction: lot()));
      final cup = room();
      link.open();
      await when(cup, () => cup.loaded);
      final end = DateTime.now().add(server.ahead + const Duration(seconds: 10));
      expect(link.until(end), closeTo(10000, 300));
      cup.dispose();
    });
  });

  group('after a break', () {
    test('it connects again and asks only for what it missed', () async {
      server.onWatch = (m) => server.send(cupMessage(version: m['after'] == null ? 5 : 9, auction: lot()));
      final cup = room();
      link.open();
      await when(cup, () => cup.version == 5);
      expect(server.asked.single['after'], isNull);
      server.hang(1001);
      await when(cup, () => cup.version == 9);
      expect(server.connections, 2);
      expect(server.asked.last['after'], 5);
      cup.dispose();
    });

    test('a phone that was away for 40 seconds shows the state of now, not what it slept through', () async {
      var price = 200, version = 5;
      server.onWatch = (_) => server.send(
        cupMessage(
          version: version,
          auction: lot(price: price, endsAt: DateTime.now().add(const Duration(seconds: 9))),
        ),
      );
      final cup = room();
      link.open();
      await when(cup, () => cup.loaded);
      link.close();
      server.live = null;
      (price, version) = (900, 31);
      final states = <int?>[];
      cup.addListener(() => states.add(cup.cup.auction!.price));
      final back = Stopwatch()..start();
      link.open();
      await when(cup, () => cup.version == 31);
      expect(states, [900]);
      expect(back.elapsedMilliseconds, lessThan(500));
      expect(link.until(cup.cup.auction!.endsAt!), closeTo(9000, 400));
      expect(link.offline, isFalse);
      cup.dispose();
    });

    test('the pauses grow while the server hangs up at once', () async {
      server.hangUp = true;
      link.open();
      await soon(() => server.connections == 5);
      final gaps = [for (var i = 1; i < 5; i++) server.dialled[i].difference(server.dialled[i - 1]).inMilliseconds];
      expect(gaps[1], greaterThanOrEqualTo(60));
      expect(gaps[2], greaterThanOrEqualTo(120));
      expect(gaps[3], greaterThanOrEqualTo(240));
    });

    test('it says offline only after a while, and stops saying it when connected', () async {
      server.hangUp = true;
      final gone = Stopwatch()..start();
      link.open();
      await when(link, () => link.offline);
      expect(gone.elapsedMilliseconds, greaterThanOrEqualTo(1450));
      server.hangUp = false;
      await when(link, () => !link.offline);
    });
  });

  test('a cup that is open twice stays live in both, and in the first when the second closes', () async {
    Json sale(int version, String player) => {
      'type': 'auction',
      'cup': 1,
      'version': version,
      'auction': <String, dynamic>{},
      'purses': <Json>[],
      'results': [
        {'player': player, 'team': 1, 'price': 200, 'round': 0},
      ],
      'you': you(),
    };
    server.onWatch = (m) => m['type'] == 'watch' ? server.send(cupMessage(auction: lot())) : null;
    final first = room(), second = room();
    link.open();
    await when(second, () => second.loaded);
    server.send(sale(6, 'p2'));
    await when(second, () => second.version == 6);
    second.dispose();
    server.send(sale(7, 'p3'));
    await when(first, () => first.version == 7);
    expect([for (final s in first.own!.squad) s.player], ['p4', 'p2', 'p3']);
    expect(server.asked.where((m) => m['type'] == 'unwatch'), isEmpty);
    first.dispose();
  });

  test('an ended session does not connect again', () async {
    link.open();
    await soon(() => server.live != null);
    server.hang(1008);
    await soon(() => ended == 1);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(server.connections, 1);
  });

  test('a session refused at the door counts as ended', () async {
    server.refuse = true;
    link.open();
    await soon(() => ended == 1);
  });

  group('the room', () {
    Json change(int version, {Json? auction, List<Json> results = const [], List<Json> purses = const []}) => {
      'type': 'auction',
      'cup': 1,
      'version': version,
      'auction': {...(auction ?? lot())}..removeWhere((k, _) => k == 'coming' || k == 'unsold'),
      'purses': purses,
      'results': results,
      'you': you(),
    };

    test('ignores an older version and does not count a sale twice', () {
      final cup = room()..receive(cupMessage(auction: lot(price: 300)));
      final sale = change(
        6,
        auction: lot(player: 'p2'),
        results: [
          {'player': 'p1', 'team': 1, 'price': 320, 'round': 0},
        ],
        purses: [
          {'id': 1, 'left': 9130, 'players': 2},
        ],
      );
      cup
        ..receive(sale)
        ..receive(sale)
        ..receive(change(4, auction: lot(price: 100)));
      expect(cup.version, 6);
      expect(cup.own!.left, 9130);
      expect([for (final s in cup.own!.squad) s.player], ['p4', 'p1']);
      expect(cup.cup.results.length, 1);
      expect(cup.cup.auction!.coming, ['p3']);
      cup.dispose();
    });

    test('sends a bid again with the same id until the server answers', () async {
      var tries = 0;
      final api = FakeApi({
        'POST /v1/cups/1/auction/bids': (_) => ++tries < 3 ? throw const NoAnswer() : {'version': 5},
      });
      final cup = room(api)..receive(cupMessage(auction: lot()));
      await cup.bid(cup.cup.auction!);
      expect(tries, 3);
      expect({for (final (_, body) in api.asked) body!['id']}.length, 1);
      expect(api.asked.first.$2, containsPair('price', 200));
      cup.dispose();
    });

    test('gives up a bid without an answer once the price has moved', () async {
      late final Room cup;
      final api = FakeApi({
        'POST /v1/cups/1/auction/bids': (_) {
          cup.receive(change(6, auction: lot(price: 200, leader: 2, next: 220)));
          throw const NoAnswer();
        },
      });
      cup = room(api)..receive(cupMessage(auction: lot()));
      await expectLater(cup.bid(cup.cup.auction!), throwsA(isA<NoAnswer>()));
      expect(api.asked.length, 1);
      expect(cup.busy, isEmpty);
      cup.dispose();
    });

    test('bids the price that was seen, and passes the refusal on', () async {
      final api = FakeApi({
        'POST /v1/cups/1/auction/bids': (_) => throw const Refused(409, 'price_moved', 'The price has moved.', {'version': 6}),
      });
      final cup = room(api)..receive(cupMessage(auction: lot()));
      final seen = Lot({...cup.cup.auction!.j});
      cup.receive(change(6, auction: lot(price: 200, leader: 2, next: 220)));
      await expectLater(cup.bid(seen), throwsA(isA<Refused>()));
      expect(api.asked.single.$2!['price'], 200);
      cup.dispose();
    });

    test('keeps chat in order, counts what is unread and drops doubles', () {
      Json said(int id, int who) => jsonDecode(
        jsonEncode({
          'type': 'chat',
          'message': {
            'id': id,
            'from': {'id': who, 'name': 'x'},
            'body': 'hi',
            'sentAt': '2026-12-24T00:00:00Z',
            'removed': false,
          },
        }),
      );
      final cup = room();
      cup
        ..receive({'type': 'chatHistory', 'messages': <Json>[], 'more': false, 'removed': <int>[], 'lastRead': 0})
        ..receive(said(3, 2))
        ..receive(said(3, 2))
        ..receive(said(4, 1))
        ..receive(said(5, 2))
        ..receive({'type': 'chatRemoved', 'message': 5});
      expect([for (final m in cup.chat.messages) m.id], [3, 4, 5]);
      expect(cup.chat.unread, 1);
      cup.chat.markRead();
      expect(cup.chat.unread, 0);
      cup.dispose();
    });
  });
}
