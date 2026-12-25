/// The entries of the inbox: what was written about one match belongs together, everything else stands for itself.
library;

import 'models.dart';

class Entry {
  Entry(this.key, Message first) : letters = [first];
  final String key;

  /// The newest first, as in the inbox.
  final List<Message> letters;

  Message get last => letters.first;
  bool get read => letters.every((m) => m.read);

  /// What any of them names; the newest wins.
  T? of<T extends Object>(T? Function(Message m) what) => letters.map(what).nonNulls.firstOrNull;

  int? get match => last.kind == 'matchStuck' ? null : of((m) => m.match);
  int? get cup => of((m) => m.cup);

  /// Their words only say again whom the match is against, which the entry's name tells already.
  static const _steps = {'matchTurn', 'matchReady', 'matchStarted'};

  String? get _against => letters.length == 1 && last.kind != 'matchResult' ? null : of((m) => m.rival) ?? of((m) => m.who);
  String get title => _against == null ? last.title : 'Match with $_against';

  /// What happened last, below the [title].
  String get about => _against != null && _steps.contains(last.kind) ? last.title : last.body;
}

List<Entry> entriesOf(List<Message> letters) {
  // Before a match of a cup begins its messages name the fixture only.
  final matches = {
    for (final m in letters)
      if ((m.fixture, m.match) case (final fixture?, final match?)) fixture: match,
  };
  final entries = <String, Entry>{};
  for (final m in letters) {
    final match = m.match ?? matches[m.fixture];
    // A stuck match is that of others: the message goes to those who run the cup.
    final key = m.kind == 'matchStuck'
        ? '${m.id}'
        : match != null
        ? 'match $match'
        : m.fixture != null
        ? 'fixture ${m.fixture}'
        : '${m.id}';
    if (entries[key] case final entry?) {
      entry.letters.add(m);
    } else {
      entries[key] = Entry(key, m);
    }
  }
  return [...entries.values];
}
