/// Your matches, and the parts of the friendly side that show what the server has: the tournament and the player pool.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'compare.dart';
import 'cup.dart';
import 'fixtures.dart' show stages;
import 'frame.dart';
import 'game.dart' show lastName;
import 'legacy.dart';
import 'mine.dart';
import 'models.dart';
import 'motion.dart';
import 'my_matches.dart';
import 'players.dart';
import 'scene.dart';
import 'scoreboard.dart';
import 'seen.dart';
import 'sections.dart';
import 'session.dart';
import 'statistics.dart';
import 'theme.dart';
import 'widgets.dart';

/// One answer of the server as rows on the sand, asked for again by pulling and at each visit.
class Listed extends StatelessWidget {
  const Listed(this.path, this.rows, {super.key, required this.loading});
  final String path;
  final Loading loading;
  final List<Widget> Function(BuildContext context, Json answer) rows;

  @override
  Widget build(BuildContext context) => Fetch(
    path,
    loading: loading,
    around: (blank) => Beach(child: blank),
    (context, answer, again) => SandList(path, rows(context, answer), refresh: again),
  );
}

// ---------- Matches ----------

/// The heading of a day, or of what comes before all days, over its stops.
class _Day extends StatelessWidget {
  const _Day(this.name);
  final String name;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(name, style: big(22, color: Shade.cream)),
    ),
  );
}

/// The way to a quick match.
class _QuickCard extends StatelessWidget {
  const _QuickCard();

  @override
  Widget build(BuildContext context) => Press(
    onTap: () => Frame.of(context)?.go(Place.quick),
    radius: 18,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        spacing: 12,
        children: [
          const Icon(Icons.sports_cricket, size: 30, color: Shade.gold),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Play a quick match', style: big(20, color: Shade.cream)),
                const Text('Against the computer or a friend', style: seaText),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: Shade.cream),
        ],
      ),
    ),
  );
}

class MatchesPage extends StatefulWidget {
  const MatchesPage({super.key});

  @override
  State<MatchesPage> createState() => _MatchesPageState();
}

class _MatchesPageState extends State<MatchesPage> with Asks {
  late final Mine _mine = Frame.of(context)!.mine;

  @override
  Future<void> load() => _mine.load();
  @override
  bool get failed => _mine.error != null;

  static const _quick = 'quick';

  /// Which matches are shown: all, those of a competition, of the cup with that number, or the quick ones.
  String _only = '';

  static bool _invited(Json m) => m['result'] == null && m['status'] == 'invited';
  static DateTime _made(Json m) => DateTime.parse(m['createdAt']).toLocal();

  static bool _fits(({int id, String name, String? competition}) cup, String only) =>
      only.isEmpty || only == cup.competition || only == '${cup.id}';

  /// The choice at the top, and what of it is chosen. One that has nothing to play any more falls back to all.
  (Map<String, String>, String) _choice(List<({int id, String name, String? competition})> cups, bool quick) {
    final all = {
      '': 'All matches',
      for (final MapEntry(:key, :value) in competitions.entries)
        if (cups.any((c) => c.competition == key)) key: value,
      for (final c in cups)
        if (c.competition == null) '${c.id}': c.name,
      if (quick) _quick: 'Quick matches',
    };
    return (all, all.containsKey(_only) ? _only : '');
  }

  Widget _pick(Map<String, String> choices, String only) => Pick<String>(only, choices, (to) => setState(() => _only = to));

  String _dayOf(Object m) {
    if (m is! Json) return '';
    if (m.containsKey('against')) {
      final f = m as MyFixture;
      return f.live
          ? 'Live now'
          : switch (f.startsAt) {
              final at? => dayText(context, at),
              _ => f.over ? 'No date' : 'No date yet',
            };
    }
    return _invited(m)
        ? 'Invitations'
        : m['result'] != null
        ? dayText(context, _made(m))
        : 'Live now';
  }

  /// The stops in their order, with a heading and a way of its own for each day.
  List<Widget> _days(List<Json> stops, {Json? main, bool Function(MyFixture)? late}) {
    final days = <(String, List<Json>)>[];
    for (final m in stops) {
      final day = _dayOf(m);
      days.lastOrNull?.$1 == day ? days.last.$2.add(m) : days.add((day, [m]));
    }
    return [
      for (final (day, some) in days) ...[
        _Day(day),
        for (final (i, m) in some.indexed)
          if ((stop: i, from: i > 0, on: i < some.length - 1) case final leg)
            if (m.containsKey('against'))
              MyMatch(
                m as MyFixture,
                leg,
                main: identical(m, main),
                late: late?.call(m as MyFixture) ?? false,
                now: _mine.scores[m['match']],
              )
            else
              QuickMatch(m, leg, main: identical(m, main), now: _mine.scores[m['id']]),
      ],
    ];
  }

  /// The way to a match at once, over both parts.
  static const _start = _QuickCard();

  /// A few more stops below the others, each with its day.
  List<Widget> _besides(String title, List<Json> some) => [
    if (some.isNotEmpty) _Day(title),
    for (final (i, m) in some.indexed)
      if ((stop: i, from: i > 0, on: i < some.length - 1) case final leg)
        m.containsKey('against')
            ? MyMatch(m as MyFixture, leg, dated: false, now: _mine.scores[m['match']])
            : QuickMatch(m, leg, dated: false, now: _mine.scores[m['id']]),
  ];
  static const _few = 5;

