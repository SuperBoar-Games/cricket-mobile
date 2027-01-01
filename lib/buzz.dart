/// Gully Buzz: the news of a cup, its rivalries, what the managers say, and what they are known for. The server writes all of
/// it from what happened; here it is read. The forms with which managers have their say are in press.dart.
library;

import 'package:material_ui/material_ui.dart';

import 'cup_matches.dart' show StageCard;
import 'cup_teams.dart';
import 'fixtures.dart';
import 'models.dart';
import 'motion.dart';
import 'players.dart' show showPlayer;
import 'press.dart';
import 'room.dart';
import 'scene.dart';
import 'session.dart';
import 'speech.dart';
import 'stories.dart';
import 'table.dart';
import 'theme.dart';
import 'widgets.dart';

class BuzzPage extends StatefulWidget {
  const BuzzPage(this.room, {super.key});
  final Room room;

  @override
  State<BuzzPage> createState() => _BuzzPageState();
}

class _BuzzPageState extends State<BuzzPage> {
  static const _loading = Loading('Opening the newsroom', [Pale.match, Pale.list]);

  /// What was chosen, opened or typed: a new answer of the server, another part of the page or scrolling leaves it as it is.
  final _kept = <String, Object?>{};
  late final _parts = {'Newsroom': _news, 'Rivalries': _rivalries, 'Press room': _press, 'Legacy': _legacy};

  void _keep(String key, Object? value) {
    if (mounted) setState(() => _kept[key] = value);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.room, widget.room.news]),
    builder: (_, _) {
      final room = widget.room;
      Widget page(Widget Function(String name) part) =>
          ScenePage.parts({for (final name in _parts.keys) name: part(name)}, title: 'Gully Buzz');
      if (!room.loaded) {
        final blank = room.error == null ? _loading : Blank.failed(room.error!, gone: room.gone, again: () => room.link.catchUp(room));
        return page((_) => Beach(child: blank));
      }
      return Fetch(
        '/v1/cups/${room.id}/buzz',
        // The recruitment of a campaign writes stories too, which the server does not announce.
        version: Object.hash(room.news.value, room.cup.recruitment?.method, room.cup.recruitment?.picks.length),
        loading: _loading,
        around: (blank) => page((_) => Beach(child: blank)),
        (context, answer, again) {
          final v = BuzzView(room, answer, again, _kept, _keep);
          // Below the page, so that a part can lead to another one.
          return page(
            (name) => Builder(builder: (context) => SandList(name, [?_campaign(v), ..._parts[name]!(context, v)], refresh: again)),
          );
        },
      );
    },
  );
}

/// How far a campaign for a crown is.
Widget? _campaign(BuzzView v) => switch (v.j['campaign']) {
  final Json c => SandPart(c['chapter'], [
    Text('${c['region']} · Attempt ${c['attempt']}', style: sandText),
    Text('Regional respect · ${c['respect']}', style: sandText),
  ]),
  _ => null,
};

/// What the server sent, the ways to change it, and what the reader chose on the page.
class BuzzView {
  BuzzView(this.room, this.j, this.again, this._kept, this.keep);
  final Room room;
  final Json j;
  final Future<void> Function() again;
  final Map<String, Object?> _kept;
  final void Function(String key, Object? value) keep;

  T kept<T>(String key, T start) => _kept[key] as T? ?? start;

  Cup get cup => room.cup;
  bool get muted => j['muted'];
  bool get canPost => j['canPost'];
  bool get canSpeak => canPost && !muted && cup.teams.length > 1;
  int? get own => room.you.team;
  List<Json> list(String key) => (j[key] as List).cast();
  late final stories = storiesOf(j['stories']);

  /// Who said what last comes first.
  late final posts = [...list('posts').reversed];

  String nameOf(int? team) => cup.team(team)?.name ?? 'Former team';
  (String, String)? shirtOf(int? team) => switch (cup.team(team)) {
    final t? => (t.jersey, t.emblem),
    null => null,
  };
  List<(String, String)> shirtsOf(Iterable<int?> teams) => [for (final id in teams) ?shirtOf(id)];

  Future<void> write(String method, String path, [Json? body]) async {
    await room.api.call(method, '/v1/cups/${room.id}/buzz/$path', body: body);
    await again();
  }
}

/// The jersey of a team, or people where it is no more.
Widget _shirt(BuzzView v, int? id, double size) => switch (v.shirtOf(id)) {
  (final jersey, final emblem) => Shirt(jersey, emblem, size: size),
  null => const Disc(Icon(Icons.groups)),
};

/// A card that belongs to the one above it, without a name of its own.
Widget apart(Widget card) => Padding(padding: const EdgeInsets.only(top: 12), child: card);

