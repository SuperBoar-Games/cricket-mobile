/// Everybody and everything of recorded balls is where the web shows them: the same places.json as in web/test.
library;

import 'dart:convert';
import 'dart:io';

import 'package:cricket/game.dart';
import 'package:cricket/places.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final Map<String, dynamic> all = jsonDecode(utf8.decode(gzip.decode(File('test/places.json.gz').readAsBytesSync())));
  Scene sceneOf(Map<String, dynamic> s) => Scene(
    Ball(s['ball']),
    starts: (s['starts'] as num).toDouble(),
    settles: (s['settles'] as num).toDouble(),
    ends: (s['ends'] as num).toDouble(),
    wide: (s['wide'] as num).toDouble(),
    keeper: s['keeper'],
    leftHanded: s['leftHanded'],
    spins: s['spins'],
    calm: s['calm'],
  );

  for (final b in all['balls'] as List) {
    test(b['name'], () {
      final played = Played(sceneOf(b['scene']));
      for (final Map<String, dynamic> want in b['at'] as List) {
        final t = (want['t'] as num).toDouble(), p = played.at(t);
        void same(String what, Object? got, Object? wanted) {
          if (wanted is List && got is List) {
            expect(got.length, wanted.length, reason: '$what at $t');
            for (final (i, w) in wanted.indexed) {
              same('$what $i', got[i], w);
            }
          } else {
            expect(got, wanted is num ? closeTo(wanted, 0.002) : wanted, reason: '$what at $t');
          }
        }

        List<double> point(At p) => [p.x, p.y, p.z];
        same('eye', [p.eye.x, p.eye.y, p.eye.wide], want['eye']);
        same('ball', p.ball == null ? null : [...point(p.ball!), p.held], want['ball']);
        same(
          'way',
          p.way.isEmpty
              ? <Object>[]
              : [
                  for (final i in const [0, 20, 40]) point(p.way[i]),
                ],
          want['way'],
        );
        same('trail', p.trail, want['trail']);
        List<double> spot(Offset at) => [at.dx, at.dy];
        same('review', switch (p.review) {
          null => null,
          final r => [
            r.shows,
            spot(r.ball),
            spot(r.way[8]),
            spot(r.way[16]),
            [for (final at in r.on) spot(at)],
            [
              for (final m in r.marks) [m.of.name, m.text, m.against, m.shows, ...spot(m.at), m.z],
            ],
            r.line,
            r.height,
          ],
        }, want['review']);
        same('wickets', [p.wickets.$1, p.wickets.$2], want['wickets']);
        same('rope', p.rope, want['rope']);
        same('word', switch (p.word) {
          null => null,
          (final id, final did, final at) => [id, did.name, at.dx, at.dy],
        }, want['word']);
        same('six', switch (p.six) {
          null => null,
          final six => [six.metres, six.since, six.sea, six.at.dx, six.at.dy],
        }, want['six']);
        same('people', [
          for (final m in p.people)
            [m.id, m.role.name, m.act == Act.throws ? 'throw' : m.act.name, m.x, m.y, m.turn, m.part, m.pace, m.high, m.left],
        ], want['people']);
      }
    });
  }
}
