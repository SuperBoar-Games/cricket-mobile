/// What the commentary says besides the balls, as in web/test/commentary.test.ts, and what is heard of a ball.
library;

import 'dart:convert';
import 'dart:io';

import 'package:cricket/ball_view.dart' show soundsOf;
import 'package:cricket/game.dart';
import 'package:cricket/match_room.dart' show Film;
import 'package:cricket/models.dart';
import 'package:cricket/places.dart';
import 'package:flutter_test/flutter_test.dart';

Json _line(String player, int runs, int balls) => {'player': player, 'runs': runs, 'balls': balls};

Event _ball(List<Json> bat, {Json ball = const {}, (String, int, int) bowl = ('q1', 0, 0)}) => Event({
  'number': 1,
  'innings': 0,
  'ball': {'over': 0, 'number': 1, 'batting': 0, 'batter': bat.first['player'], 'bat': 0, ...ball},
  'bat': bat,
  'bowl': {'player': bowl.$1, 'wickets': bowl.$2, 'runs': bowl.$3, 'balls': 6},
});

Event _other(String kind, Json what) => Event({'number': 2, 'innings': 0, kind: what});

void main() {
  final first = _ball([_line('a', 0, 1), _line('b', 0, 0)], ball: {'number': 0});
  List<String?> arrivals(List<Event> events) => [for (final e in told(events)) ?e.arrival];

  test('who comes in is said before their first ball, whichever end they are at, and the openers are not', () {
    final events = [
      first,
      _ball([_line('b', 1, 1), _line('c', 0, 0)]),
      _ball([_line('c', 4, 1), _line('b', 1, 1)]),
      _ball([_line('d', 0, 1), _line('c', 4, 1)]),
    ];
    expect([for (final e in told(events)) e.arrival ?? e.ball!.batter], ['a', 'c', 'b', 'c', 'd', 'd']);
    expect(arrivals(events.sublist(2)), ['d']);
  });

  test('who comes in for somebody retired is named once', () {
    final retired = _other('retired', {'player': 'a', 'in': 'c'});
    expect(
      arrivals([
        first,
        retired,
        _ball([_line('c', 0, 1), _line('b', 0, 0)]),
      ]),
      isEmpty,
    );
  });

  test('a timeout knows the ball before it', () {
    final timeout = _other('timeout', {'side': 1});
    expect(told([timeout]).single.after, isNull);
    expect(told([first, timeout]).last.after, first.ball);
  });

  test('at the end of an innings it names the best of both sides, when every ball is there', () {
    final end = _other('inningsEnd', {'batting': 0, 'runs': 61, 'wickets': 1});
    final events = [
      first,
      _ball([_line('a', 30, 20), _line('b', 30, 18)], bowl: ('q1', 1, 20)),
      _ball([_line('c', 1, 1), _line('b', 30, 18)], bowl: ('q2', 1, 12)),
      end,
    ];
    (String?, String?) best(List<Event> events) => (told(events).last.bestBat?.player, told(events).last.bestBowl?.player);
    expect(best(events), ('b', 'q2'));
    expect(best(events.sublist(1)), (null, null));
    expect(best([first, end]), (null, null));
  });

  test('a fifty or hundred is told of the ball that reached it alone', () {
    int? after(int runs, int bat) => _ball([_line('a', runs, 33), _line('b', 80, 40)], ball: {'bat': bat}).reached?.mark;
    expect(
      [after(49, 1), after(50, 1), after(54, 6), after(54, 4), after(100, 2), after(103, 6), after(103, 1), after(50, 0)],
      [null, 50, 50, null, 100, 100, null, null],
    );
  });

  group('sounds', () {
    final Json scene =
        (jsonDecode(utf8.decode(gzip.decode(File('test/places.json.gz').readAsBytesSync())))['balls'] as List).first['scene'];

    List<String> heard(Json change, {int runs = 0}) {
      final Json b = {...scene['ball'], 'boundary': 0, 'dismissal': null, 'fielding': <String, dynamic>{}, ...change};
      final film = Film(
        Event({
          'number': 1,
          'innings': 0,
          'at': '2026-01-01T00:00:00Z',
          'takes': 9000,
          'ball': b,
          'bat': [_line(b['batter'], runs, 30)],
        }),
      );
      final played = Played(
        Scene(Ball(b), starts: 0, settles: 7, ends: 9, wide: 80, keeper: 'k', leftHanded: false, spins: false, calm: false),
      );
      return [
        for (final (_, sound) in soundsOf(film, played, 'k', null))
          if (sound != 'pitch') sound,
      ];
    }

    test('an edge the keeper takes is in the gloves, and one that goes past them is not', () {
      final Json out = {
        'contact': 'edge',
        'dismissal': {'how': 'caught', 'batter': 'a'},
        'bat': 0,
      };
      expect(
        heard({
          ...out,
          'fielding': {'stopped': 'k'},
        }),
        ['bat3', 'gloves', 'wicket'],
      );
      expect(
        heard({
          ...out,
          'fielding': {'stopped': 'f'},
        }),
        ['bat3', 'wicket'],
      );
    });

    test('a fifty that was run is applauded, and one that was hit over the rope only once', () {
      final Json hit = {'contact': 'bat', 'shot': 'drive'};
      expect(heard({...hit, 'bat': 1}, runs: 50), ['bat1', 'four']);
      expect(heard({...hit, 'bat': 1}, runs: 51), ['bat1']);
      expect(heard({...hit, 'bat': 4, 'boundary': 4}, runs: 52), ['bat1', 'four']);
    });
  });
}