/// A button as wide as its words, under what it belongs to.
Widget _more(BuildContext context, String text, VoidCallback go) => Padding(
  padding: const EdgeInsets.only(top: 12, bottom: 6),
  child: Align(
    alignment: Alignment.centerLeft,
    child: Give(FilledButton(style: Around.of(context).second, onPressed: go, child: Text(text))),
  ),
);

const _words = TextStyle(fontSize: 16, height: 1.4, color: Shade.onSea);

Widget _headline(String text) => Text(text, style: big(28, color: Shade.cream));
Widget _said(String text) => Padding(
  padding: const EdgeInsets.only(top: 6),
  child: Text(text, style: _words),
);

// ---------- The newsroom ----------

/// How many rows a list begins with, and how many more each tap brings.
const _few = 8, _next = 20;

List<Widget> _news(BuildContext context, BuzzView v) {
  final (:lead, :cards, :rest) = frontPage(v.stories);
  final quotes = saidOnce(v.list('computerQuotes')), posts = v.posts.take(3).toList(), fans = saidOnce(v.list('fans'));
  final ahead = [...v.list('previews')], shown = v.kept('fans', 4);
  bool mine(Json p) => (p['teams'] as List).contains(v.own);
  // Your next one, and what the others play until then.
  final next = [...ahead.where(mine).take(1), ...ahead.where((p) => !mine(p)), ...ahead.where(mine).skip(1)].take(3).toList();
  return [
    if (lead == null) _Waiting(v) else _Lead(v, lead),
    for (final s in cards) apart(_StoryCard(v, s)),
    if (next.isNotEmpty)
      SandPart('Next matches', [
        for (final p in next)
          if (fixtureOf(v.cup, p['fixture']) case final f?) MatchRow(v.room, f, note: _worth(context, v, p, f), last: p == next.last),
      ]),
    if (!v.muted && (posts.isNotEmpty || quotes.isNotEmpty || v.canSpeak))
      SandPart('Managers', [
        if (posts.isEmpty && quotes.isEmpty) _silence(v),
        for (final p in posts) _Said(v, p),
        for (final q in quotes.take(3 - posts.length)) _Quoted(v, q),
        if (v.canSpeak) _speakUp(context, v),
      ]),
    if (rest.isNotEmpty) _Headlines(v, rest, rest.every((s) => s.kind == 'auction') ? 'More bidding wars' : 'More headlines'),
    if (!v.muted && fans.isNotEmpty)
      SandPart('Fan zone', [
        const Text('Fictional in-game supporters', style: sandText),
        for (final f in fans.take(shown))
          _spaced(
            Speech(
              f['body'],
              name: f['handle'],
              about: '${f['personality']}, ${count(f['reactions'], 'reaction')}',
              shirt: v.shirtOf(f['team']),
            ),
          ),
      ]),
    if (!v.muted && fans.length > shown) _more(context, 'Show more', () => v.keep('fans', shown + _few)),
  ];
}

Widget _spaced(Widget child) => Padding(padding: const EdgeInsets.only(top: 6, bottom: 8), child: child);

Widget _silence(BuzzView v) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8),
  child: Row(
    spacing: 12,
    children: [
      _shirt(v, v.own, 48),
      const Expanded(child: Text('Nobody has spoken yet. The first word is yours.', style: TextStyle(fontSize: 16, height: 1.35))),
    ],
  ),
);

Widget _speakUp(BuildContext context, BuzzView v) => Padding(
  padding: const EdgeInsets.only(top: 10, bottom: 6),
  child: Give(
    FilledButton(
      onPressed: () => speak(context, v),
      child: const Text('Make a manager statement', textAlign: TextAlign.center),
    ),
  ),
);

/// What is special about a match to come, or nothing.
String? _worth(BuildContext context, BuzzView v, Json preview, Fixture f) {
  final words = f.stage == 'league' ? starsOf(preview) : preview['stakes'] as String;
  if (words.isNotEmpty) return words;
  final teams = preview['teams'] as List;
  for (final r in v.list('rivalries')) {
    if (!teams.every((r['teams'] as List).contains)) continue;
    final bids = _duels(context, r);
    if (bids.isNotEmpty) return bothBid(bids);
  }
  return null;
}

/// The players for whom two rivals bid against each other.
List<String> _duels(BuildContext context, Json rivalry) {
  final players = context.session.players;
  return [
    for (final e in (rivalry['events'] as List).cast<Json>())
      if ('${e['id']}'.split(':') case ['auction', _, ...final id])
        players[id.join(':')]?.name ?? '${e['label']}'.replaceFirst('Bidding duel for ', ''),
  ];
}

/// Before the first story.
class _Waiting extends StatelessWidget {
  const _Waiting(this.v);
  final BuzzView v;