  /// First what is on, then the invitations, yours to answer before those you sent, then the matches of the cups by day.
  Widget _coming(List<Json> friendly) {
    final all = _mine.toPlay, open = friendly.where((m) => m['result'] == null).toList();
    // A cup that goes on without you has results of yours and nothing to play.
    final cups = _mine.playedIn.where((c) => all?.any((f) => f.cup == c.id) ?? false).toList();
    final (choices, only) = _choice(cups, open.isNotEmpty);
    final mine = only == _quick
        ? const <MyFixture>[]
        : [
            for (final f in all ?? const <MyFixture>[])
              if (_fits((id: f.cup, name: f.cupName, competition: f.competition), only)) f,
          ];
    final quick = only.isEmpty || only == _quick ? open : const <Json>[];
    final asked = [...quick.where((m) => _invited(m) && m['side'] == 0)];
    final stops = <Json>[
      ...quick.where(Mine.isOn),
      for (final f in mine)
        if (f.live) f.j,
      ...quick.where((m) => _invited(m) && m['side'] == 1),
      ...asked,
      for (final f in mine)
        if (!f.live) f.j,
    ];
    // Not one that waits for somebody else to accept, when there is another.
    final main = stops.where((m) => !asked.contains(m)).firstOrNull ?? stops.firstOrNull;
    final now = context.session.link.now;
    final over = friendly.where((m) => m['result'] != null).take(_few).toList();
    final nothing = all != null && stops.isEmpty;
    final firsts = {for (final c in cups) all!.firstWhere((f) => f.cup == c.id).id};
    return _part([
      if (!nothing || over.isNotEmpty) _start,
      if (_mine.error != null) Notice(_mine.error!, warn: true),
      if (cups.length + (open.isEmpty ? 0 : 1) > 1) _pick(choices, only),
      if (all == null) const Notice('The matches of your cups could not be loaded. Pull down to try again.', warn: true),
      ..._days(
        stops,
        main: main,
        late: (f) => firsts.contains(f.id) && f.waitingFor == 'you' && (f.startsAt?.millisecondsSinceEpoch ?? now) < now,
      ),
      if (nothing) Nothing('Nothing to play', null, button: 'See the ways to play', go: () => Frame.of(context)?.go(Place.home)),
      ..._besides('Last quick matches', over),
    ]);
  }

  /// The results in the cups, with the quick matches that are over among them.
  Widget _results(List<Json> friendly) {
    final over = [...friendly.where((m) => m['result'] != null)], cups = _mine.playedIn;
    final (choices, only) = _choice(cups, over.isNotEmpty);
    final pick = cups.length + (over.isEmpty ? 0 : 1) > 1 ? _pick(choices, only) : null;
    final next = _besides('Next in your cups', [for (final f in (_mine.toPlay ?? const <MyFixture>[]).take(_few)) f.j]);
    if (only == _quick) return _part([_start, ?pick, ..._days(over), ...next]);
    final path =
        '/v1/me/results${only.isEmpty
            ? ''
            : competitions.containsKey(only)
            ? '?competition=$only'
            : '?cup=$only'}';
    DateTime timeOf(Json m) => m.containsKey('against') ? (m as MyFixture).startsAt ?? DateTime(9999) : _made(m);
    return Paged(
      path,
      key: ValueKey(path),
      'results',
      more: 'Show more',
      foot: next,
      loading: const Loading('Loading the results', [Pale.cards]),
      (context, pages) {
        final played = [for (final p in pages) ...(p['results'] as List).cast<Json>()];
        // Older than the last one of these, a quick match waits for the next page.
        final last = pages.last['more'] && played.isNotEmpty ? timeOf(played.last) : DateTime(0);
        final results = [...played, if (only.isEmpty) ...over.where((m) => !timeOf(m).isBefore(last))];
        // In their order where the times are the same.
        final order = {for (final (i, m) in results.indexed) m: i};
        results.sort(
          (a, b) => switch (timeOf(b).compareTo(timeOf(a))) {
            0 => order[a]! - order[b]!,
            final by => by,
          },
        );
        return [
          if (results.isNotEmpty || next.isNotEmpty) _start,
          ?pick,
          ..._days(results),
          if (results.isEmpty) const Nothing('No results yet', null),
        ];
      },
    );
  }

  @override
  Widget build(BuildContext context) => KeepScores(
    _mine,
    child: ListenableBuilder(
      listenable: _mine,
      builder: (context, _) {
        if (_mine.cups == null) {
          final error = _mine.error;
          if (error != null) {
            return ScenePage(
              title: 'Matches',
              body: Beach(child: Blank(error, retry: _mine.load)),
            );
          }
          const waits = OpenSea(child: Loading('Loading your matches', [Pale.cards]));
          return const ScenePage.parts({'To play': waits, 'Results': waits}, title: 'Matches');
        }
        final friendly = [..._mine.matches.where((m) => m['cup'] == null && m['status'] != 'closed')];
        return ScenePage.parts({
          'To play': OpenSea(child: _coming(friendly)),
          'Results': OpenSea(child: _results(friendly)),
        }, title: 'Matches');
      },
    ),
  );

  Widget _part(List<Widget> parts) => Pull(
    _mine.ask,
    child: switch (parts.lastOrNull) {
      final Nothing nothing => EmptyList(
        nothing,
        rows: parts.sublist(0, parts.length - 1),
        padding: listed(context).copyWith(top: 16),
        gap: 12,
      ),
      _ => ListView.separated(
        padding: listed(context).copyWith(top: 16),
        itemCount: parts.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, i) => Arrive('matches', i, child: parts[i]),
      ),
    },
  );
}

