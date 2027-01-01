/// Leaderboards, records, awards and champions: of the whole game from the menu, of one cup, and of a season.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'cup.dart';
import 'fixtures.dart';
import 'models.dart';
import 'motion.dart';
import 'players.dart';
import 'room.dart';
import 'scene.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

class StatisticsPage extends StatelessWidget {
  const StatisticsPage({super.key});

  @override
  Widget build(BuildContext context) =>
      _Statistics('/v1/statistics', eleven: 'Best eleven', over: true, playoffs: true, more: const {'Titles': _Champions()});
}

class CupStatistics extends StatelessWidget {
  const CupStatistics(this.room, {super.key, this.all = false});
  final Room room;

  /// Opens over all seasons of the cup.
  final bool all;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([room, room.news]),
    builder: (_, _) => _Statistics(
      '/v1/cups/${room.id}/statistics',
      version: room.news.value,
      cup: room.cup,
      all: all,
      eleven: room.cup.seasons.length > 1 ? 'Team of the season' : 'Team of the tournament',
      over: room.cup.status == 'finished',
      playoffs: room.cup.fixtures.any((f) => stages.containsKey(f.stage)),
    ),
  );
}

/// Those of a [season] as `/v1/season` tells of it, over all its groups.
class SeasonStatistics extends StatelessWidget {
  const SeasonStatistics(this.season, {super.key});
  final Json season;

  @override
  Widget build(BuildContext context) => _Statistics(
    '/v1/seasons/${season['id']}/statistics',
    title: 'Season ${season['number']} statistics',
    eleven: 'Team of the season',
    over: season['status'] == 'done',
    playoffs: season['playoffs'] != null,
  );
}

/// An answer of the server with the names of the players and the teams in it.
class _Sent {
  _Sent(BuildContext context, this.answer) : _players = SessionScope.of(context).players {
    for (final t in list('teams')) {
      _teams[t['id']] = t;
    }
    for (final p in list('inventedPlayers')) {
      _invented[p['id']] = p['name'];
    }
  }
  final Json answer;
  final Map<String, Player> _players;
  final _teams = <dynamic, Json>{};
  final _invented = <String, String>{};

  List<Json> list(String key) => (answer[key] as List? ?? const []).cast();
  String name(String id) => _players[id]?.name ?? _invented[id] ?? '';
  String team(int? id) => _teams[id]?['name'] ?? '';
  String jersey(int? id) => _teams[id]?['jersey'] ?? '';
  String? emblem(int? id) => _teams[id]?['emblem'];
  Widget shirt(int? id) => Shirt(jersey(id), emblem(id), size: 40);

  VoidCallback? open(BuildContext context, String id) => switch (_players[id]) {
    null => null,
    final player => () => showPlayer(context, player),
  };

  /// Where a long six was hit.
  String? six(Json entry) => switch (entry['six']) {
    final Json s => 'Against ${team(s['rival'])}, round ${s['round']}, over ${s['over']}.${s['ball']}, bowled by ${name(s['bowler'])}',
    _ => null,
  };
}

class _Champions extends StatelessWidget {
  const _Champions();

  @override
  Widget build(BuildContext context) => Fetch(
    '/v1/records',
    loading: Podium.loading(context, 'Loading champions', Pale.list),
    around: (blank) => Beach(child: blank),
    (context, answer, again) {
      final champions = (answer['champions'] as List).cast<Json>(), managers = (answer['managers'] as List).cast<Json>();
      if (champions.isEmpty && managers.isEmpty) {
        return SandList('champions', refresh: again, const [Nothing('No champions yet', null, trophy: true)]);
      }
      final rocks = champions.isNotEmpty && !largeText(context), title = champions.length > 1 ? 'Latest champions' : 'Champions';
      String by(Json c) => c['manager'] == null ? 'Computer team' : 'Managed by ${c['manager']}';
      void go(Json c) => open<void>(context, CupPage(CupLink(c['cup']))).ignore();
      final parts = [
        // The first three have all there is to say about them on the rocks.
        if (rocks ? champions.length > 3 : champions.isNotEmpty) ...[
          SandHead(rocks ? 'Champions' : title),
          RowCard([
            for (final c in champions)
              SandRow(
                c['team'],
                about: 'Won ${c['name']}\n${by(c)}',
                lead: Shirt(c['jersey'], c['emblem'], size: 40),
                last: c == champions.last,
                onTap: () => go(c),
              ),
          ]),
        ],
        if (managers.isNotEmpty)
          FigureTable('Best managers', _managed, [
            for (final m in managers)
              FigureRow(
                m['name'],
                _managed,
                [
                  for (final key in const ['cups', 'finals', 'fairPlayAwards', 'played', 'won', 'titles']) '${m[key] ?? ''}',
                ],
                main: _managed.length - 1,
                about: '',
                own: m['id'] == context.session.user?.id,
              ),
          ]),
      ];
      return Coast(
        'champions',
        refresh: again,
        high: rocks ? 12 + Podium.high(context) : double.infinity,
        scene: (context, room) => rocks
            ? Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Podium('champions', title: title, [
                  for (final (i, c) in champions.take(3).indexed)
                    Best(
                      rank: i + 1,
                      shirt: (size) => Shirt(c['jersey'], c['emblem'], size: size),
                      name: c['team'],
                      about: [
                        c['name'],
                        by(c),
                        if (champions.length == 1)
                          if (c['slogan'] case final String slogan when slogan.isNotEmpty) '“$slogan”',
                      ].join('\n'),
                      label: '${c['team']} won ${c['name']}, ${by(c).toLowerCase()}',
                      onTap: () => go(c),
                    ),
                ], room.width),
              )
            : const SizedBox(height: 18),
        sand: parts,
      );
    },
  );

  static const Columns _managed = [('Cups', 44), ('Finals', 50), ('Fair play', 62), ('Matches', 61), ('Won', 42), ('Titles', 48)];
}