  @override
  Widget build(BuildContext context) {
    final cup = v.cup, open = cup.status == 'open', teams = [...cup.teams.where((t) => !t.removed)];
    final shown = {?v.own, ...teams.map((t) => t.id)}.take(2);
    return StageCard(v.shirtsOf(shown), false, [
      _headline('The stage is set'),
      _said(
        '${open ? '${count(teams.length, 'team')} of ${cup.size} ${teams.length == 1 ? 'has' : 'have'} joined. ' : ''}'
        '${open || cup.auction != null ? 'The auction writes the first headlines.' : 'The first match writes the first headline.'}',
      ),
    ]);
  }
}

/// Where a story leads: to its player, its match, or the page of its team.
VoidCallback? _wayOf(BuildContext context, BuzzView v, Story s) {
  // The council of a region has no page of its own, and what was said is read here.
  if (s.kind == 'council' || s.voices.isNotEmpty) return null;
  final cup = v.cup, player = context.session.players[s.player], fixture = fixtureOf(cup, s.fixture);
  if (player != null && (fixture == null || s.kind == 'star')) return () => showPlayer(context, player);
  if (s.kind == 'qualify') {
    return () => open<void>(context, ScenePage(title: 'Table', about: cup.name, body: TablePage(v.room))).ignore();
  }
  if (fixture != null) return () => openFixture(context, v.room, fixture);
  final team = s.teams.map(cup.team).nonNulls.firstOrNull;
  return team == null ? null : () => showSquad(context, v.room, team.id);
}

/// Under a story: what the managers said about it, and the way to answer the council.
List<Widget> _voices(BuildContext context, BuzzView v, Story s, {bool dark = false}) {
  Widget button(String text, VoidCallback go) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Give(FilledButton(style: dark ? second : secondOnSand, onPressed: go, child: Text(text))),
    ),
  );
  final said = s.voices, one = said.length == 1;
  return [
    if (said.isNotEmpty)
      button(
        one ? 'Read the manager’s remarks' : 'Read the press conference',
        () => openSheet<void>(
          context,
          Sheet(s.title, [
            for (final voice in said)
              Speech(voice['body'], name: '${voice['manager']} · ${v.nameOf(voice['team'])}', shirt: v.shirtOf(voice['team']), dark: true),
          ]),
        ),
      ),
    if (s.id == 'council:arrival') button('Open press room', () => DefaultTabController.of(context).animateTo(2)),
  ];
}

/// "Round 8, 11:45 PM" of today, and "Round 7, yesterday".
String _whenOf(BuildContext context, BuzzView v, Story s) {
  final at = s.at, day = at == null ? null : dayMid(context, at);
  final time = day == 'today' ? timeText(context, at!) : day;
  return [occasionOf(v.cup, s), ?time].map((part) => part.replaceAll(' ', '\u00a0')).join(', ');
}

/// What stood out, to hang below a shirt: a price, what a player did, or the results in a row.
Widget? signOf(BuildContext context, Story s) {
  final row = '${s.facts['row'] ?? ''}', many = (int.tryParse(row) ?? 0).clamp(0, 8);
  final results = switch (s.kind) {
    'streak' => List.filled(many, 'W'),
    'fall' => List.filled(many, 'L'),
    'redemption' when many > 0 => [...List.filled(many, 'L'), 'W'],
    _ => const <String>[],
  };
  if (results.isNotEmpty) {
    return DecoratedBox(
      decoration: const BoxDecoration(color: Shade.dark, borderRadius: BorderRadius.all(Radius.circular(99))),
      child: Padding(padding: const EdgeInsets.all(6), child: LastResults(results)),
    );
  }
  final text = s.price != null ? shortMoney(s.price!) : [s.runs, s.wickets].where((t) => t.isNotEmpty).join(' and ');
  if (text.isEmpty) return null;
  final player = context.session.players[s.player];
  return DecoratedBox(
    decoration: const BoxDecoration(color: Shade.dark, borderRadius: BorderRadius.all(Radius.circular(99))),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (player != null) Padding(padding: const EdgeInsets.only(left: 9), child: RoleMark(player, size: 18)),
        Sign(text),
      ],
    ),
  );
}

class _Lead extends StatelessWidget {
  const _Lead(this.v, this.story);
  final BuzzView v;
  final Story story;

  @override
  Widget build(BuildContext context) {
    final s = story, f = fixtureOf(v.cup, s.fixture), scores = s.scores;
    final teams = <int>{?s.buyer, ...s.teams};
    final other = f == null || s.player == null ? null : (teams.contains(f.home) ? f.away : f.home);
    final shirts = v.shirtsOf([...teams, ?other].take(2));
    return StageCard(
      shirts,
      f != null && !f.day,
      [
        _headline(s.title),
        _said(s.body),
        ..._voices(context, v, s, dark: true),
        const SizedBox(height: 8),
        Text(_whenOf(context, v, s), style: seaText),
      ],
      signs: scores.length == shirts.length ? [for (final score in scores) Sign(score)] : [signOf(context, s)],
      onTap: _wayOf(context, v, s),
    );
  }
}

