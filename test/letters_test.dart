/// How the messages of the inbox come together to entries.
library;

import 'package:cricket/letters.dart';
import 'package:cricket/models.dart';
import 'package:flutter_test/flutter_test.dart';

Message _letter(int id, String kind, Json data, {bool read = true}) => Message({
  'id': id, 'kind': kind, 'title': kind, 'body': 'About $kind', 'data': data, 'createdAt': '2026-12-24T12:00:00.000Z', 'read': read, //
});

void main() {
  test('the messages of one match are one entry, those before it began too', () {
    final all = entriesOf([
      _letter(9, 'matchStarted', {'match': 5, 'fixture': 2, 'cup': 1, 'who': 'River Rhinos'}, read: false),
      _letter(8, 'tradeDone', {'cup': 1}),
      _letter(7, 'matchMoved', {'fixture': 2, 'cup': 1, 'who': 'tarn', 'rival': 'River Rhinos', 'jersey': 'rhinos'}),
      _letter(6, 'matchMoved', {'fixture': 3, 'cup': 1}),
    ]);
    expect([for (final e in all) e.key], ['match 5', '8', 'fixture 3']);
    expect(all.first.letters, hasLength(2));
    expect(all.first.read, isFalse);
    expect(all.first.of((m) => m.jersey), 'rhinos');
    expect((all.first.title, all.first.about), ('Match with River Rhinos', 'matchStarted'));
  });

  test('matches without a cup stay apart, though each says 0 for it', () {
    final all = entriesOf([
      for (final match in [743, 741]) _letter(match, 'matchTurn', {'match': match, 'cup': 0, 'fixture': 0, 'rival': 'Kaziranga Rhinos'}),
    ]);
    expect([for (final e in all) e.key], ['match 743', 'match 741']);
    expect(all.first.cup, isNull);
    expect(all.first.title, 'matchTurn');
  });

  test('a result alone names the other team', () {
    final [e] = entriesOf([
      _letter(1, 'matchResult', {'match': 741, 'rival': 'Sundarban Tigers', 'jersey': 'mantas', 'won': false}),
    ]);
    expect((e.title, e.about, e.of((m) => m.won)), ('Match with Sundarban Tigers', 'About matchResult', false));
  });

  test('stuck matches of others stand for themselves', () {
    final all = entriesOf([
      for (final id in [2, 1]) _letter(id, 'matchStuck', {'match': 7, 'cup': 1}),
    ]);
    expect(all, hasLength(2));
    expect((all.first.match, all.first.cup), (null, 1));
  });
}