class _Statistics extends StatefulWidget {
  const _Statistics(
    this.path, {
    this.title = 'Statistics',
    this.version = 0,
    required this.eleven,
    required this.over,
    required this.playoffs,
    this.cup,
    this.all = false,
    this.more = const {},
  });
  final String path, title;
  final bool all;
  final int version;

  /// What its best eleven is called.
  final String eleven;

  /// Nothing more is played, and there have been [playoffs].
  final bool over, playoffs;

  /// Null for the whole game and for a season.
  final Cup? cup;

  /// Sections that only the whole game has.
  final Map<String, Widget> more;

  @override
  State<_Statistics> createState() => _StatisticsState();
}

class _StatisticsState extends State<_Statistics> {
  String _stage = '';
  late bool _all = widget.all;

  bool get _several => (widget.cup?.seasons.length ?? 0) > 1;

  /// What the server is asked for.
  String get _query {
    final asked = [if (_all) 'seasons=all', if (_stage.isNotEmpty) 'stage=$_stage'];
    return asked.isEmpty ? '' : '?${asked.join('&')}';
  }

  static const _groups = {'Batting': 'Batting', 'Bowling': 'Bowling', 'Fielding': 'Fielding', 'Most valuable': 'All-round'};
  static const _top = 'Top';
  static final _signs = <String, Widget>{
    _top: const Icon(Icons.emoji_events_outlined),
    'Batting': Art(RoleDisc.icons[0], size: 20),
    'Bowling': Art(RoleDisc.icons[3], size: 20),
    'Fielding': const Icon(Icons.stadium_outlined),
    'All-round': Art(RoleDisc.icons[2], size: 20),
    'Records': const Icon(Icons.star_outline),
    'Titles': const Icon(Icons.workspace_premium_outlined),
  };

  /// The sections are there from the start, and what is on its way comes into them.
  Widget _page(Widget Function(String? group) part) {
    final parts = {
      if (widget.cup != null) _top: part(_top),
      for (final MapEntry(key: group, value: name) in _groups.entries) name: part(group),
      'Records': part(null),
      ...widget.more,
    };
    return ScenePage.parts(parts, title: widget.title, signs: [for (final name in parts.keys) _signs[name]!]);
  }

  /// Which matches count, at the same place in every section and also while they are on their way.
  Widget? get _pick {
    final picks = [
      if (_several)
        Pick(_all, {false: 'Season ${widget.cup!.number}', true: 'All seasons'}, (all) {
          setState(() => _all = all);
        }),
      if (widget.playoffs || _all)
        Pick(_stage, const {'': 'All matches', 'league': 'League', 'playoffs': 'Playoffs'}, (s) {
          setState(() => _stage = s);
        }),
    ];
    final wide = largeText(context) ? 340.0 : 200.0;
    return picks.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: wide * picks.length),
                child: Row(spacing: 10, children: [for (final p in picks) Expanded(child: p)]),
              ),
            ),
          );
  }

  @override
  Widget build(BuildContext context) => Fetch(
    '${widget.path}$_query',
    version: widget.version,
    loading: Podium.loading(context, 'Loading statistics', Pale.table),
    around: (blank) => _page((group) => group == null && blank is Loading ? _Records.loading(widget, _pick) : _calm(_pick, blank)),
    (context, answer, again) {
      final sent = _Sent(context, answer);
      return _page((group) {
        if (group == _top) {
          return sent.answer['matches'] == 0 ? _calm(_pick, _nothing(again)) : _TopPerformers(sent, pick: _pick, again: again);
        }
        if (group == null) return _Records(widget, _query, sent, all: _all, pick: _pick, again: again);
        final own = [
          for (final b in sent.list('boards'))
            if (b['group'] == group && (b['entries'] as List).isNotEmpty) b,
        ];
        return own.isEmpty
            ? _calm(_pick, _nothing(again))
            : _Boards('${widget.path} $group', '${widget.path}$_query', own, sent, pick: _pick, again: again);
      });
    },
  );
}