/// One of the stories after the first, with the jersey it is about on its line.
class _StoryCard extends StatelessWidget {
  const _StoryCard(this.v, this.story);
  final BuzzView v;
  final Story story;

  @override
  Widget build(BuildContext context) {
    final s = story, large = largeText(context);
    final words = Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(s.title, style: big(20, color: Shade.dark)),
          const SizedBox(height: 4),
          Text(s.body, style: sandText.copyWith(fontSize: 15)),
          ..._voices(context, v, s),
          const SizedBox(height: 4),
          Text(_whenOf(context, v, s), style: sandText.copyWith(fontSize: 13)),
        ],
      ),
    );
    final picture = _Dusk(v.cup.team(s.buyer ?? s.teams.firstOrNull), signOf(context, s));
    return Press(
      onTap: _wayOf(context, v, s),
      color: SandCard.ground.color!,
      radius: 18,
      child: large
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [picture, words])
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: _Dusk.wide, child: picture),
                  Expanded(child: words),
                ],
              ),
            ),
    );
  }
}

/// A jersey on its line before the evening sun, with a [sign] over its hem.
class _Dusk extends StatelessWidget {
  const _Dusk(this.team, this.sign);
  final Team? team;
  final Widget? sign;

  static const wide = 138.0;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: evening),
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 136),
      child: Stack(
        alignment: Alignment.center,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(color: Shade.sun, shape: BoxShape.circle),
            child: SizedBox.square(dimension: 86),
          ),
          if (team == null)
            const Disc(Icon(Icons.groups))
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: HungShirt(team!, wide, rope: Shade.cream, shade: const Color(0x592f2531)),
            ),
          if (sign != null)
            Positioned(
              left: 4,
              right: 4,
              bottom: 8,
              child: FittedBox(fit: BoxFit.scaleDown, child: sign),
            ),
        ],
      ),
    ),
  );
}

// ---------- Lists of headlines ----------

class _Headlines extends StatelessWidget {
  const _Headlines(this.v, this.stories, this.title);
  final BuzzView v;
  final List<Story> stories;
  final String title;

  static const _all = 'All stories';

  @override
  Widget build(BuildContext context) {
    final types = {for (final s in stories) s.type}, kept = v.kept('$title filter', _all), limit = v.kept('$title limit', _few);
    final type = types.contains(kept) ? kept : _all;
    final groups = inGroups(type == _all ? stories : [...stories.where((s) => s.type == type)]);
    final alike = groups.length == 1 && groups.first.length > 1 ? _table(context, v, groups.first) : null, named = types.length == 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (alike == null || !named) SandHead(title),
        if (types.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Pick<String>(
              type,
              {
                for (final t in [_all, ...types]) t: t,
              },
              (t) {
                v
                  ..keep('$title filter', t)
                  ..keep('$title limit', _few);
              },
            ),
          ),
        if (alike case (final columns, final rows, final more)?) ...[
          FigureTable(named ? title : '', columns, rows, above: named ? 20 : 0),
          ?more,
        ] else
          SandCard([for (final (i, g) in groups.take(limit).indexed) _row(context, g, last: i == groups.length - 1 || i == limit - 1)]),
        if (groups.length > limit) _more(context, 'Show more', () => v.keep('$title limit', limit + _next)),
      ],
    );
  }

  Widget _row(BuildContext context, List<Story> group, {required bool last}) {
    final s = group.first;
    if (group.length == 1) {
      return SandRow(
        s.title,
        about: s.body,
        more: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_whenOf(context, v, s), style: sandText.copyWith(fontSize: 13)),
            ..._voices(context, v, s),
          ],
        ),
        lead: _shirt(v, s.teams.firstOrNull, 45),
        onTap: _wayOf(context, v, s),
        last: last,
      );
    }
    return AlikeStories(
      group,
      _table(context, v, group),
      name: '$title ${s.kind} ${s.at?.day}',
      lead: _shirt(v, s.buyer ?? s.teams.firstOrNull, 45),
      last: last,
    );
  }
}

String _playerOf(BuildContext context, Story s) => s.facts['name'] ?? context.session.players[s.player]?.name ?? s.title;

/// Stories that say the same of others: the columns and rows of their figures, and what brings the rest of them.
typedef StoryTable = (Columns, List<Widget> rows, Widget? more);

