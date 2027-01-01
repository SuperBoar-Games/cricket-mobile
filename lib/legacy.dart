/// What stays of a franchise: its trophies, the records, and its place among the others.
library;

import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import 'chronicle.dart';
import 'cup.dart';
import 'frame.dart';
import 'gullyverse.dart';
import 'models.dart';
import 'motion.dart';
import 'scene.dart';
import 'session.dart';
import 'statistics.dart';
import 'theme.dart';
import 'verse_news.dart';
import 'widgets.dart';

/// A crown of Immortal, dark until it is won.
class Crown extends StatelessWidget {
  const Crown(this.won, {super.key, required this.size});
  final bool won;
  final double size;

  static const gold = 'assets/map/crown.webp';

  @override
  Widget build(BuildContext context) => Image.asset(
    won ? gold : 'assets/map/crown_open.webp',
    width: size,
    height: size * 112 / 120,
    filterQuality: FilterQuality.medium,
    semanticLabel: won ? 'Crown won' : 'Crown not won yet',
  );
}

String placeText(int rank) => switch (rank) {
  1 => '1st',
  2 => '2nd',
  3 => '3rd',
  _ => '${rank}th',
};

/// On the sand: what was won on boards, the places reached over the years, and the way to the rest.
List<Widget> legacy(BuildContext context, Verse v) {
  final placed = [...v.career.tournaments.reversed.where((t) => t.finishedAt != null && t.status != 'closed' && t.rank != null)];
  final frame = Frame.of(context);
  SandRow way(String title, IconData sign, Widget page, {bool last = false}) =>
      SandRow(title, lead: Disc(Icon(sign)), onTap: () => open<void>(context, page), last: last);
  return [
    const SizedBox(height: 14),
    Shelf(v.world, v.career),
    if (v.career.honours case final honours when honours.isNotEmpty)
      SandPart('Manager honours', [for (final h in honours) SandRow(h.name, about: h.earnedFor, last: h == honours.last)]),
    if (placed.isNotEmpty) _Places(placed, v.open),
    const SizedBox(height: 16),
    SandCard([
      way('Chronicle', Icons.menu_book, ChroniclePage(verse: v)),
      way('News', Icons.article, const NewsPage()),
      way('Rivals', Icons.swap_horiz, const RivalsPage()),
      way('Records', Icons.star, RecordsPage(v.world)),
      way('Hall of fame', Icons.emoji_events, HallOfFamePage(v.world), last: true),
    ]),
    if (placed.isEmpty) ...[
      const SizedBox(height: 16),
      Nothing(
        'No tournament finished yet',
        'Your place in each of them is kept here.',
        trophy: true,
        button: frame == null ? null : 'To Glory',
        go: frame == null ? null : () => frame.verse(0),
      ),
    ],
  ];
}

/// The crowns of the regions, those to come in outline, and the cups of the titles in Glory.
class Shelf extends StatelessWidget {
  const Shelf(this.world, this.career, {super.key});
  final World world;
  final Career career;