class _TopPerformers extends StatelessWidget {
  const _TopPerformers(this.sent, {required this.pick, required this.again});
  final _Sent sent;
  final Widget? pick;
  final Future<void> Function() again;

  static const awards = [
    ('runs', 'Orange Cap', 'Runs'),
    ('wickets', 'Purple Cap', 'Wickets'),
    ('oneMatch', 'Most Valuable Player', 'Points in one match'),
    ('emerging', 'Emerging player', 'Points'),
    ('fieldCatches', 'Outfield catches', 'Catches'),
    ('high', 'Highest score', 'Runs'),
    ('figures', 'Best bowling', 'Figures'),
  ];

  @override
  Widget build(BuildContext context) {
    final boards = {for (final board in sent.list('boards')) board['id']: (board['entries'] as List).cast<Json>()};
    return Beach(
      above: pick,
      refresh: again,
      child: LayoutBuilder(
        builder: (context, size) => GridView.builder(
          key: const PageStorageKey('Top performers'),
          padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: largeText(context) || size.maxWidth < 350 ? 1 : (size.maxWidth ~/ 165).clamp(2, 4),
            mainAxisExtent: largeText(context) ? 306 : 195,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
          ),
          itemCount: awards.length,
          itemBuilder: (context, i) {
            final (id, title, metric) = awards[i];
            final leader = boards[id]?.firstOrNull;
            final accent = switch (id) {
              'runs' => const Color(0xffffad6a),
              'wickets' => const Color(0xffd6b3ff),
              _ => Shade.gold,
            };
            return Material(
              color: Shade.box,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: leader == null ? null : sent.open(context, leader['player']),
                child: Padding(
                  padding: const EdgeInsets.all(11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Whole(title, lines: 2, style: bold.copyWith(color: accent)),
                      if (leader == null)
                        const Expanded(
                          child: Center(child: Text('No qualifier yet', style: seaText)),
                        )
                      else ...[
                        const SizedBox(height: 3),
                        sent.shirt(leader['team']),
                        Whole(sent.name(leader['player']), lines: 2, style: bold.copyWith(color: Shade.cream)),
                        Whole(sent.team(leader['team']), lines: 1, style: seaText),
                        const Spacer(),
                        Whole('${leader['text']}  $metric', lines: 2, style: bold.copyWith(color: Shade.cream)),
                        Whole('${leader['matches']} matches', lines: 1, style: seaText),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A section without tables: [pick] where it also stands above them, and [body] on the sand.
Widget _calm(Widget? pick, Widget body) => Beach(above: pick, child: body);

Widget _nothing(Future<void> Function() again) =>
    Pull(again, child: const EmptyList(Nothing('No figures yet', 'They start with the first match that is played.')));

// ---------- Tables ----------

const _figure = ('Figure', 92.0), _everyone = 'Points of every player';

/// As wide as its name, and at least as three digits.
(String, double) _column(String name) => (name, max(48, 12 + name.length * 7.0));

String _capital(String word) => word[0].toUpperCase() + word.substring(1);

/// What a board counts, from its title: "Most fours" are fours.
String _counted(Json board) {
  final String title = board['title'];
  if (title.contains('award')) return 'Awards';
  if (title.startsWith('Longest six')) return 'Length';
  if (board['group'] == 'Most valuable') return 'Points';
  final words = title.replaceAll(RegExp(r'^(Most|Best|Highest|Longest) | \(.*\)$| (by|in|of|a) .*$'), '');
  return _capital(RegExp(r'(strike rate|run outs|\w+)$').stringMatch(words) ?? title);
}

/// The figures behind an entry, which come in words: "417 runs from 268 balls". What is not named there is 0.
Map<String, String> _behind(Json entry) => {
  for (final m in RegExp(r'(\d+) ([a-z]+)').allMatches(entry['support'])) _capital(_many(m[2]!)): m[1]!,
};

String _many(String word) {
  final one = word.replaceFirst(RegExp(r'(?<=ch)es$|s$'), '');
  return one.endsWith('ch') ? '${one}es' : '${one}s';
}

/// The columns of a [board] and its rows, with all that is behind its figures or only the matches.
(Columns, List<Widget>) _entries(BuildContext context, _Sent sent, Json board, Iterable<Json> entries, {bool whole = false}) {
  final behind = [for (final e in entries) whole ? _behind(e) : const <String, String>{}];
  final names = [
    for (final name in {for (final b in behind) ...b.keys})
      // The board counts it itself.
      if (behind.indexed.any((b) => (b.$2[name] ?? '0') != entries.elementAt(b.$1)['text'])) name,
  ];
  final columns = [if (names.length < 3) _column('Matches'), for (final name in names) _column(name), _column(_counted(board))];
  return (
    columns,
    [
      for (final (i, e) in entries.indexed)
        FigureRow(
          sent.name(e['player']),
          columns,
          [if (names.length < 3) '${e['matches']}', for (final name in names) behind[i][name] ?? '0', e['text']],
          main: columns.length - 1,
          about: sent.team(e['team']),
          lines: 2,
          more: switch (sent.six(e)) {
            final six? when whole => Text(six, style: sandText.copyWith(fontSize: 13)),
            _ => null,
          },
          lead: Ranked(e['rank'], sent.shirt(e['team'])),
          onTap: sent.open(context, e['player']),
        ),
    ],
  );
}

/// The place in a list before a [shirt].
class Ranked extends StatelessWidget {
  const Ranked(this.rank, this.shirt, {super.key, this.ink, this.through = false, this.own = false});
  final int rank;
  final Widget shirt;
  final Color? ink;

  /// Goes on from this place, whose number then stands in a disc. [own] is for a row on dark ground.
  final bool through, own;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35), gold = own || Shade.night;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (through) ...[
          Container(
            width: scaler.scale(24),
            height: scaler.scale(24),
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: gold ? Shade.gold : Shade.dark),
            child: Text(
              '$rank',
              textScaler: scaler,
              style: big(15, color: gold ? Shade.dark : Shade.cream),
            ),
          ),
          const SizedBox(width: 4),
        ] else
          ConstrainedBox(
            constraints: BoxConstraints(minWidth: scaler.scale(24)),
            child: Text('$rank', style: big(19, color: ink)),
          ),
        shirt,
      ],
    );
  }
}

/// What each part of the game brought every player.
List<Widget> _points(BuildContext context, _Sent sent, Iterable<Json> players) => [
  for (final p in players)
    PointsRow(sent.name(p['player']), p, shirt: sent.shirt(p['team']), team: sent.team(p['team']), onTap: sent.open(context, p['player'])),
];

/// All that a list shows only the first of.
class _All extends StatelessWidget {
  const _All(this.all, this.open);

  /// How many of what.
  final String all;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Give(FilledButton(style: second, onPressed: open, child: Text('All $all'))),
  );
}

/// The boards of one group: the best three of the first one on rocks, everyone else on the sand.
class _Boards extends StatelessWidget {
  const _Boards(this.name, this.path, this.boards, this.sent, {required this.pick, required this.again});
  final String name, path;
  final List<Json> boards;
  final _Sent sent;
  final Widget? pick;
  final Future<void> Function() again;

  @override
  Widget build(BuildContext context) {
    // Large words have no room on the rocks.
    final rocks = !largeText(context), first = boards.first, players = sent.list('players');
    Best best(Json e) => Best(
      rank: e['rank'],
      shirt: (size) => Shirt(sent.jersey(e['team']), sent.emblem(e['team']), size: size),
      figure: e['text'],
      name: sent.name(e['player']),
      label: [sent.name(e['player']), sent.team(e['team']), e['text'], if (e['support'] != '') e['support']].join(', '),
      onTap: sent.open(context, e['player']),
    );

    return Coast(
      name,
      refresh: again,
      high: rocks ? 12 + Podium.high(context) + (pick == null ? 0 : 56) : double.infinity,
      scene: (context, size) => Column(
        children: [
          ?pick,
          if (rocks)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Podium(
                '$name ${first['id']}',
                [for (final e in (first['entries'] as List).cast<Json>().take(3)) best(e)],
                size.width,
                title: first['title'],
              ),
            )
          else
            const SizedBox(height: 18),
        ],
      ),
      sand: _board(context, first, onRocks: rocks),
      rest: [
        for (final b in boards.skip(1)) ..._board(context, b),
        if (first['group'] == 'Most valuable' && players.isNotEmpty) ...[
          FigureTable(_everyone, PointsRow.columns, _points(context, sent, players.take(5))),
          if (players.length > 5)
            _All(
              count(players.length, 'player'),
              () => open<void>(context, _WholePage(path, _everyone, (c, s) => (null, PointsRow.columns, _points(c, s, s.list('players'))))),
            ),
        ],
      ],
    );
  }

  List<Widget> _board(BuildContext context, Json board, {bool onRocks = false}) {
    final entries = (board['entries'] as List).cast<Json>(), size = board['size'] as int;
    final shown = onRocks ? entries.skip(3).take(4) : entries.take(3);
    final (columns, rows) = _entries(context, sent, board, shown);
    return [
      if (rows.isNotEmpty) FigureTable(onRocks ? '' : board['title'], columns, rows),
      if (onRocks || size > 3) _All(count(size, 'player'), () => open<void>(context, _WholePage.board(path, board))),
    ];
  }
}

/// A table from its first row to its last.
class _WholePage extends StatelessWidget {
  const _WholePage(this.path, this.title, this.rows);

  _WholePage.board(String path, Json board)
    : path = '$path${path.contains('?') ? '&' : '?'}board=${Uri.encodeQueryComponent(board['id'])}',
      title = board['title'],
      rows = ((context, sent) {
        final whole = sent.list('boards').where((b) => b['id'] == board['id']).firstOrNull;
        if (whole == null) return (null, const [], const []);
        final (columns, rows) = _entries(context, sent, whole, (whole['entries'] as List).cast<Json>(), whole: true);
        return (whole['needs'], columns, rows);
      });
  final String path, title;

  /// What it takes to be in the table, its columns, and its rows.
  final (String? needs, Columns, List<Widget>) Function(BuildContext context, _Sent sent) rows;

  @override
  Widget build(BuildContext context) => ScenePage(
    title: title,
    body: Fetch(path, loading: const Loading('Loading the table', [Pale.table]), around: (blank) => Beach(child: blank), (
      context,
      answer,
      again,
    ) {
      final (needs, columns, rows) = this.rows(context, _Sent(context, answer));
      if (rows.isEmpty) return Beach(child: _nothing(again));
      return Beach(
        refresh: again,
        child: PinnedLists(
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
          above: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: needs == null || needs.isEmpty ? null : Text(needs, style: sandText),
          ),
          [(FigureHead('', columns, above: 8), rows.length, (i) => rows[i])],
        ),
      );
    }),
  );
}

const _ofMatch = {
  'playerOfTheMatch': 'Player of the match',
  'batter': 'Best batter',
  'bowler': 'Best bowler',
  'fielder': 'Best fielder',
  'mostPoints': 'Most points',
};

/// The awards of each match, the latest first. A match opens to show them.
List<Widget> _matches(BuildContext context, _Sent sent, Cup cup, {int? most}) {
  final all = sent.list('matchAwards').reversed, shown = most == null ? all.toList() : all.take(most).toList();
  final teams = {for (final p in sent.list('players')) p['player']: p['team'] as int};
  return [
    for (final a in shown)
      if (cup.fixtures.where((f) => f.id == a['fixture']).firstOrNull case final f?)
        SandMore(
          '${cup.team(f.home)?.name ?? ''} and ${cup.team(f.away)?.name ?? ''}',
          [
            for (final MapEntry(:key, value: title) in _ofMatch.entries)
              if (a[key] case final String id when id.isNotEmpty)
                SandRow(
                  sent.name(id),
                  about: title,
                  lead: sent.shirt((a['teams'] as Json?)?[key] ?? teams[id]),
                  onTap: sent.open(context, id),
                  last: key == _ofMatch.keys.lastWhere((k) => a[k] != null && a[k] != ''),
                ),
          ],
          about: stageText(f),
          name: 'awards ${f.id}',
          last: a == shown.last,
        ),
  ];
}

/// The best eleven under the sky, then fair play, the awards and the records.
class _Records extends StatelessWidget {
  const _Records(this.of, this.stage, this.sent, {this.all = false, required this.pick, required this.again});
  final _Statistics of;
  final String stage;
  final _Sent sent;
  final Widget? pick;