/// Many stories that say the same of others, as one that opens to their [table].
class AlikeStories extends StatelessWidget {
  const AlikeStories(this.stories, this.table, {super.key, required this.name, required this.lead, this.last = false});
  final List<Story> stories;
  final StoryTable table;
  final String name;
  final Widget lead;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final names = {for (final s in stories) _playerOf(context, s)}.toList(), more = names.length - 3;
    final (columns, rows, rest) = table;
    // Its words begin where those of a SandRow do.
    return ListTileTheme.merge(
      horizontalTitleGap: 12,
      child: SandMore(
        stories.first.kind == 'auction' ? count(stories.length, 'bidding war') : '${count(stories.length, 'performance')} to remember',
        // The row stands in a card already, so its figures get no second one.
        [
          FigureHead('', columns, above: 0, inset: 0),
          for (final (i, row) in rows.indexed) LastRow(i == rows.length - 1, child: row),
          ?rest,
        ],
        name: name,
        about: '${names.take(3).join(', ')}${more > 0 ? ' and $more more' : ''}',
        lead: lead,
        last: last,
      ),
    );
  }
}

const Columns _bidding = [('Bids', 34), ('Price', 78)], _playing = [('Runs', 60), ('Wickets', 66)];

StoryTable storyTable(
  BuildContext context,
  List<Story> stories, {
  required Widget Function(int? team) shirt,
  required String Function(int? team) team,
  required VoidCallback? Function(Story s) way,
  Widget? more,
}) {
  final bidding = stories.first.kind == 'auction', columns = bidding ? _bidding : _playing;
  final rows = [
    for (final s in stories)
      FigureRow(
        _playerOf(context, s),
        columns,
        bidding ? ['${s.facts['bids'] ?? ''}', s.price == null ? '' : shortMoney(s.price!)] : [s.runs, s.wickets],
        main: bidding ? 1 : null,
        lead: shirt(s.buyer ?? s.teams.firstOrNull),
        mark: switch (context.session.players[s.player]) {
          final p? => RoleMark(p, size: 16, color: Shade.dark),
          null => null,
        },
        about: team(s.buyer ?? s.teams.firstOrNull),
        onTap: way(s),
      ),
  ];
  return (columns, rows, more);
}

StoryTable _table(BuildContext context, BuzzView v, List<Story> group) {
  final key = 'rows ${group.first.kind} ${group.last.id}', shown = v.kept(key, _few);
  return storyTable(
    context,
    [...group.take(shown)],
    shirt: (id) => _shirt(v, id, 40),
    team: v.nameOf,
    way: (s) => _wayOf(context, v, s),
    more: group.length > shown ? _more(context, 'Show all ${group.length}', () => v.keep(key, group.length)) : null,
  );
}

// ---------- Voices ----------

String _to(BuzzView v, int? team) => team == null ? '' : ', to ${team == v.own ? 'you' : v.nameOf(team)}';

/// A statement of a manager, with what the reader may do about it.
class _Said extends StatelessWidget {
  const _Said(this.v, this.post);
  final BuzzView v;
  final Json post;

  @override
  Widget build(BuildContext context) {
    final p = post, press = p['kind'] == 'press', at = DateTime.tryParse(p['at'] ?? '')?.toLocal();
    final day = at == null ? '' : ', ${dayMid(context, at)}';
    return _spaced(
      Speech(
        p['body'],
        asked: p['prompt'],
        name: v.nameOf(p['team']),
        about: '${p['author']}${press ? '' : _to(v, p['target'])}$day',
        shirt: v.shirtOf(p['team']),
        own: p['team'] == v.own,
        buttons: [
          if (v.canSpeak && !press && p['target'] == v.own)
            FilledButton(
              onPressed: () => speak(context, v, to: p['team'], post: p),
              child: const Text('Respond'),
            ),
          if (v.j['canModerate']) FilledButton(style: secondOnSand, onPressed: () => _hide(context), child: const Text('Hide')),
        ],
      ),
    );
  }

  Future<void> _hide(BuildContext context) async {
    final sure = await confirm(
      context,
      title: 'Hide this statement?',
      body: 'Nobody sees it in the Buzz any more. This cannot be undone.',
      yes: 'Hide statement',
      danger: true,
    );
    if (sure && context.mounted) await attempt(context, () => v.write('DELETE', 'posts/${post['id']}'));
  }
}

/// What a computer manager said after a match.
class _Quoted extends StatelessWidget {
  const _Quoted(this.v, this.quote);
  final BuzzView v;
  final Json quote;

  @override
  Widget build(BuildContext context) {
    final q = quote;
    final String? manager = q['manager'];
    final named = manager != null && !manager.startsWith('Computer'), immortal = v.cup.immortal;
    final to = _to(v, q['target']);
    return _spaced(
      Speech(
        q['body'],
        name: immortal && named ? '$manager · ${v.nameOf(q['team'])}' : v.nameOf(q['team']),
        about: immortal ? to.replaceFirst(', to', 'To') : '${named ? '$manager, computer' : 'Computer'}$to',
        shirt: v.shirtOf(q['team']),
        buttons: [
          if (v.canSpeak && q['target'] == v.own)
            FilledButton(
              onPressed: () => speak(context, v, to: q['team'], quote: q),
              child: const Text('Respond'),
            ),
        ],
      ),
    );
  }
}