// ---------- The season ----------

/// The tournament for everyone: its latest season, or an earlier one.
class SeasonPart extends StatefulWidget {
  const SeasonPart({super.key});

  @override
  State<SeasonPart> createState() => _SeasonPartState();
}

class _SeasonPartState extends State<SeasonPart> {
  /// Null for the latest.
  int? _number;

  @override
  Widget build(BuildContext context) => Fetch(
    '/v1/season${_number == null ? '' : '?number=$_number'}',
    loading: const Loading('Loading the tournament', [Pale.list], scene: 196),
    around: (blank) => Beach(afloat: blank is Loading, child: blank),
    (context, answer, again) {
      final Json? season = answer['season'], you = answer['you'];
      final numbers = [for (final s in answer['seasons'] as List? ?? const []) s['number'] as int];
      final commissioner = [
        if (_number == null && you != null && (you['start']['allowed'] == true || you['manage'] == true)) _Commissioner(season, you, again),
      ];
      if (season == null) {
        return SandList('/v1/season', refresh: again, [
          ...commissioner,
          Nothing(
            'No tournament yet',
            'Every saved team plays in it.',
            trophy: true,
            button: 'My team',
            go: () => DefaultTabController.of(context).animateTo(2),
          ),
        ]);
      }
      final Json? champion = season['champion'], playoffs = season['playoffs'];
      // What goes on now comes first. What is not drawn yet is only on its island.
      final parts = [
        if (champion != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: RowCard([
              SandRow(
                champion['name'],
                about: ['Champions', if (champion['manager'] != null) 'managed by ${champion['manager']}'].join(', '),
                lead: Shirt(champion['jersey'], champion['emblem'], size: 56),
                last: true,
              ),
            ]),
          ),
        if (playoffs != null) _Knockout(playoffs),
        for (final s in (season['stages'] as List).cast<Json>().reversed)
          if ((s['drawn'] as List).isNotEmpty)
            _Stage(s, s['stage'] < (season['stages'] as List).length ? 'stage ${s['stage'] + 1}' : 'the playoffs'),
        ...commissioner,
      ];
      return Coast(
        '/v1/season',
        refresh: again,
        afloat: true,
        scene: (_, room) => _Isles(
          season,
          room.width,
          numbers.length < 2
              ? null
              : Pick<int>(season['number'], {
                  for (final n in numbers) n: 'Season $n',
                }, (n) => setState(() => _number = n == numbers.first ? null : n)),
        ),
        sand: parts.sublist(0, min(1, parts.length)),
        rest: parts.sublist(min(1, parts.length)),
      );
    },
  );
}

const _state = {
  'open': 'Auction next',
  'auction': 'Auction',
  'trading': 'Trading',
  'signing': 'Signing off',
  'league': 'Playing',
  'playoffs': 'Playing',
  'finished': 'Finished',
};

bool _goes(Json group) => group['status'] != 'finished';

bool _out(Json group, Json team) => team['removed'] == true || !_goes(group) && team['through'] != true;

/// How many of each group of a stage go on.
int _on(Json stage) => ((stage['on'] as int) / (stage['groups'] as int)).round();

/// The teams of a [group], the first of its table first.
List<Json> _order(Json group) {
  final teams = {for (final t in (group['teams'] as List).cast<Json>()) t['id']: t};
  return [for (final s in (group['table'] as List).cast<Json>()) ?teams[s['team']]];
}

String _letter(Json group) => (group['name'] as String).split(' ').last;

/// Where your own team is in the season, or nothing while it plays in none.
class OwnSeason extends StatelessWidget {
  const OwnSeason({super.key});

  @override
  Widget build(BuildContext context) => Fetch('/v1/season', instead: (_, _) => const SizedBox(), (context, answer, _) {
    final Json? season = answer['season'];
    for (final s in (season?['stages'] as List? ?? const []).cast<Json>().reversed) {
      for (final g in (s['drawn'] as List).cast<Json>()) {
        final at = _order(g).indexWhere((t) => t['you'] == true);
        if (at < 0) continue;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SandHead('Tournament, season ${season!['number']}'),
            RowCard([_Group(g, _on(s), title: '${placeText(at + 1)} of group ${_letter(g)}, stage ${s['stage']}')]),
          ],
        );
      }
    }
    return const SizedBox();
  });
}

class _Stage extends StatelessWidget {
  const _Stage(this.stage, this.next);
  final Json stage;

  /// Where those who go on play next.
  final String next;

