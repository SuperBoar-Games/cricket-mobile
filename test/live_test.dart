/// The Live page fed with the messages of a real innings, ball by ball: what is on it keeps its place and size.
library;

import 'dart:convert';
import 'dart:io';

import 'package:cricket/ball_view.dart';
import 'package:cricket/live.dart';
import 'package:cricket/live_facts.dart';
import 'package:cricket/match.dart';
import 'package:cricket/match_room.dart';
import 'package:cricket/models.dart';
import 'package:cricket/orders.dart';
import 'package:cricket/sections.dart' show NameBar;
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

final _text = utf8.decode(gzip.decode(File('test/innings.jsonl.gz').readAsBytesSync()));
List<Json> _record() => [for (final line in const LineSplitter().convert(_text)) jsonDecode(line)];
int _ms(Object? time) => DateTime.parse(time! as String).millisecondsSinceEpoch;

/// When a message came: an event is sent before its ball is shown.
int _came(Json m, int before) => m['now'] == null ? before : _ms(m['now']);

/// The first over again as the Super Over after a tie: the same messages with both innings before them.
List<Json> _superOver() {
  final all = _record(), whole = all.lastWhere((m) => m['type'] == 'turn' && m['play'] != null);
  final Json first = (whole['play']['cards'] as List).first;
  final before = [
    {...first, 'ended': true},
    {...first, 'batting': 1 - (first['batting'] as int), 'target': first['runs'] + 1, 'ended': true},
  ];
  final end = all.firstWhere((m) => m['ball']?['over'] == 1)['number'] as int;
  return [
    for (final m in all)
      if (m['type'] == 'event' ? m['number'] < end : (m['event'] ?? 0) < end)
        {
          ...m,
          if (m['type'] == 'event') 'innings': 2,
          if (m['play'] case final Json play?)
            'play': {
              ...play,
              'cards': [
                ...before,
                for (final card in play['cards'] as List) {...card as Json, 'limit': 6},
              ],
            },
        },
  ];
}

void main() {
  setUpAll(() async {
    for (final font in ['InstrumentSans', 'RobotoCondensed']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });
  setUp(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('cricket/phone'),
      (_) async => null,
    ),
  );

  /// Plays [record] and tells what moved, with the ball after which it did.
  Future<(List<String>, Set<String>)> play(WidgetTester tester, List<Json> record, Size size, double text) async {
    tester.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final whole = record.first;
    var now = _ms(whole['now']);
    final ids = [for (final t in whole['teams'] as List) ...(t['squad'] as List).cast<String>()];
    final s = Session(FakeApi(), FakeAccounts(), link: DeadLink(device: () => now))
      ..user = User({'id': 1, 'name': 'me'})
      ..players = {for (final (i, id) in ids.indexed) id: Player(player(id, name: 'Orlo ${'Velako'.substring(0, 3 + i % 4)}$i'))};
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: const MatchPage(2)),
      ),
    );
    final room = (s.link as DeadLink).watcher as MatchRoom;
    final parts = <String, Finder>{
      'score': find.byType(ScoreLine),
      'tabs': find.byType(NameBar),
      'ground': find.byType(BallView),
      'orders': find.byType(Orders),
      'facts': find.byType(LiveFacts, skipOffstage: false),
      for (final name in ['_Middle', '_Over', '_Crease', '_Conditions'])
        name: find.byWidgetPredicate((w) => '${w.runtimeType}' == name, skipOffstage: false),
    };
    final was = <String, Rect>{}, moved = <String>[], stops = <String>{}, compared = <String>{};
    var allIn = false;
    void look() {
      if (!room.loaded || room.game.play == null || room.game.status != 'playing') return;
      final stop = room.game.j['break']?['kind'] as String?;
      if (stop != null) stops.add(stop);
      final card = room.game.play!.cards.lastOrNull;
      if (card == null || card.ended || card.deliveries == 0) return was.clear();
      // With the last batter in there is nobody left to choose, and the bar is lower from then on.
      if (card.wickets == 9 && !allIn) {
        allIn = true;
        was.clear();
      }
      // While the match stands still the bar asks more, and what is above it makes room.
      if (stop != null) {
        // A timeout taken reads shorter than the overs it may be taken in.
        if (stop == 'timeout') was.removeWhere((name, _) => name == 'facts' || name == '_Conditions');
        return;
      }
      for (final MapEntry(key: name, value: finder) in parts.entries) {
        if (finder.evaluate().isEmpty) continue;
        final at = tester.getRect(finder.first), old = was[name];
        if (old != null) compared.add(name);
        if (old != null && ((old.topLeft - at.topLeft).distance > 0.5 || (old.bottomRight - at.bottomRight).distance > 0.5)) {
          final b = room.events.lastOrNull;
          moved.add('$name after event ${b?.number} (${b?.j['kind']}, ${room.game.j['break']?['kind']}): $old -> $at');
        }
        was[name] = at;
      }
    }

    for (final m in record) {
      final came = _came(m, now);
      while (now < came) {
        now += 250;
        await tester.pump(const Duration(milliseconds: 250));
        look();
      }
      room.receive(m);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'message ${m['type']} ${m['number'] ?? m['turn']}');
    }
    for (var i = 0; i < 80; i++) {
      now += 250;
      await tester.pump(const Duration(milliseconds: 250));
      look();
    }
    expect(compared, parts.keys.toSet(), reason: 'every part was there to be compared');
    if (room.game.play!.superOver) stops.add('super over');
    await tester.pumpWidget(const SizedBox());
    return (moved, stops);
  }

  for (final (size, text) in const [(Size(390, 844), 1.0), (Size(360, 640), 2.0)]) {
    testWidgets('an innings, ${size.width.round()} wide, text x$text', (tester) async {
      final (moved, stops) = await play(tester, _record(), size, text);
      expect(stops, containsAll(['wicket', 'timeout', 'innings']));
      expect(moved, isEmpty, reason: moved.join('\n'));
    });

    testWidgets('a Super Over, ${size.width.round()} wide, text x$text', (tester) async {
      final (moved, stops) = await play(tester, _superOver(), size, text);
      expect(stops, contains('super over'));
      expect(moved, isEmpty, reason: moved.join('\n'));
    });
  }
}