// ---------- Rivalries ----------

List<Widget> _rivalries(BuildContext context, BuzzView v) {
  final all = [...v.list('rivalries').where((r) => r['intensity'] > 0)];
  bool has(Json r, int? team) => (r['teams'] as List).contains(team);
  // Yours first, then the hottest: the list comes in that order.
  final lead = all.where((r) => has(r, v.own)).firstOrNull ?? all.firstOrNull;
  final teams = [
    ...v.cup.teams.where((t) => t.id == v.own),
    ...v.cup.teams.where((t) => t.id != v.own),
  ].where((t) => all.any((r) => has(r, t.id))).toList();
  final asked = v.kept('rivals of', lead == null ? 0 : (has(lead, v.own) ? v.own! : (lead['teams'] as List).first as int));
  final of = teams.any((t) => t.id == asked) ? asked : teams.firstOrNull?.id;
  final rivals = [...all.where((r) => has(r, of))]..sort((a, b) => (b['intensity'] as int).compareTo(a['intensity']));
  final want = v.kept<bool?>('banter', null);
  Future<void> turn(bool on) async {
    v.keep('banter', on);
    await attempt(context, () => v.write('PUT', 'mute', {'muted': !on}));
    v.keep('banter', null);
  }

  return [
    SandCard([
      SandSwitch(
        'Rivalries and banter',
        want ?? !v.muted,
        want != null ? null : turn,
        about: 'Rivals, and what managers and fans say',
        last: true,
      ),
    ]),
    if (v.muted)
      Nothing(
        'Rivalries are off',
        'You see no rivalries, and nothing of what managers and fans say.',
        broken: true,
        button: 'Turn them on',
        go: want != null ? null : () => turn(true),
        second: ('Read the newsroom', () => DefaultTabController.of(context).animateTo(0)),
      )
    else if (lead == null)
      const Nothing('No rivals yet', 'Rivalries begin when two managers bid for the same player, and grow with every match.')
    else ...[
      apart(_duel(context, v, lead, named: true)),
      SandPart('All rivalries', [
        ShirtChoice(teams, of!, (id) => v.keep('rivals of', id)),
        const SizedBox(height: 4),
        for (final r in rivals)
          if ((r['teams'] as List).firstWhere((t) => t != of) case final int other)
            SandRow(
              v.nameOf(other),
              about: r['status'],
              lead: _shirt(v, other, 45),
              end: Warmth(r['intensity']),
              onTap: () => openSheet<void>(context, Sheet('${v.nameOf(of)} and ${v.nameOf(other)}', [_duel(context, v, r)])),
              last: r == rivals.last,
            ),
      ]),
    ],
  ];
}

/// How strong a rivalry is, up to 100, on a ground that gets hotter with it.
class Warmth extends StatelessWidget {
  const Warmth(this.value, {super.key});
  final int value;

  static const _grounds = [Color(0xffead9b4), Color(0xfff0b27a), Color(0xffdb7a4a), Color(0xffa8322f), Color(0xff6b1530)];

  @override
  Widget build(BuildContext context) {
    // The limits at which the server gives a rivalry its next name.
    final heat = ((value - 1) ~/ 20).clamp(0, 4);
    return DecoratedBox(
      decoration: BoxDecoration(color: _grounds[heat], borderRadius: const BorderRadius.all(Radius.circular(10))),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: SizedBox(
          width: MediaQuery.textScalerOf(context).scale(44),
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            semanticsLabel: '$value of 100',
            style: big(20, color: heat < 3 ? Shade.dark : Shade.cream),
          ),
        ),
      ),
    );
  }
}