  @override
  Widget build(BuildContext context) {
    final on = _on(stage);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SandHead('Stage ${stage['stage']}'),
        Text(
          'The first${on == 1 ? '' : ' $on'}${(stage['groups'] as int) > 1 ? ' of each group' : ''} ${on == 1 ? 'goes' : 'go'} on to $next',
          style: sandText,
        ),
        for (final g in (stage['drawn'] as List).cast<Json>()) _Standings(g, on),
      ],
    );
  }
}

/// The table of a group: those who go on in a card of their own, the others below it.
class _Standings extends StatelessWidget {
  const _Standings(this.group, this.on);
  final Json group;
  final int on;

  static const Columns _columns = [('Played', 50), ('Won', 40), ('Lost', 40), ('NRR', 56), ('Points', 50)];

  @override
  Widget build(BuildContext context) {
    final teams = {for (final t in (group['teams'] as List).cast<Json>()) t['id']: t};
    final table = (group['table'] as List).cast<Json>(), state = _state[group['status']];
    void go() => open<void>(context, CupPage(CupLink(group['id'])));
    Widget row(int i, Json s) {
      final Json? team = teams[s['team']];
      if (team == null) return const SizedBox();
      final own = team['you'] == true, rate = (s['netRunRate'] as num?)?.toDouble();
      return FigureRow(
        team['name'],
        _columns,
        [
          for (final key in const ['played', 'won', 'lost']) '${s[key] ?? 0}',
          if (rate == null) '' else '${rate > 0 ? '+' : ''}${rate.toStringAsFixed(2)}',
          '${s['points'] ?? 0}',
        ],
        main: 4,
        own: own,
        onTap: () => open<void>(context, CupPage(CupLink(group['id']), part: Part.squads)),
        lead: Ranked(i + 1, Shirt(team['jersey'], team['emblem'], size: 32), ink: own ? Shade.cream : Shade.ink, through: i < on, own: own),
        about: [team['manager'] ?? 'No manager', if (team['through'] == true) 'through', if (team['removed'] == true) 'removed'].join(', '),
        lines: 2,
      );
    }

    final rows = [for (final (i, s) in table.indexed) row(i, s)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FigureHead('Group ${_letter(group)}${group['status'] == 'league' ? '' : ', ${state?.toLowerCase()}'}', _columns),
        RowCard(rows.take(on).toList()),
        if (rows.length > on) ...[const SizedBox(height: 8), RowCard(rows.skip(on).toList())],
        const SizedBox(height: 12),
        FilledButton(onPressed: go, child: Text('Open group ${_letter(group)}')),
      ],
    );
  }
}

/// A group with the shirts of its teams in the order of the table, and a gap after those who go on.
class _Group extends StatelessWidget {
  const _Group(this.group, this.on, {required this.title});
  final Json group;
  final int on;

  final String title;

  @override
  Widget build(BuildContext context) {
    final teams = _order(group);
    return SandRow(
      title,
      about: _state[group['status']],
      more: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            children: [
              for (final (i, t) in teams.indexed)
                Padding(
                  padding: EdgeInsets.only(left: i == on ? 14 : 0),
                  child: _Worn(t, 30, out: _out(group, t)),
                ),
            ],
          ),
        ),
      ),
      last: LastRow.of(context),
      onTap: () => open<void>(context, CupPage(CupLink(group['id']))),
    );
  }
}

/// The shirt of a team in the season: yours on dark ground, and pale when it is [out].
class _Worn extends StatelessWidget {
  const _Worn(this.team, this.size, {this.out = false});
  final Json team;
  final double size;
  final bool out;

  @override
  Widget build(BuildContext context) {
    final shirt = Shirt(team['jersey'], team['emblem'], size: size);
    final worn = team['you'] == true
        ? DecoratedBox(
            decoration: BoxDecoration(color: Shade.box, borderRadius: BorderRadius.circular(size * 0.2)),
            child: shirt,
          )
        : shirt;
    return out ? ColorFiltered(colorFilter: _pale, child: worn) : worn;
  }

  /// Six tenths of the colour and seven tenths of the ink, as on the web.
  static const _pale = ColorFilter.matrix([
    0.685, 0.286, 0.029, 0, 0, //
    0.085, 0.886, 0.029, 0, 0, //
    0.085, 0.286, 0.629, 0, 0, //
    0, 0, 0, 0.7, 0, //
  ]);
}

/// The matches of the playoffs.
class _Knockout extends StatelessWidget {
  const _Knockout(this.group);
  final Json group;

  @override
  Widget build(BuildContext context) {
    final teams = {for (final t in (group['teams'] as List).cast<Json>()) t['id']: t};
    final matches = (group['matches'] as List? ?? const []).cast<Json>();
    void go() => open<void>(context, CupPage(CupLink(group['id'])));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SandHead('Playoffs', aside: Text(_state[group['status']] ?? '')),
        RowCard([
          if (matches.isEmpty) SandRow('No match is drawn yet', last: true, onTap: go),
          for (final (i, m) in matches.indexed)
            if ((teams[m['home']], teams[m['away']]) case (final Json home, final Json away))
              SandRow(
                stages[m['stage']] ?? '',
                about: m['result']?['text'] ?? '${home['name']} and ${away['name']}, still to play',
                lead: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Shirt(home['jersey'], home['emblem']),
                    Shirt(away['jersey'] == home['jersey'] ? away['backupJersey'] ?? away['jersey'] : away['jersey'], away['emblem']),
                  ],
                ),
                last: i == matches.length - 1,
                onTap: go,
              ),
        ]),
      ],
    );
  }
}