  /// Over all seasons of the cup, whose teams are then not those of [of].
  final bool all;
  final Future<void> Function() again;

  static const Columns _fair = [('Matches', 61), ('Incidents', 70), ('Points lost', 78), ('Average', 62)], _won = [('Awards', 56)];
  static const _latest = 5;

  static Widget loading(_Statistics of, Widget? pick) => Coast(
    '${of.path} records',
    refresh: null,
    high: 320,
    scene: (_, _) => Column(
      children: [
        ?pick,
        // On a small phone the eleven fill the page, so the words are on them.
        Late(
          (_, beat) => Stack(
            alignment: Alignment.topCenter,
            children: [
              _Eleven(of.eleven, List.filled(11, ''), null, over: of.over),
              Positioned(top: 184, child: LoadingWords('Loading the records', beat)),
            ],
          ),
        ),
      ],
    ),
    sand: const [
      Loading.part('', [Pale.table]),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final cup = all ? null : of.cup, name = '${of.path} records';
    final fair = sent.list('fairPlay'), own = sent.list('records'), teams = sent.list('teamRecords'), matches = sent.list('matchAwards');
    final awards = <String, List<Json>>{}, won = <int, List<String>>{};
    for (final a in sent.list('awards')) {
      if (a['entry'] case final Json e) {
        (awards[a['title']] ??= []).add(e);
        (won[e['team']] ??= []).add(a['title']);
      }
    }
    for (final r in fair.where((r) => r['rank'] == 1)) {
      (won[r['team']] ??= []).insert(0, 'Fair play');
    }
    final winners = won.entries.toList()..sort((a, b) => b.value.length - a.value.length);
    final best = (sent.answer['bestTeam'] as List? ?? const []).cast<String>();
    final rows = [
      if (fair.isNotEmpty) ...[
        FigureTable('Fair play', _fair, [
          for (final r in fair)
            FigureRow(
              sent.team(r['team']),
              _fair,
              [
                '${r['matches']}',
                '${r['incidents']}',
                (r['pointsLost'] as num).toStringAsFixed(1),
                ((r['points'] as num) / (r['matches'] as num)).toStringAsFixed(2),
              ],
              main: 3,
              about: 'Captain ${sent.name(r['captain'])}',
              lines: 2,
              lead: Ranked(r['rank'], sent.shirt(r['team'])),
            ),
        ]),
        Padding(
          padding: EdgeInsets.only(top: 10),
          child: Text('Average points a match, out of 10', style: sandText),
        ),
      ],
      if (awards.isNotEmpty)
        FigureTable(
          'Awards',
          const [_figure],
          [for (final MapEntry(key: title, value: winners) in awards.entries) _award(context, title, winners)],
        ),
      if (own.isNotEmpty) FigureTable('Records', const [_figure], [for (final r in own) _record(context, r)]),
      if (teams.isNotEmpty) FigureTable('Team records', const [_figure], [for (final r in teams) _record(context, r)]),
      // While matches are played the awards change hands, and across all cups teams come and go.
      if (of.more.isEmpty && of.over && winners.isNotEmpty)
        FigureTable('Awards by team', _won, [
          for (final MapEntry(key: team, value: titles) in winners)
            FigureRow(sent.team(team), _won, ['${titles.length}'], about: titles.join(', '), lines: 12, lead: sent.shirt(team)),
        ]),
      if (cup != null && matches.isNotEmpty) ...[
        SandPart('Awards of each match', _matches(context, sent, cup, most: _latest)),
        if (matches.length > _latest)
          _All(
            count(matches.length, 'match', 'matches'),
            () => open<void>(
              context,
              _WholePage('${of.path}$stage', 'Awards of each match', (c, s) => (null, const [], _matches(c, s, cup))),
            ),
          ),
      ],
    ];
    if (rows.isEmpty) return _calm(pick, _nothing(again));
    return Coast(
      name,
      refresh: again,
      high: 320,
      scene: (_, _) => Column(
        children: [
          ?pick,
          if (best.isEmpty) const SizedBox(height: 18) else _Eleven((all ? 'Best eleven' : of.eleven), best, sent, over: of.over),
        ],
      ),
      sand: rows.take(3).toList(),
      rest: rows.skip(3).toList(),
    );
  }

  /// Joint winners share a row.
  Widget _award(BuildContext context, String title, List<Json> winners) {
    final e = winners.first, alone = winners.length == 1;
    return FigureRow(
      alone ? title : '$title, shared',
      const [_figure],
      [e['text']],
      about: alone
          ? [sent.name(e['player']), sent.team(e['team']), ?sent.six(e)].join('\n')
          : [for (final w in winners) sent.name(w['player'])].join(', '),
      lines: 12,
      lead: sent.shirt(e['team']),
      onTap: alone ? sent.open(context, e['player']) : null,
    );
  }

  Widget _record(BuildContext context, Json r) {
    final players = (r['players'] as List).cast<String>(), shares = (r['shares'] as List? ?? const []).cast<String>();
    return FigureRow(
      r['title'],
      const [_figure],
      [(r['text'] as String).replaceFirstMapped(RegExp(r' from (\d+) balls?$'), (m) => ' (${m[1]})')],
      about: [
        for (final (i, id) in players.indexed) '${sent.name(id)}${i < shares.length ? ' ${shares[i]}' : ''}',
        sent.team(r['team']),
      ].join('\n'),
      lines: 4,
      lead: sent.shirt(r['team']),
      onTap: players.length == 1 ? sent.open(context, players.single) : null,
    );
  }
}

/// The best eleven in their shirts, in three rows.
class _Eleven extends StatelessWidget {
  const _Eleven(this.title, this.ids, this.sent, {required this.over});
  final String title;
  final List<String> ids;