/// Two rivals, how strong it is between them, and what made it so. Where the page tells their names already, it is not [named].
Widget _duel(BuildContext context, BuzzView v, Json r, {bool named = false}) {
  final teams = (r['teams'] as List).cast<int>(), wins = r['wins'] as List, met = r['ties'] > 0 || wins.any((n) => n > 0);
  final events = (r['events'] as List).cast<Json>(), bids = [...events.where((e) => '${e['id']}'.startsWith('auction:'))];
  final others = [...events.reversed.where((e) => !bids.contains(e))];
  final next = v.list('previews').where((p) => teams.every((p['teams'] as List).contains)).firstOrNull;
  final ahead = fixtureOf(v.cup, next?['fixture']);
  String told(Fixture? f, DateTime? at) =>
      [if (f != null) stageText(f), if (at != null) f == null ? when(context, at) : whenMid(context, at)].join(', ');
  return StageCard(
    v.shirtsOf(teams),
    ahead != null && !ahead.day,
    [
      if (named) ...[_headline(teams.map(v.nameOf).join(' and ')), const SizedBox(height: 10)],
      Heat(r['status'], r['intensity']),
      const SizedBox(height: 6),
      if (ahead != null) Happening('They meet again', told(ahead, ahead.startsAt), onTap: () => openFixture(context, v.room, ahead)),
      for (final e in others)
        if (fixtureOf(v.cup, int.tryParse('${e['id']}'.split(':').first)) case final f)
          Happening(
            e['label'],
            told(f, DateTime.tryParse(e['at'] ?? '')?.toLocal()),
            points: e['points'],
            onTap: f == null ? null : () => openFixture(context, v.room, f),
          ),
      if (bids.isNotEmpty)
        Happening(
          count(bids.length, 'bidding duel'),
          bothBid(_duels(context, r)),
          points: bids.fold<int>(0, (n, e) => n + (e['points'] as int)),
        ),
    ],
    bare: !named,
    signs: met && v.shirtsOf(teams).length == 2 ? [for (final n in wins) Sign(count(n, 'win'))] : const [],
  );
}

/// How strong a rivalry is, as a bar.
class Heat extends StatelessWidget {
  const Heat(this.label, this.value, {super.key});
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      if (largeText(context)) ...[
        Text(label, style: bold.copyWith(fontSize: 16)),
        Text('$value of 100', style: sandText.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ] else
        Row(
          spacing: 12,
          children: [
            Expanded(child: Text(label, style: bold.copyWith(fontSize: 16))),
            Text('$value of 100', style: sandText.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
        ),
      TweenAnimationBuilder(
        tween: Tween(begin: Motion.still ? value / 100 : 0.0, end: value / 100),
        duration: Motion.long,
        curve: Curves.easeOutCubic,
        builder: (_, share, _) => LinearProgressIndicator(value: share, semanticsLabel: label),
      ),
    ],
  );
}

/// Something that made a rivalry stronger, on the sand or on the dark.
class Happening extends StatelessWidget {
  const Happening(this.title, this.about, {super.key, this.points, this.onTap});
  final String title, about;
  final int? points;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          spacing: 12,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: bold.copyWith(fontSize: 16, color: colours.onSurface)),
                  if (about.isNotEmpty) Text(about, style: sandText.copyWith(color: colours.onSurfaceVariant)),
                ],
              ),
            ),
            if (points != null) Text('+$points', style: big(20, color: colours.onSurface)),
            if (onTap != null) Icon(Icons.chevron_right, color: colours.onSurfaceVariant) else const SizedBox(width: 24),
          ],
        ),
      ),
    );
    if (onTap == null) return MergeSemantics(child: row);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Give(GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: row)),
      ),
    );
  }
}

// ---------- The press room ----------

List<Widget> _press(BuildContext context, BuzzView v) {
  final conferences = v.list('conferences'), held = v.kept('conferences', 3), said = v.kept('statements', _few);
  final statements = [
    for (final p in v.posts)
      if (p['kind'] != 'press') _Said(v, p),
    if (!v.muted)
      for (final q in saidOnce(v.list('computerQuotes'))) _Quoted(v, q),
  ];
  String round(Json c) => switch (fixtureOf(v.cup, c['fixture'])) {
    final f? => stageText(f),
    null => '',
  };
  final open = [
    for (final c in conferences)
      for (final Json q in c['questions'])
        if (q['answer'] == null) (c, q),
  ].firstOrNull;
  if (conferences.isEmpty && statements.isEmpty && !v.canSpeak) {
    return [
      Nothing(
        v.canPost ? 'The press room opens after your first match' : 'The press asks the managers after their matches',
        v.canPost
            ? 'Then the press asks what the managers make of the result, and the whole cup reads the answers.'
            : 'It asks what they make of the result, and what they answer is among the statements.',
      ),
    ];
  }
  return [
    if (open case (final c, final q))
      StageCard(v.shirtsOf([v.own, c['rival']]), !(fixtureOf(v.cup, c['fixture'])?.day ?? true), [
        _headline(q['prompt']),
        _said(
          ofCampaign(q)
              ? 'Optional statement · ${c['title']}'
              : 'The press asks about your match with ${[v.nameOf(c['rival']), if (round(c).isNotEmpty) round(c)].join(', ')}.',
        ),
        const SizedBox(height: 14),
        Give(FilledButton(onPressed: () => answer(context, v, c, q), child: const Text('Answer'))),
      ])
    else if (conferences.isEmpty)
      StageCard(v.shirtsOf([v.own ?? v.cup.teams.firstOrNull?.id]), false, [
        _headline(v.canPost ? 'The press room opens after your first match' : 'The press waits for the first match'),
        _said('Then the press asks what the managers make of the result, and the whole cup reads the answers.'),
      ]),
    if (conferences.isNotEmpty)
      SandPart('Press conferences', [
        for (final (i, c) in conferences.take(held).indexed) ...[
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 2 : 16, bottom: 2),
            child: Row(
              spacing: 12,
              children: [
                _shirt(v, c['rival'], 40),
                Expanded(
                  child: Text(
                    (c['questions'] as List).cast<Json>().any(ofCampaign) ? c['title'] : 'After the match with ${v.nameOf(c['rival'])}',
                    style: big(18, color: Shade.dark),
                  ),
                ),
                Text(round(c), style: sandText),
              ],
            ),
          ),
          for (final Json q in c['questions'])
            SandRow(
              q['prompt'],
              about: q['answer']?['body'],
              end: q['answer'] == null ? const Sign('Answer') : null,
              arrow: false,
              onTap: q['answer'] == null ? () => answer(context, v, c, q) : null,
              last: q == (c['questions'] as List).last,
            ),
        ],
      ]),
    if (conferences.length > held)
      _more(context, 'Show all ${conferences.length} conferences', () => v.keep('conferences', conferences.length)),
    if (statements.isNotEmpty || v.canSpeak)
      SandPart('Statements', [if (statements.isEmpty) _silence(v), ...statements.take(said), if (v.canSpeak) _speakUp(context, v)]),
    if (statements.length > said) _more(context, 'Show more', () => v.keep('statements', said + _next)),
  ];
}