/// The season over the sea: an island for each stage with the best of its groups, the playoffs, and the trophy at the end.
class _Isles extends StatelessWidget {
  const _Isles(this.season, this.wide, this.pick);
  final Json season;
  final double wide;

  /// Chooses an earlier season, where there is one.
  final Widget? pick;

  /// The shirts that stand for a stage: with more than two groups the first of each.
  static List<Widget Function(double size)> _best(Json stage) {
    final groups = (stage['drawn'] as List).cast<Json>();
    if (groups.isEmpty) return _free(min(3, stage['teams']));
    final each = switch (groups.length) {
      1 => const [3],
      2 => const [2, 1],
      _ => const [1, 1, 1],
    };
    return [
      for (final (g, most) in each.indexed)
        for (final t in _order(groups[g]).take(most)) (size) => _Worn(t, size, out: _out(groups[g], t)),
    ];
  }

  /// A dark shape for whoever is not known yet, which the gold of the sand shows up in either look.
  static const _shape = ColorFilter.mode(Color(0xd92f2531), BlendMode.srcIn);

  /// Places nobody has taken yet.
  static List<Widget Function(double size)> _free(int places) => [
    for (var i = 0; i < places; i++)
      (size) => ColorFiltered(
        colorFilter: _shape,
        child: ShirtBack(null, size: size),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final Json? champion = season['champion'], playoffs = season['playoffs'];
    final isles = [
      for (final s in (season['stages'] as List).cast<Json>())
        (name: 'Stage ${s['stage']}', about: count(s['teams'], 'team'), now: (s['drawn'] as List).cast<Json>().any(_goes), stand: _best(s)),
      (
        name: 'Playoffs',
        about: '4 teams',
        now: playoffs != null && _goes(playoffs),
        stand: playoffs == null
            ? _free(4)
            : [
                for (final t in (playoffs['teams'] as List).cast<Json>())
                  (double size) => _Worn(t, size, out: champion != null && t['id'] != champion['id']),
              ],
      ),
      (
        name: 'Champions',
        about: champion?['name'] as String? ?? 'Still to be found',
        now: false,
        stand: [
          (size) {
            final cup = CustomPaint(size: Size(size * 160 / 104, size), painter: const Trophy());
            return champion == null ? ColorFiltered(colorFilter: _shape, child: cup) : cup;
          },
          if (champion != null) (size) => _Worn(champion, size),
        ],
      ),
    ];
    // On a phone they stand below each other, each with its words beside it.
    final down = largeText(context) || wide < 560;
    final played = [
      for (final s in (season['stages'] as List).cast<Json>())
        for (final g in (s['drawn'] as List).cast<Json>()) ...(g['table'] as List).cast<Json>(),
    ].any((s) => s['played'] > 0);
    final cell = down ? 132.0 : min((wide - 24) / isles.length, 190.0);
    final stops = [for (final (i, isle) in isles.indexed) _isle(isle, cell, (stop: i, from: i > 0, on: i < isles.length - 1), down)];
    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (pick != null)
                          SizedBox(width: largeText(context) ? 240 : 150, child: pick)
                        else
                          Semantics(
                            header: true,
                            child: Text('Season ${season['number']}', style: big(25, color: Shade.cream)),
                          ),
                        Text('${count(season['teams'], 'team')}, ${count(season['weeks'], 'week')}', style: seaText),
                      ],
                    ),
                  ),
                  if (played)
                    Give(
                      FilledButton(
                        style: second,
                        onPressed: () => open<void>(context, SeasonStatistics(season)).ignore(),
                        child: const Text('Statistics'),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (down)
              ...stops
            else
              Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: stops),
          ],
        ),
      ),
    );
  }

  static Widget _isle(
    ({String name, String about, bool now, List<Widget Function(double size)> stand}) isle,
    double cell,
    Leg leg,
    bool down,
  ) {
    final wide = cell * 0.86, shirt = min(wide * 0.23, wide * 0.72 / isle.stand.length), high = shirt * 310 / 272;
    // All of them lie on the sand, whose middle is here.
    final middle = wide * 32 / 150;
    final picture = SizedBox(
      width: cell,
      height: middle + wide * 42 / 150,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: (cell - wide) / 2,
            top: middle - wide * 32 / 150,
            child: CustomPaint(size: Size(wide, wide * SandIsle.ratio), painter: const SandIsle()),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: middle - high / 2,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (final one in isle.stand) one(high)]),
          ),
        ],
      ),
    );
    final words = [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(isle.name, style: big(down ? 20 : 17, color: Shade.cream)),
      ),
      Text(isle.about, textAlign: down ? null : TextAlign.center, style: down ? seaText : tiny),
      if (isle.now)
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: FittedBox(fit: BoxFit.scaleDown, child: Sign('On now', gold: true)),
        ),
    ];
    return MergeSemantics(
      child: CustomPaint(
        painter: _Between(leg, Offset(cell / 2, middle), down: down),
        child: down
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  spacing: 12,
                  children: [
                    picture,
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: words),
                    ),
                  ],
                ),
              )
            : SizedBox(
                width: cell,
                child: Column(
                  children: [
                    picture,
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Column(children: words),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// The dotted way through an island at [at], from the one before it and on to the next: to the right, or [down] the page.
class _Between extends CustomPainter {
  const _Between(this.leg, this.at, {required this.down});
  final Leg leg;
  final Offset at;
  final bool down;

  @override
  void paint(Canvas canvas, Size size) {
    final y = down ? size.height / 2 : at.dy, end = down ? size.height : size.width, middle = down ? y : at.dx;
    Dots([
      for (var d = 4.0; middle + d < end || middle - d > 0; d += 8) ...[
        if (leg.on && middle + d < end) down ? Offset(at.dx, y + d) : Offset(at.dx + d, y),
        if (leg.from && middle - d > 0) down ? Offset(at.dx, y - d) : Offset(at.dx - d, y),
      ],
    ], 1).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_Between old) => old.leg != leg || old.at != at || old.down != down;
}

// ---------- The Commissioner ----------

/// What only the Commissioner sees below the [season]: how to start the next one, or the tools for the one that is played.
class _Commissioner extends StatelessWidget {
  const _Commissioner(this.season, this.you, this.again);
  final Json? season;
  final Json you;
  final Future<void> Function() again;

  @override
  Widget build(BuildContext context) {
    final season = this.season;
    if (season != null && season['status'] == 'running' && you['manage'] == true) {
      return Padding(
        padding: const EdgeInsets.only(top: 20),
        child: RowCard([
          SandMore(
            'Commissioner',
            [_Tools(season, again)],
            about: 'Move a stage, replace a manager or remove a team. Only you see this.',
            last: true,
          ),
        ]),
      );
    }
    final next = (season?['number'] as int? ?? 0) + 1, allowed = you['start']['allowed'] == true;
    return SandPart('Commissioner', aside: const Text('Only you see this'), [
      Facts([
        ('Teams', '${you['entrants']} saved'),
        ('Seeded by', 'Trophies'),
        ('Your part', 'Auctions and match times'),
      ], columns: largeText(context) ? 1 : 2),
      const SizedBox(height: 12),
      if (!allowed) ...[Text(you['start']['reason'], style: sandText), const SizedBox(height: 12)],
      Go('Start season $next', !allowed ? null : () => _run(context, again, 'POST', '', null, 'Season $next started')),
    ]);
  }
}

/// Sends what the Commissioner decided, says that it is [done] and asks for the season as it is now.
Future<void> _run(BuildContext context, Future<void> Function() again, String method, String path, Json? body, String done) async {
  await context.session.api.call(method, '/v1/admin/seasons$path', body: body);
  if (context.mounted) say(context, done);
  await again();
}

/// Each team where it plays now: its latest group, the playoffs included. The removed ones have none.
List<Json> _current(Json season) {
  final latest = <int, Json>{
    for (final g in [for (final s in season['stages'] as List) ...s['drawn'] as List, ?season['playoffs']])
      for (final t in (g['teams'] as List).cast<Json>())
        if (t['owned'] case final int owned) owned: t,
  };
  return [...latest.values.where((t) => t['removed'] != true)]..sort((a, b) => (a['name'] as String).compareTo(b['name']));
}

class _Tools extends StatefulWidget {
  const _Tools(this.season, this.again);
  final Json season;
  final Future<void> Function() again;

  @override
  State<_Tools> createState() => _ToolsState();
}

class _ToolsState extends State<_Tools> {
  static const _mostHours = 168;

  final _hours = TextEditingController(text: '24'), _username = TextEditingController();
  int? _stage, _replaced, _removing;

  @override
  void dispose() {
    _hours.dispose();
    _username.dispose();
    super.dispose();
  }

  Future<void> _send(String method, String path, Json? body, String done) =>
      _run(context, widget.again, method, '/${widget.season['id']}/$path', body, done);

  Future<void> _remove(Json team) async {
    final sure = await confirm(
      context,
      title: 'Remove ${team['name']}?',
      body:
          'Before the auction it simply leaves its group. During the league every match it has not started is awarded to its '
          'opponent, and it plays no later stage.',
      yes: 'Remove team',
      danger: true,
    );
    if (!sure || !mounted) return;
    await _send('DELETE', 'teams/${team['owned']}', null, 'Team removed');
    if (mounted) setState(() => _removing = null);
  }

  @override
  Widget build(BuildContext context) {
    final season = widget.season, teams = _current(season);
    final movable = [
      for (final s in (season['stages'] as List).cast<Json>())
        if ((s['drawn'] as List).cast<Json>().any(_goes)) s['stage'] as int,
    ];
    final stage = movable.contains(_stage) ? _stage : movable.firstOrNull;
    Json? team(int? owned) => teams.where((t) => t['owned'] == owned).firstOrNull;
    final replaced = team(_replaced), removing = team(_removing);
    Widget choose(Json? team, String Function(Json) name, void Function(int?) pick) => Pick<int?>(
      team?['owned'],
      {if (team == null) null: 'Choose a team', for (final t in teams) t['owned'] as int: name(t)},
      (owned) => setState(() => pick(owned)),
      label: 'Team',
    );
    Widget tool(String title, String note, List<Widget> fields, Widget button) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: big(20, color: Shade.ink)),
            ),
            Text(note, style: sandText),
          ],
        ),
        ...fields,
        button,
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 28,
      children: [
        if (stage != null)
          tool(
            'Move a stage',
            'Moves every round that has a time and is still to be played.',
            [
              Pick(stage, {for (final s in movable) s: 'Stage $s'}, (s) => setState(() => _stage = s), label: 'Stage'),
              Named(
                'Hours, minus to bring it forward',
                // Without a key of its own a field reads what the row around it keeps, whether it is open, as its place.
                TextField(
                  key: const PageStorageKey('hours'),
                  controller: _hours,
                  keyboardType: const TextInputType.numberWithOptions(signed: true),
                ),
              ),
            ],
            ValueListenableBuilder(
              valueListenable: _hours,
              builder: (_, typed, _) {
                final hours = int.tryParse(typed.text.trim()) ?? 0, fits = hours != 0 && hours.abs() <= _mostHours;
                final body = {'hours': hours, 'timesVersion': season['timesVersion']};
                return Go(
                  'Move stage',
                  !fits ? null : () => _send('POST', 'stages/$stage/move', body, 'Stage $stage moved'),
                  primary: false,
                );
              },
            ),
          ),
        tool(
          'Replace a manager',
          'Until the team’s group ends. Without a username the computer plays.',
          [
            choose(replaced, (t) => '${t['name']} (${t['manager'] ?? 'no manager'})', (owned) => _replaced = owned),
            Named(
              'Username of the new manager',
              TextField(key: const PageStorageKey('username'), controller: _username, autocorrect: false),
            ),
          ],
          Go('Replace manager', primary: false, switch (replaced?['owned']) {
            null => null,
            final owned => () {
              final name = _username.text.trim();
              return _send('PUT', 'teams/$owned/manager', {'username': name.isEmpty ? null : name}, 'Manager replaced');
            },
          }),
        ),
        tool('Remove a team', 'Matches it has not started go to its opponents, and it plays no later stage.', [
          choose(removing, (t) => t['name'], (owned) => _removing = owned),
        ], Go('Remove team', removing == null ? null : () => _remove(removing), danger: true)),
      ],
    );
  }
}