  @override
  Widget build(BuildContext context) {
    final regions = world.regions, crowns = career.crowns, large = largeText(context);
    final cups = [
      ...career.tournaments.where((t) => t.champion && const {'division', 'champions'}.contains(t.kind)),
    ];
    Widget board(String title, String? aside, List<Widget> prizes) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: big(21, color: Shade.cream)),
              ),
            ),
            if (aside != null) Text(aside, style: seaText),
          ],
        ),
        const SizedBox(height: 8),
        Grid(columns: large ? 2 : 4, children: prizes),
      ],
    );
    Widget prize(Widget picture, String name, String about, {VoidCallback? onTap}) => MergeSemantics(
      child: Semantics(
        button: onTap != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            children: [
              SizedBox(height: 52, child: Center(child: picture)),
              const SizedBox(height: 4),
              Text(
                name,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, height: 1.2, fontWeight: FontWeight.w600, color: Shade.cream),
              ),
              Text(about, textAlign: TextAlign.center, style: seaText.copyWith(fontSize: 12.5, height: 1.25)),
            ],
          ),
        ),
      ),
    );
    Widget cup(bool won) => ExcludeSemantics(
      child: CustomPaint(
        size: const Size(78, 50.7),
        painter: Trophy.gold(won: won),
      ),
    );
    return RepaintBoundary(
      child: Night(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 18,
          children: [
            board('Crowns', '${crowns.length} of ${regions.length}', [
              for (final r in regions) prize(Crown(crowns.contains(r.id), size: 54), r.crown, r.name),
            ]),
            board('Trophies', cups.isEmpty ? null : '${cups.length}', [
              if (cups.isEmpty) prize(cup(false), 'None yet', 'Win your division'),
              for (final t in cups)
                prize(
                  cup(true),
                  t.kind == 'champions' ? 'Champions League' : 'Division ${t.division}',
                  'Season ${t.cycle}',
                  onTap: () => open<void>(context, CupPage(CupLink(t.cup))).ignore(),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}

/// One stop for each tournament, the higher the better its place: as many as fit, the latest at the right, and the earlier
/// ones by a button.
class _Places extends StatefulWidget {
  const _Places(this.all, this.open);

  /// The earliest first.
  final List<Tournament> all;
  final void Function(int cup) open;

  @override
  State<_Places> createState() => _PlacesState();
}

class _PlacesState extends State<_Places> {
  /// How many later ones are out of sight.
  int _later = 0;

  /// The lowest place the line has room for at least, so that a second place is not drawn as a last one.
  static const _least = 4, _high = 92.0, _stop = 42.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final all = widget.all, large = largeText(context);
      final fit = min(all.length, max(1, (box.maxWidth - 2 * SandCard.margin) ~/ (large ? 144 : 100)));
      final later = min(_later, all.length - fit), first = all.length - fit - later;
      final lowest = all.fold(_least, (n, t) => max(n, t.rank!));
      double down(Tournament t) => _stop / 2 + (_high - _stop) * (t.rank! - 1) / (lowest - 1);
      final shown = all.sublist(first, first + fit);
      Widget turn(String name, IconData sign, int? to) => IconButton(
        style: IconButton.styleFrom(
          backgroundColor: Shade.box,
          foregroundColor: Shade.cream,
          disabledBackgroundColor: Shade.ink.withValues(alpha: 0.16),
          disabledForegroundColor: Shade.onSand,
          fixedSize: const Size.square(40),
          padding: EdgeInsets.zero,
        ),
        tooltip: name,
        onPressed: to == null ? null : () => setState(() => _later = to),
        icon: Icon(sign, size: 26),
      );
      return SandPart(
        'Your places',
        aside: fit == all.length
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${first + 1} to ${first + fit} of ${all.length}'),
                  const SizedBox(width: 6),
                  turn('Earlier tournaments', Icons.chevron_left_rounded, first == 0 ? null : later + min(fit, first)),
                  turn('Later tournaments', Icons.chevron_right_rounded, later == 0 ? null : max(0, later - fit)),
                ],
              ),
        [
          LayoutBuilder(
            builder: (context, room) {
              final each = room.maxWidth / fit;
              return CustomPaint(
                painter: _Line([
                  for (final (i, t) in all.indexed)
                    if (i >= first - 1 && i <= first + fit) Offset((i - first + 0.5) * each, down(t)),
                ]),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [for (final t in shown) SizedBox(width: each, child: _place(t, down(t) - _stop / 2))],
                ),
              );
            },
          ),
        ],
      );
    },
  );

  /// The room of some campaigns is closed for good.
  static bool _opens(Tournament t) => t.j['canViewCampaign'] != false;

  Widget _place(Tournament t, double down) => MergeSemantics(
    child: Semantics(
      button: _opens(t),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _opens(t) ? () => widget.open(t.cup) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Column(
            children: [
              SizedBox(
                height: _high,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: EdgeInsets.only(top: down),
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: t.champion ? Shade.gold : Shade.box, shape: BoxShape.circle),
                      child: SizedBox.square(
                        dimension: _stop,
                        child: Center(
                          child: Text(
                            placeText(t.rank!),
                            textScaler: TextScaler.noScaling,
                            style: big(17, color: t.champion ? Shade.dark : Shade.cream, height: 1),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                t.kind == 'division' ? 'Division ${t.division}' : t.name,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, height: 1.2, fontWeight: FontWeight.w600, color: Shade.ink),
              ),
              Text(
                [
                  if (t.recruitment case final how?)
                    how == 'draft' ? 'Player draft' : 'Auction'
                  else if (t.difficulty != null)
                    levels[t.difficulty]!
                  else
                    'Season ${t.cycle}',
                  'Won ${t.won} of ${t.played}',
                  if (t.nextDivision case final next? when t.division != null && next != t.division)
                    next < t.division! ? 'Went up' : 'Went down',
                ].join('\n'),
                textAlign: TextAlign.center,
                style: sandText.copyWith(fontSize: 13, height: 1.3),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// From stop to stop, also to those beyond the edges.
class _Line extends CustomPainter {
  const _Line(this.stops);
  final List<Offset> stops;

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..clipRect(Offset.zero & size)
    ..drawPath(
      Path()..addPolygon(stops, false),
      Paint()
        ..color = const Color(0xffa08a6c)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeJoin = StrokeJoin.round,
    );

  @override
  bool shouldRepaint(_Line old) => !listEquals(old.stops, stops);
}

// ---------- Long lists ----------

/// A list the server gives in pages, the latest first. [list] names the entries, and the older ones are asked for at the end.
class Paged extends StatelessWidget {
  const Paged(
    this.path,
    this.list,
    this.parts, {
    super.key,
    required this.loading,
    this.sand = false,
    this.more = 'Show older',
    this.foot = const [],
  });
  final String path, list, more;
  final Loading loading;
  final List<Widget> Function(BuildContext context, List<Json> pages) parts;

  /// After the way to the older ones.
  final List<Widget> foot;

  /// Its rows lie on the sand, or else its cards on the ground of the page.
  final bool sand;

  @override
  Widget build(BuildContext context) => Fetch(
    path,
    loading: loading,
    around: sand ? (blank) => Beach(child: blank) : null,
    (context, answer, again) => _Pages(this, answer, again, key: ValueKey((answer[list] as List).firstOrNull?['id'])),
  );
}

class _Pages extends StatefulWidget {
  const _Pages(this.of, this.first, this.again, {super.key});
  final Paged of;
  final Json first;
  final Future<void> Function() again;

  @override
  State<_Pages> createState() => _PagesState();
}

class _PagesState extends State<_Pages> {
  final _older = <Json>[];

  Future<void> _ask() async {
    final path = widget.of.path, last = ([widget.first, ..._older].last[widget.of.list] as List).last['id'];
    final Json answer = await context.session.api.call(
      'GET',
      '$path${path.contains('?') ? '&' : '?'}before=${Uri.encodeQueryComponent('$last')}',
    );
    if (mounted) setState(() => _older.add(answer));
  }

  @override
  Widget build(BuildContext context) {
    final pages = [widget.first, ..._older];
    final parts = [
      ...widget.of.parts(context, pages),
      if (pages.last['more']) ...[if (widget.of.sand) const SizedBox(height: 16), Go(widget.of.more, _ask, primary: false)],
      ...widget.of.foot,
    ];
    if (widget.of.sand) return SandList(widget.of.path, parts, refresh: widget.again);
    final padding = listed(context).copyWith(top: 16);
    return Pull(
      widget.again,
      child: switch (parts.lastOrNull) {
        final Nothing nothing => EmptyList(nothing, rows: parts.sublist(0, parts.length - 1), padding: padding, gap: 12),
        _ => ListView.separated(
          padding: padding,
          itemCount: parts.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, i) => Arrive(widget.of.path, i, child: parts[i]),
        ),
      },
    );
  }
}

// ---------- The hall of fame ----------

/// Every franchise in the server's order: the first three on rocks, and all of them in a list. For Glory, or for Immortal at one
/// difficulty and in one year.
class HallOfFamePage extends StatefulWidget {
  const HallOfFamePage(this.world, {super.key});
  final World world;

  @override
  State<HallOfFamePage> createState() => _HallOfFamePageState();
}

class _HallOfFamePageState extends State<HallOfFamePage> {
  World get world => widget.world;

  /// Null for Glory.
  String? _level;

  /// Null for all time.
  int? _year;

  @override
  Widget build(BuildContext context) {
    final level = _level, now = DateTime.now().toUtc().year;
    final query = Uri(queryParameters: {'difficulty': ?level, if (level != null && _year != null) 'year': '$_year'}).query;
    final picks = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Pick<String?>(
            level,
            {null: 'Glory', for (final d in world.difficulties) d: 'Immortal · ${levels[d] ?? d}'},
            (d) => setState(() => _level = d),
            label: 'Competition',
          ),
          if (level != null)
            Pick<int?>(
              _year,
              {
                null: 'All time',
                for (final y in [now, now - 1]) y: '$y',
              },
              (y) => setState(() => _year = y),
              label: 'Season',
            ),
        ],
      ),
    );
    return ScenePage(
      title: 'Hall of fame',
      body: Fetch(
        key: ValueKey(query),
        '/v1/gullyverse/franchises${query.isEmpty ? '' : '?$query'}',
        loading: Podium.loading(context, 'Opening the hall of fame', Pale.table, above: 0),
        around: (blank) => Beach(above: picks, child: blank),
        (context, answer, again) {
          final all = (answer['franchises'] as List).cast<Json>(), rocks = all.isNotEmpty && !largeText(context);
          return Coast(
            'hall $query',
            refresh: again,
            high: rocks ? Podium.high(context) + (level == null ? 90 : 170) : double.infinity,
            scene: (context, room) => Column(
              children: [
                picks,
                if (rocks)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Podium('hall $query', [for (final (i, f) in all.take(3).indexed) _best(context, i + 1, f)], room.width),
                  )
                else
                  const SizedBox(height: 18),
              ],
            ),
            sand: [const SizedBox(height: 8), if (all.isEmpty) const Nothing('Nobody here yet', 'The best franchises of the Gullyverse.')],
            rest: [
              if (all.isNotEmpty)
                FigureTable('', level == null ? _glory : _immortal, above: 0, [for (final (i, f) in all.indexed) _row(context, i + 1, f)]),
            ],
          );
        },
      ),
    );
  }

  /// What [f] did at the chosen difficulty.
  int _done(Json f, String key) => (f['tiers'] as List).cast<Json>().where((t) => t['difficulty'] == _level).firstOrNull?[key] ?? 0;

  static String _reached(Json f) =>
      [if (f['championsLeagues'] > 0) count(f['championsLeagues'], 'Champions League'), count(f['won'], 'win')].join('\n');

  Best _best(BuildContext context, int rank, Json f) {
    final level = _level, figure = level == null ? 'Division ${f['division']}' : count(_done(f, 'crowns'), 'crown');
    final about = level == null ? _reached(f) : levels[level] ?? level;
    return Best(
      rank: rank,
      shirt: (size) => Shirt(f['jersey'], f['emblem'], size: size),
      figure: figure,
      name: f['name'],
      about: about,
      label: '${f['name']}, $figure${level == null ? ' in Glory' : ''}, $about',
      onTap: () => _show(context, f),
    );
  }

  /// In the order that decides the place.
  static const Columns _glory = [('Division', 58), ('Leagues', 56), ('Wins', 42)];
  static const Columns _immortal = [('Finals', 48), ('Crowns', 54), ('Legends', 58)];

  Widget _row(BuildContext context, int place, Json f) {
    final glory = _level == null;
    final int titles = f['divisionTitles'] ?? 0, promotions = f['promotions'] ?? 0;
    return FigureRow(
      f['name'],
      glory ? _glory : _immortal,
      glory
          ? ['${f['division']}', '${f['championsLeagues']}', '${f['won']}']
          : [
              for (final key in const ['lastTournamentsWon', 'crowns', 'legendsBeaten']) '${_done(f, key)}',
            ],
      main: glory ? 2 : 1,
      lines: 3,
      about: [
        f['you'] ? 'Yours' : f['manager'],
        if (glory && titles > 0) count(titles, 'division title'),
        if (glory && promotions > 0) count(promotions, 'promotion'),
      ].join(', '),
      lead: Ranked(place, Shirt(f['jersey'], f['emblem'], size: 40)),
      own: f['you'],
      onTap: () => _show(context, f),
    );
  }

  void _show(BuildContext context, Json f) => openSheet<void>(
    context,
    Sheet(f['name'], [
      Text('${f['title']}, from ${world.region(f['region'])?.name}. Managed by ${f['manager']}.', style: seaText),
      Text('Glory', style: big(20)),
      Facts([
        ('Division', '${f['division']}'),
        ('Best division', '${f['bestDivision']}'),
        ('Matches', '${f['played']}'),
        ('Won', '${f['won']}'),
        ('Champions Leagues', '${f['championsLeagues']}'),
        ('Division titles', '${f['divisionTitles'] ?? '—'}'),
        ('Promotions', '${f['promotions'] ?? '—'}'),
        ('Match win rate', f['winPercent'] == null ? '—' : '${f['winPercent']}%'),
        ('Last division NRR', (f['lastDivisionRate'] as num?)?.toStringAsFixed(3) ?? '—'),
      ]),
      Text('Immortal', style: big(20)),
      Facts([('Crowns', '${f['crowns']} of ${world.regions.length}'), ('Legends beaten', '${f['legendsBeaten']}')], columns: 2),
      for (final t in (f['tiers'] as List).cast<Json>())
        if (t['attempts'] > 0)
          Text(
            '${levels[t['difficulty']]}: ${count(t['attempts'], 'campaign')}, won ${t['won']} of ${count(t['played'], 'match', 'matches')}, '
            '${count(t['crowns'], 'crown')}'
            '${t['unbeaten'] > 0 ? ', ${t['unbeaten']} without a defeat' : ''}'
            '${t['lastTournamentsWon'] > 0 ? ', the last tournament won' : ''}',
            style: seaText,
          ),
    ]),
  ).ignore();
}

// ---------- Records ----------

/// Those of Glory are everybody's, those of Immortal your own at each difficulty.
class RecordsPage extends StatelessWidget {
  const RecordsPage(this.world, {super.key});
  final World world;

  @override
  Widget build(BuildContext context) => ScenePage.parts({
    'Glory': const _Records('glory', nothing: 'They begin with the first tournament that is over.'),
    'Immortal': _Own(world.difficulties),
  }, title: 'Records');
}

class _Own extends StatefulWidget {
  const _Own(this.difficulties);
  final List<String> difficulties;

  @override
  State<_Own> createState() => _OwnState();
}

class _OwnState extends State<_Own> with AutomaticKeepAliveClientMixin {
  late String _level = widget.difficulties.first;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return _Records(
      'immortal&difficulty=$_level',
      nothing: 'Finish a campaign at this difficulty first.',
      above: Pick(_level, {for (final d in widget.difficulties) d: levels[d] ?? d}, (d) => setState(() => _level = d)),
    );
  }
}

/// The best with the bat on rocks, and below them the other records, five of each kind of tournament until all are asked for.
class _Records extends StatefulWidget {
  const _Records(this.of, {required this.nothing, this.above});
  final String of, nothing;
  final Widget? above;

  @override
  State<_Records> createState() => _RecordsState();
}

/// Those who share a record.
typedef _Shared = List<Json>;

class _RecordsState extends State<_Records> {
  final _whole = <String>{};

  static const _figure = ('Figure', 92.0), _first = 5, _named = 3;

  /// The titles of the server.
  static const _rocks = ['Most runs (Orange Cap)', 'Highest score', 'Longest six'];
  static const _kinds = {
    'division': 'Divisions',
    'champions': 'Champions League',
    'region': 'Regions',
    'immortality': 'The last tournament',
  };
  static const _phases = {'qualifier': 'qualifiers', 'group': 'groups', 'quarter': 'quarterfinals', 'semi': 'semifinals', 'final': 'final'};

  @override
  Widget build(BuildContext context) {
    final path = '/v1/gullyverse/records?mode=${widget.of}', above = widget.above;
    final pick = above == null ? null : Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: above);
    return Fetch(
      key: ValueKey(path),
      path,
      loading: Podium.loading(context, 'Loading the records', Pale.table),
      around: (blank) => Beach(above: pick, child: blank),
      (context, answer, again) {
        final formats = [for (final Json f in answer['formats'] as List) (name: _nameOf(f), all: _share((f['records'] as List).cast()))];
        final best = formats.isEmpty
            ? const <_Shared>[]
            : [for (final title in _rocks) ...formats.first.all.where((s) => s.first['title'] == title)].take(3).toList();
        // Large words have no room on the rocks.
        final rocks = best.isNotEmpty && !largeText(context);
        return Coast(
          path,
          refresh: again,
          high: rocks ? 12 + Podium.high(context) + (pick == null ? 0 : 56) : double.infinity,
          scene: (context, room) => Column(
            children: [
              ?pick,
              if (rocks)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Podium(path, title: '${formats.first.name}: batting', [
                    for (final (i, s) in best.indexed) _onRock(context, i + 1, s),
                  ], room.width),
                )
              else
                const SizedBox(height: 18),
            ],
          ),
          sand: [const SizedBox(height: 8), if (formats.isEmpty) Nothing('No records yet', widget.nothing)],
          rest: [
            for (final f in formats) ..._list(context, f.name, [...f.all.where((s) => !rocks || !best.contains(s))]),
          ],
        );
      },
    );
  }

  static String _nameOf(Json f) => '${_kinds[f['kind']]}${f['phase'] == null ? '' : ', ${_phases[f['phase']]}'}';

  static List<_Shared> _share(List<Json> records) {
    final rows = <(Object?, Object?), _Shared>{};
    for (final r in records) {
      (rows[(r['title'], r['text'])] ??= []).add(r);
    }
    return [...rows.values];
  }

  static String _holders(Json r) => (r['players'] as List).map((p) => p['name']).join(' and ');

  static Widget _shirt(Json r, double size) => Shirt(r['jersey'] ?? '', r['emblem'], size: size);

  void _open(Json r) => open<void>(context, CupPage(CupLink(r['cup']))).ignore();

  Best _onRock(BuildContext context, int place, _Shared same) {
    final r = same.first, title = (r['title'] as String).replaceFirst(RegExp(r' \(.*\)$'), '');
    final about = same.length > 1 ? 'Shared by ${same.length}' : _holders(r);
    return Best(
      rank: place,
      ranked: false,
      shirt: (size) => _shirt(r, size),
      figure: r['text'],
      name: title,
      about: about,
      label: '$title, ${r['text']}, $about',
      onTap: () => _open(r),
    );
  }

  List<Widget> _list(BuildContext context, String name, List<_Shared> all) => [
    if (all.isNotEmpty)
      FigureTable(
        name,
        const [_figure],
        [
          for (final same in _whole.contains(name) ? all : all.take(_first))
            FigureRow(
              '${same.first['title']}${same.length > 1 ? ', shared' : ''}',
              const [_figure],
              // "178 from 80 balls"
              [(same.first['text'] as String).replaceFirstMapped(RegExp(r' from (\d+) balls?$'), (m) => ' (${m[1]})')],
              main: 0,
              about: same.length > 1
                  ? '${same.take(_named).map((r) => _holders(r).isEmpty ? r['teamName'] : _holders(r)).join(', ')}'
                        '${same.length > _named ? ' and ${same.length - _named} more' : ''}'
                  : [
                      if (_holders(same.first).isNotEmpty) _holders(same.first),
                      '${same.first['teamName']}, ${same.first['name']}',
                    ].join('\n'),
              lines: 4,
              lead: _shirt(same.first, 40),
              onTap: () => _open(same.first),
            ),
        ],
      ),
    if (all.length > _first && !_whole.contains(name))
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: FilledButton(
          style: secondOnSand,
          onPressed: () => setState(() => _whole.add(name)),
          child: Text('All ${all.length} records', semanticsLabel: '$name: all ${all.length} records'),
        ),
      ),
  ];
}