// ---------- Legacy ----------

/// From this weight on the server counts a story among the moments of a cup.
const _lasting = 70;

const Columns _record = [('Played', 50), ('Won', 40), ('Titles', 46)];

List<Widget> _legacy(BuildContext context, BuzzView v) {
  final Json? legacy = v.j['legacy'];
  final ids = {for (final Json m in (legacy?['moments'] as List?) ?? const []) m['id']};
  // Told from the end of the cup back to its start.
  final moments = [...v.stories.where((s) => s.post == null && (legacy == null ? s.importance >= _lasting : ids.contains(s.id)))];
  final known = [...v.list('reputations').where((r) => r['played'] > 0 || r['titles'] > 0)];
  final finish = v.stories.where((s) => s.id == 'crown:finish').firstOrNull;
  if (legacy == null && finish == null && moments.isEmpty && known.isEmpty) {
    return const [Nothing('Nothing written yet', 'Great victories, records and titles are kept here as they happen.', trophy: true)];
  }
  return [
    if (legacy != null || finish != null)
      StageCard(
        v.shirtsOf([v.cup.champion]),
        false,
        [
          Text(finish?.title ?? legacy!['title'], style: big(28, color: Shade.gold)),
          if (finish != null) _said(finish.body),
          if (legacy != null) _said(legacy['body']),
        ],
        signs: const [Sign('Champions', gold: true)],
      ),
    if (finish != null) ?_archive(v),
    if (known.isNotEmpty)
      FigureTable('Manager reputation', _record, [
        for (final r in known)
          CustomPaint(
            foregroundPainter: r == known.last ? null : const SandRule(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FigureRow(
                  r['label'],
                  _record,
                  ['${r['played']}', '${r['won']}', '${r['titles']}'],
                  lead: _shirt(v, r['team'], 45),
                  about: v.nameOf(r['team']),
                  last: true,
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(r['reason'], style: sandText),
                ),
              ],
            ),
          ),
      ]),
    if (moments.isNotEmpty) _Headlines(v, moments, 'Great moments'),
  ];
}

/// The chapters of a campaign that is over, from its first day on.
Widget? _archive(BuzzView v) {
  Story? told(bool Function(String id) of) => v.stories.where((s) => of(s.id)).firstOrNull;
  final answer = v.posts.where((p) => p['question'] == 'arrival').firstOrNull;
  // The stories come with the latest first.
  final first = v.stories.where((s) => s.id.startsWith('recruitment:pick:')).lastOrNull;
  final rows = <(String, String)>[
    if (told((id) => id == 'council:arrival') case final s?) (s.title, s.body),
    if (answer != null) ('The challenger answers', answer['body']),
    if (told((id) => id.startsWith('recruitment:sale:')) ?? first case final s?) (s.title, s.body),
    if (told((id) => id == 'recruitment:review') case final s?) (s.title, s.body),
    if (told((id) => id.startsWith('crown:giant:')) case final s?) (s.title, s.body),
    if (told((id) => id == 'crown:prediction') case final s?) (s.title, s.body),
  ];
  if (rows.isEmpty) return null;
  final String? region = v.j['campaign']?['region'];
  return SandPart('Campaign archive', aside: region == null ? null : Text(region), [
    for (final (i, (title, body)) in rows.indexed) SandRow(title, about: body, last: i == rows.length - 1),
  ]);
}