// ---------- The player pool ----------

class PoolPart extends StatefulWidget {
  const PoolPart({super.key});

  @override
  State<PoolPart> createState() => _PoolPartState();
}

class _PoolPartState extends State<PoolPart> {
  static const _parts = {
    'Batting': ['Timing', 'Power', 'v pace', 'v spin', 'Rotation', 'Defence'],
    'Bowling': ['Threat', 'Control', 'Variety', 'Pace', 'Swing', 'Seam', 'Turn', 'Flight', 'Drift'],
    'Fielding': ['Catching', 'Ground', 'Keeping', 'Composure', 'Leadership'],
  };

  /// The columns of each part: what only pace or only spin has shares one.
  static const _columns = {
    'Bowling': [
      ['Threat'],
      ['Control'],
      ['Variety'],
      ['Pace', 'Turn'],
      ['Swing', 'Flight'],
      ['Seam', 'Drift'],
    ],
  };

  /// What is shown first for each of the kinds.
  static const _ofKind = ['Batting', 'Fielding', 'Batting', 'Bowling', 'Bowling'];

  final _finder = Finder('Form', only: ['Form', 'Age', 'Price', for (final part in _parts.values) ...part]);
  String _part = 'Batting';
  int? _kind;
  final _scroll = ScrollController();