  /// Null while it is on its way. Then the shirts are pale.
  final _Sent? sent;
  final bool over;

  @override
  Widget build(BuildContext context) {
    final sent = this.sent, teams = {for (final p in sent?.list('players').reversed ?? const <Json>[]) p['player']: p['team'] as int};
    final large = largeText(context), row = large ? 3 : 4;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
      child: Column(
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: big(25, color: Shade.ink),
            ),
          ),
          if (!over) Text('So far', style: sandText.copyWith(color: Shade.ink)),
          for (var i = 0; i < ids.length; i += row)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: LayoutBuilder(
                builder: (_, box) => Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final id in ids.skip(i).take(row))
                      SizedBox(
                        width: min(box.maxWidth / row, 150),
                        child: sent == null ? _nobody(context) : _one(context, sent, id, teams[id]),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  static TextStyle get _name => TextStyle(fontSize: 13, height: 1.2, fontWeight: FontWeight.w600, color: Shade.ink);

  /// A longer word would break inside a third of a phone.
  static TextScaler _scale(BuildContext context) => MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6);

  static Widget _nobody(BuildContext context) => ExcludeSemantics(
    child: Column(
      spacing: 4,
      children: [
        const CustomPaint(size: Size(68 * 272 / 310, 68), painter: _PaleShirt()),
        _lines(
          context,
          Padding(
            padding: EdgeInsets.only(top: 5),
            child: DecoratedBox(
              decoration: BoxDecoration(color: paleInk, borderRadius: BorderRadius.all(Radius.circular(5))),
              child: SizedBox(width: 58, height: 9),
            ),
          ),
        ),
      ],
    ),
  );

