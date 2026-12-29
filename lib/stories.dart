/// How the pages of the Buzz use the stories of a cup: which of them lead, which belong together, and their figures as text.
/// The same choices as in the web's cup/stories.ts.
library;

import 'fixtures.dart';
import 'models.dart';
import 'widgets.dart';

extension type const Story(Json j) implements Object {
  String get id => j['id'];
  String get kind => j['kind'] ?? '';
  String get type => j['type'];
  String get title => j['title'];
  String get body => j['body'];
  List<int> get teams => ((j['teams'] as List?) ?? const []).cast();
  DateTime? get at => DateTime.tryParse(j['at'] ?? '')?.toLocal();
  int get importance => j['importance'];
  int? get fixture => j['fixture'];
  Json? get post => j['post'];

  /// What managers said about it: team, manager and body.
  List<Json> get voices => ((j['voices'] as List?) ?? const []).cast();
  Json get facts => j['facts'] ?? const {};
  String? get player => facts['player'];
  int? get price => facts['price'];
  int? get buyer => facts['buyer'];

  /// "102*" and "3/20", empty where the story tells of none.
  String get runs => switch (facts['bat']) {
    final Json bat => '${bat['runs']}${bat['notOut'] == true ? '*' : ''}',
    _ => '',
  };
  String get wickets => switch (facts['bowl']) {
    final Json bowl => '${bowl['wickets']}/${bowl['conceded']}',
    _ => '',
  };

  /// "213/7" and "202", in the order of [teams].
  List<String> get scores => [
    for (final Json s in (facts['scores'] as List?) ?? const []) s['allOut'] == true ? '${s['runs']}' : '${s['runs']}/${s['wickets']}',
  ];
}

List<Story> storiesOf(List<dynamic> list) => list.cast<Json>().map(Story.new).toList();

const _cards = 4;

/// The front page is made of the newest stories only, or an early record would stand there until the end.
const _fresh = 24;

typedef Front = ({Story? lead, List<Story> cards, List<Story> rest});

int _byPrice(Story a, Story b) => (b.price ?? 0).compareTo(a.price ?? 0);

/// Sorts without changing the order of equals, which a plain sort does not promise.
List<Story> _sorted(Iterable<Story> stories, int Function(Story, Story) by) {
  final places = [...stories.indexed]..sort((a, b) => by(a.$2, b.$2) != 0 ? by(a.$2, b.$2) : a.$1.compareTo(b.$1));
  return [for (final (_, s) in places) s];
}

/// The [stories] come with the latest first. What managers say has a place of its own and is not among them.
Front frontPage(List<Story> stories) {
  final news = [...stories.where((s) => s.post == null)];
  List<Story> without(Iterable<Story> taken) {
    final ids = {for (final s in taken) s.id};
    return [...news.where((s) => !ids.contains(s.id))];
  }

  final dearest = _sorted(news.where((s) => s.kind == 'auction'), _byPrice);
  final played = _sorted(news.where((s) => s.kind != 'auction').take(_fresh), (a, b) => b.importance.compareTo(a.importance));
  if (played.isEmpty) {
    return (lead: dearest.firstOrNull, cards: [...dearest.skip(1).take(_cards)], rest: without(dearest.take(1 + _cards)));
  }
  final lead = played.first, kinds = {lead.kind};
  // One of each kind first.
  final first = [...played.skip(1).where((s) => kinds.add(s.kind))], ids = {for (final s in first) s.id};
  final cards = [
    ...[...first, ...played.skip(1).where((s) => !ids.contains(s.id)), ...dearest].take(_cards),
  ];
  return (lead: lead, cards: cards, rest: without([lead, ...cards]));
}

/// Stories that say the same of others on one day become one, where the first of them stood.
List<List<Story>> inGroups(List<Story> stories) {
  final groups = <Object, List<Story>>{};
  for (final s in stories) {
    final alike = s.kind == 'auction' || s.kind == 'player', at = s.at;
    (groups[alike ? (s.kind, at?.year, at?.month, at?.day) : s.id] ??= []).add(s);
  }
  return [for (final g in groups.values) g.first.kind == 'auction' ? _sorted(g, _byPrice) : g];
}

/// The first of each text: computer managers have only a few sentences for many matches.
List<Json> saidOnce(List<Json> said) {
  final heard = <Object?>{};
  return [...said.where((s) => heard.add(s['body']))];
}

/// "KL Rahool 323 runs, Krunal Pandia 12 wickets": the two to watch in a match to come.
String starsOf(Json preview) => [
  for (final Json s in (preview['stars'] as List?) ?? const [])
    '${s['name']} ${(s['runs'] ?? 0) > 0 ? count(s['runs'], 'run') : count(s['wickets'] ?? 0, 'wicket')}',
].join(', ');

/// "Both bid for Virat Kholi, Rashid Kahn and 12 more."
String bothBid(List<String> names) {
  final more = names.length - 2;
  return 'Both bid for ${names.take(2).join(more > 0 ? ', ' : ' and ')}${more > 0 ? ' and $more more' : ''}.';
}

Fixture? fixtureOf(Cup cup, int? id) => id == null ? null : cup.fixtures.where((f) => f.id == id).firstOrNull;

/// "Round 8" or what the story is about.
String occasionOf(Cup cup, Story s) => switch (fixtureOf(cup, s.fixture)) {
  final f? => stageText(f),
  null => s.type,
};