  /// So many stand on the rocks, and the list goes on after them.
  static const _onRocks = 3;

  /// What they are the best at, where "Best form" is no word for it.
  static const _best = {
    'Price': 'Highest price',
    'v pace': 'Best against pace',
    'v spin': 'Best against spin',
    'Threat': 'Best wicket threat',
    'Ground': 'Best ground fielding',
    'Age': 'Youngest',
  };
  static String _bestAt(String by) => _best[by] ?? 'Best ${by.toLowerCase()}';

  /// What the best are shown for: what the list is sorted by, then what counts for the kind.
  List<String> _counts() => {
    _finder.by,
    ...switch (_finder.kind) {
      1 => const ['Keeping', 'Timing', 'Form'],
      0 => const ['Form', 'Timing', 'Power'],
      3 || 4 => const ['Form', 'Threat', 'Control'],
      _ => const ['Form', 'Timing', 'Threat'],
    },
  }.take(3).toList();

  List<Player> _bestIn(Iterable<Player> players, String by) =>
      ([...players.where((p) => measures[by]!(p) != null)]..sort(Finder(by).order)).take(_onRocks).toList();

  void _show(String part) {
    _part = part;
    if (!_parts[part]!.contains(_finder.by)) _finder.by = _parts[part]!.first;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Another list begins at its first row.
  void _changed() {
    final foot = _finder.find.trim().isEmpty && !largeText(context) ? 12 + Podium.high(context) : 0.0;
    if (_scroll.offset > foot) _scroll.jumpTo(foot);
    if (_kind != _finder.kind) {
      _kind = _finder.kind;
      if (_kind != null) _show(_ofKind[_kind!]);
    }
    // What the list is sorted by has a column.
    _part = _parts.entries.where((e) => e.value.contains(_finder.by)).firstOrNull?.key ?? _part;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context), by = _finder.by;
    final players = [...session.pool.where(_finder.fits)]..sort(_finder.order);
    final shared =
        _columns[_part] ??
        [
          for (final name in _parts[_part]!) [name],
        ];
    // Who looks for somebody sees the list at once.
    final free = _finder.find.trim().isEmpty && !largeText(context), rocks = free && players.length >= _onRocks;
    final listed = rocks ? players.sublist(_onRocks) : players;
    const side = EdgeInsets.symmetric(horizontal: 16);
    return OpenSky(
      high: 12 + Podium.high(context),
      child: Pull(
        session.askPlayers,
        child: LayoutBuilder(
          builder: (context, box) => CustomScrollView(
            controller: _scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              // Something always stands here: a field that moves to another place in this list loses the keyboard. The
              // shore is in the same box as the rocks because a sliver is painted over the one below it.
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    if (rocks)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Podium('pool $by ${_finder.kind}', title: _bestAt(by), [
                          for (final (i, p) in players.take(_onRocks).indexed)
                            Best(
                              rank: i + 1,
                              shirt: (size) => ShirtBack(null, size: size, name: lastName(p.name), number: p.shirt),
                              figure: measured(by, p),
                              name: p.name,
                              label: '${p.name}, ${by.toLowerCase()} ${measured(by, p)}',
                              onTap: () => showPlayer(context, p),
                            ),
                        ], box.maxWidth),
                      )
                    else if (free && session.pool.isEmpty)
                      LoadingScene(12 + Podium.high(context), drawn: const PaleRocks())
                    else
                      const SizedBox(height: 18),
                    const Shore(child: SizedBox(width: double.infinity, height: 10)),
                  ],
                ),
              ),
              DecoratedSliver(
                decoration: BoxDecoration(color: Shade.sand),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    if (rocks)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                          child: _Besides([for (final name in _counts().skip(1)) (_bestAt(name), name, _bestIn(players, name))]),
                        ),
                      ),
                    PinnedHeaderSliver(
                      child: ColoredBox(
                        color: Shade.sand,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            FinderBar(_finder, _changed),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                              child: Segments(_parts.keys.toList(), {
                                _parts.keys.toList().indexOf(_part),
                              }, (i) => setState(() => _show(_parts.keys.elementAt(i)))),
                            ),
                            if (listed.isNotEmpty)
                              Padding(
                                padding: side,
                                child: FigureHead('Players', _wide(shared, box.maxWidth), count: players.length, size: 20, above: 8),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (listed.isNotEmpty)
                      SliverPadding(
                        padding: side,
                        sliver: DecoratedSliver(
                          decoration: SandCard.ground,
                          sliver: SliverPadding(
                            padding: RowCard.inside,
                            sliver: SliverList.builder(
                              itemCount: listed.length,
                              itemBuilder: (_, i) => LastRow(i == listed.length - 1, child: _row(listed[i], shared, box.maxWidth)),
                            ),
                          ),
                        ),
                      ),
                    SliverToBoxAdapter(child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom)),
                  ],
                ),
              ),
              SliverFillRemaining(
                hasScrollBody: false,
                child: ColoredBox(
                  color: Shade.sand,
                  child: session.pool.isEmpty
                      ? const Padding(padding: side, child: Loading.part('Loading the players', [Pale.table]))
                      : players.isEmpty
                      ? const Padding(padding: side, child: Nothing('No player found', 'Check the name, or choose All.'))
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// As wide as the card together, so that no name of a column is made small.
  static Columns _wide(List<List<String>> shared, double wide) => [
    for (final names in shared) (names.join(' /\n'), min(64, (wide - 56) / shared.length)),
  ];

  /// All figures of the part, and below the name what the other lists have as columns.
  Widget _row(Player p, List<List<String>> shared, double wide) => PlayerRow(
    p,
    columns: _wide(shared, wide),
    cells: [for (final names in shared) names.map((n) => measured(n, p)).where((t) => t.isNotEmpty).firstOrNull ?? '–'],
    main: shared.indexWhere((names) => names.contains(_finder.by)),
    about: '${p.nation}, ${p.age}, ${measured('Price', p)}, form ${measured('Form', p)}',
  );
}

/// The best three of two more figures, in cards beside each other.
class _Besides extends StatelessWidget {
  const _Besides(this.all);
  final List<(String title, String by, List<Player> best)> all;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        for (final (title, by, best) in all)
          Expanded(
            child: SandCard([
              Semantics(
                header: true,
                child: Text(title, style: bold.copyWith(fontSize: 15, color: Shade.ink)),
              ),
              for (final p in best)
                SandLine(
                  last: p == best.last,
                  onTap: () => showPlayer(context, p),
                  child: Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: Text(p.name, style: sandText.copyWith(color: Shade.ink)),
                      ),
                      Text(measured(by, p), style: big(18, color: Shade.ink)),
                    ],
                  ),
                ),
            ]),
          ),
      ],
    ),
  );
}