  /// Every name has the room of two lines, so that the sand is where it was before the names came.
  static Widget _lines(BuildContext context, Widget name) => Stack(
    alignment: Alignment.topCenter,
    children: [
      ExcludeSemantics(
        child: Text('\n', textScaler: _scale(context), style: _name),
      ),
      name,
    ],
  );

  Widget _one(BuildContext context, _Sent sent, String id, int? team) => MergeSemantics(
    child: Semantics(
      button: true,
      child: Give(
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: sent.open(context, id),
          child: Column(
            children: [
              Shirt(sent.jersey(team), sent.emblem(team), size: 68),
              const SizedBox(height: 4),
              _lines(
                context,
                Text(
                  sent.name(id),
                  textAlign: TextAlign.center,
                  textScaler: _scale(context),
                  semanticsLabel: '${sent.name(id)}, ${sent.team(team)}',
                  style: _name,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PaleShirt extends CustomPainter {
  const _PaleShirt();

  @override
  void paint(Canvas canvas, Size size) => paleShirt(canvas, Offset.zero, size.height);

  @override
  bool shouldRepaint(_PaleShirt old) => false;
}

// ---------- The rocks ----------

/// Somebody who may stand on a rock, with a [figure] or only with their [name] and what there is to say [about] them. [label]
/// is what a screen reader says of them, after their rank where a figure gives them one.
class Best {
  const Best({
    required this.rank,
    this.ranked = true,
    required this.shirt,
    this.figure,
    required this.name,
    this.about,
    required this.label,
    this.onTap,
  });
  final int rank;

  /// The three compare with each other, so the [rank] is read out too.
  final bool ranked;
  final Widget Function(double size) shirt;
  final String? figure, about;
  final String name, label;
  final VoidCallback? onTap;
}

/// The best three with their shirts on rocks as high as their ranks, so that a tie stands level. Fewer leave no empty rock.
class Podium extends StatelessWidget {
  const Podium(this.name, this.all, this.wide, {super.key, this.title});
  final String name;
  final List<Best> all;
  final double wide;
  final String? title;

  /// Where the sky is at its palest.
  static double high(BuildContext context) => _foot * unitOf(MediaQuery.sizeOf(context).width);

  /// The foot of the rocks, and the top of the one for each rank.
  static const _foot = 306.0, _tops = {1: 142.0, 2: 188.0, 3: 204.0};

  /// The middles of three rocks from the first to the third, and how wide they are.
  static const _three = [(195.0, 130.0), (74.0, 122.0), (318.0, 118.0)];

  /// How wide a shirt is on the rock of the first, and on the others.
  static double _shirt(int rank) => rank == 1 ? 104 : 86;

  /// Of a page that begins with it, [above] pixels below the bar. Large words have no room on the rocks.
  static Loading loading(BuildContext context, String says, Pale shape, {double above = 12}) =>
      largeText(context) ? Loading(says, [shape]) : Loading(says, [shape], scene: above + high(context), drawn: const PaleRocks());

  @override
  Widget build(BuildContext context) {
    final u = unitOf(wide), best = all.take(3).toList();
    final places = switch (best.length) {
      1 => const [(195.0, 140.0)],
      2 => const [(126.0, 130.0), (264.0, 130.0)],
      _ => _three,
    };
    final rocks = [for (final (i, e) in best.indexed) (x: places[i].$1, top: _tops[e.rank] ?? 204, wide: places[i].$2)];
    return SizedBox(
      height: _foot * u,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Positioned.fill(
            child: RepaintBoundary(child: CustomPaint(painter: _Behind(rocks.first.x))),
          ),
          Once(
            name,
            curve: Curves.easeOutCubic,
            builder: (context, at) => SizedBox(
              width: 390 * u,
              child: Stack(
                children: [
                  // The one in front last.
                  for (final i in [for (var i = best.length - 1; i >= 0; i--) i])
                    AnimatedBuilder(
                      animation: at,
                      builder: (_, child) =>
                          Transform.translate(offset: Offset(0, (1 - at.value) * (_foot - rocks[i].top) * u), child: child),
                      child: RepaintBoundary(child: _rock(best[i], rocks[i], u)),
                    ),
                ],
              ),
            ),
          ),
          if (title != null)
            Positioned(
              top: 2 * u,
              left: 16,
              right: 16,
              child: Semantics(
                header: true,
                child: Text(
                  title!,
                  textAlign: TextAlign.center,
                  style: big(25, color: Shade.ink),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _rock(Best one, ({double x, double top, double wide}) rock, double u) {
    final first = one.rank == 1, shirt = _shirt(one.rank) * u, words = rock.wide * 0.86 * u;
    return Stack(
      children: [
        Positioned(
          left: (rock.x - rock.wide / 2) * u,
          top: rock.top * u,
          child: CustomPaint(size: Size(rock.wide * u, (_foot - rock.top) * u), painter: const _Rock()),
        ),
        Positioned(
          left: rock.x * u - words / 2,
          top: rock.top * u - shirt * 0.97,
          width: words,
          height: _foot * u - (rock.top * u - shirt * 0.97),
          child: Semantics(
            button: one.onTap != null,
            label: [if (one.figure != null && one.ranked) 'Rank ${one.rank}', one.label].join(', '),
            excludeSemantics: true,
            onTap: one.onTap,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: one.onTap,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(left: (words - shirt) / 2, top: 0, child: one.shirt(shirt * 310 / 272)),
                  Positioned.fill(
                    top: shirt * 0.97 + 17 * u,
                    // The wave runs over the foot of the rocks.
                    bottom: 12 * u,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.topCenter,
                      child: SizedBox(
                        width: words,
                        child: Column(
                          children: [
                            if (one.figure case final figure?) ...[
                              FittedBox(
                                child: Text(figure, style: big(first ? 40 : 33, color: Shade.cream, height: 1)),
                              ),
                              const SizedBox(height: 2),
                            ],
                            Text(
                              one.name,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Shade.cream, height: 1.2),
                            ),
                            if (one.about case final about?)
                              Text(
                                about,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 13, color: Shade.cream, height: 1.25),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The rocks of a [Podium] that is on its way, on the lower edge of the box: pale, with pale shirts.
class PaleRocks extends CustomPainter {
  const PaleRocks();

  @override
  void paint(Canvas canvas, Size size) {
    final u = unitOf(size.width), high = Podium._foot * u;
    canvas
      ..save()
      ..translate(0, size.height - high)
      ..save();
    const _Behind(195).paint(canvas, Size(size.width, high));
    canvas
      ..restore()
      ..translate((size.width - 390 * u) / 2, 0)
      ..scale(u);
    for (final (i, (x, wide)) in Podium._three.indexed.toList().reversed) {
      final top = Podium._tops[i + 1]!, shirt = Podium._shirt(i + 1), box = Rect.fromLTRB(x - wide / 2, top, x + wide / 2, Podium._foot);
      canvas
        ..saveLayer(box.inflate(8), Paint()..color = const Color(0x66000000))
        ..translate(box.left, top);
      const _Rock().paint(canvas, box.size);
      canvas.restore();
      paleShirt(canvas, Offset(x - shirt / 2, top - shirt * 0.97), shirt * 310 / 272);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PaleRocks old) => false;
}

/// The sun behind the best one, and the hills.
class _Behind extends CustomPainter {
  const _Behind(this.x);
  final double x;

  static final _hills = Path()
    ..moveTo(-4, 256)
    ..quadraticBezierTo(50, 208, 100, 232)
    ..quadraticBezierTo(150, 256, 214, 216)
    ..quadraticBezierTo(278, 176, 300, 238)
    ..quadraticBezierTo(322, 300, 394, 208)
    ..lineTo(394, 276)
    ..lineTo(-4, 276)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.height / Podium._foot;
    canvas
      // The moon stays below the title, which is as light as it is.
      ..drawCircle(
        Offset(size.width / 2 + (x - 195) * u, (Shade.night ? 92 : 82) * u),
        (Shade.night ? 50 : 74) * u,
        Paint()..color = Shade.sun,
      )
      ..scale(size.width / 390, u)
      ..drawPath(_hills, Paint()..color = Shade.hills);
  }

  @override
  bool shouldRepaint(_Behind old) => old.x != x;
}

/// A flat rock that fills its box, and goes on below it.
class _Rock extends CustomPainter {
  const _Rock();

  @override
  void paint(Canvas canvas, Size size) {
    final wide = size.width, foot = size.height + 6;
    canvas
      ..drawPath(
        Path()..addPolygon([
          Offset(0, foot),
          Offset(wide * 0.07, 10),
          Offset(wide * 0.2, 0),
          Offset(wide * 0.82, 0),
          Offset(wide * 0.94, 12),
          Offset(wide, foot),
        ], true),
        Paint()..color = Shade.rock,
      )
      ..drawPath(
        Path()..addPolygon([
          Offset(wide * 0.82, 0),
          Offset(wide * 0.94, 12),
          Offset(wide, foot),
          Offset(wide * 0.66, foot),
          Offset(wide * 0.72, 60),
        ], true),
        Paint()..color = Shade.rockSide,
      )
      ..drawPath(
        Path()..addPolygon([Offset(wide * 0.07, 10), Offset(wide * 0.2, 0), Offset(wide * 0.82, 0), Offset(wide * 0.94, 12)], true),
        Paint()..color = Shade.gold,
      );
  }

  @override
  bool shouldRepaint(_Rock old) => false;
}
