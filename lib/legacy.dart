/// What stays of a franchise: its trophies, its chronicle, the records, and its place among the others.
library;

import 'package:material_ui/material_ui.dart';

import 'cup.dart';
import 'frame.dart';
import 'gullyverse.dart';
import 'models.dart';
import 'motion.dart';
import 'pages.dart';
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

/// "today" or "14 Dec 2026", in a sentence.
String _day(BuildContext context, DateTime at) => dayText(context, at).replaceFirstMapped(RegExp('^(To|Yes)'), (m) => m[0]!.toLowerCase());

/// On the sand: the titles, the crowns and every tournament played, and the way to the rest.
List<Widget> legacy(BuildContext context, Verse v) {
  final f = v.career.franchise!, all = v.career.tournaments, taken = [...v.world.regions.where((r) => v.career.crowns.contains(r.id))];
  final won = [...all.where((t) => t.champion)], over = [...all.where((t) => t.finishedAt != null || t.status == 'closed')];
  SandRow way(String title, Widget page, {bool last = false}) => SandRow(title, onTap: () => open<void>(context, page), last: last);
  return [
    SandPart('Titles', aside: won.isEmpty ? null : Text('${won.length}'), [
      if (won.isEmpty) const SandLine(last: true, child: Text('No title won yet.', style: sandText)),
      for (final t in won)
        SandRow(
          v.world.region(t.region)?.crown ?? 'Champions',
          about: [
            '${t.name}${t.difficulty == null ? '' : ', ${levels[t.difficulty]!.toLowerCase()}'}',
            'Won ${t.won} of ${count(t.played, 'match', 'matches')}, ${_day(context, t.finishedAt!)}',
            if (t.best != null) 'Best player: ${t.best}',
          ].join('\n'),
          lead: Shirt(f.jersey, f.emblem, size: 56),
          onTap: () => v.open(t.cup),
          last: t == won.last,
        ),
    ]),
    SandPart('Your story', [
      way('Chronicle', const ChroniclePage()),
      way('News', const NewsPage()),
      way('Rivals', const RivalsPage(), last: true),
    ]),
    SandPart('The Gullyverse', [way('Hall of fame', HallOfFamePage(v.world)), way('Records', RecordsPage(v.world), last: true)]),
    if (taken.isNotEmpty)
      SandPart('Crowns', aside: Text('${taken.length} of ${v.world.regions.length}'), [
        for (final r in taken) SandRow(r.crown, about: r.name, lead: const Crown(true, size: 36), last: r == taken.last),
      ]),
    if (over.isNotEmpty)
      SandPart('Tournaments', aside: Text('${over.length}'), [
        for (final t in over)
          SandRow(
            t.name,
            onTap: () => v.open(t.cup),
            about: t.status == 'closed'
                ? 'Cancelled'
                : [
                    if (t.difficulty != null) levels[t.difficulty]! else 'Season ${t.cycle}',
                    'won ${t.won} of ${t.played}',
                    if (t.nextDivision case final next? when next != t.division) next < t.division! ? 'went up' : 'went down',
                  ].join(', '),
            end: t.rank == null ? null : Text(placeText(t.rank!), style: big(20)),
            last: t == over.last,
          ),
      ]),
  ];
}

// ---------- Long lists ----------

/// A list the server gives in pages, the latest first. [list] names the entries, and the older ones are asked for at the end.
class Paged extends StatelessWidget {
  const Paged(this.path, this.list, this.parts, {super.key, this.sand = false});
  final String path, list;
  final List<Widget> Function(BuildContext context, List<Json> pages) parts;

  /// Its rows lie on the sand, or else its cards on the ground of the page.
  final bool sand;

  @override
  Widget build(BuildContext context) => Fetch(
    path,
    version: Visit.of(context),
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
      if (pages.last['more']) ...[if (widget.of.sand) const SizedBox(height: 16), Go('Show older', _ask, primary: false)],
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

// ---------- The chronicle ----------

class ChroniclePage extends StatelessWidget {
  const ChroniclePage({super.key});

  @override
  Widget build(BuildContext context) => ScenePage(
    title: 'Chronicle',
    body: Paged('/v1/gullyverse/chronicle', 'events', sand: true, (context, pages) {
      final days = <String, List<Json>>{};
      for (final page in pages) {
        for (final Json e in page['events'] as List) {
          days.putIfAbsent(dayText(context, DateTime.parse(e['at']).toLocal()), () => []).add(e);
        }
      }
      return [
        if (days.isEmpty) const Nothing('Nothing has happened yet', null),
        for (final MapEntry(key: day, value: events) in days.entries)
          SandPart(day, [for (final e in events) _event(context, e, last: e == events.last)]),
      ];
    }),
  );

  static const _marks = {
    'founded': Icons.flag,
    'auctionStarted': Icons.gavel,
    'campaignStarted': Icons.sailing,
    'championsDrawn': Icons.shuffle,
    'matchPlayed': Icons.sports_cricket,
    'legendBeaten': Icons.star,
    'milestone': Icons.star,
    'injury': Icons.healing,
    'training': Icons.fitness_center,
    'promoted': Icons.arrow_upward,
    'relegated': Icons.arrow_downward,
    'divisionWon': Icons.emoji_events,
    'qualified': Icons.check,
    'championsWon': Icons.emoji_events,
    'retired': Icons.logout,
    'cupCompleted': Icons.done_all,
  };

  static Widget _event(BuildContext context, Json e, {required bool last}) {
    final String kind = e['kind'];
    final large = largeText(context), time = Text(timeText(context, DateTime.parse(e['at']).toLocal()), style: sandText);
    return CustomPaint(
      painter: last ? null : const Onward(),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            if (kind == 'crownWon' || kind == 'immortalityWon')
              const Disc(ExcludeSemantics(child: Crown(true, size: 26)))
            else
              Disc(Icon(_marks[kind] ?? Icons.menu_book), won: const {'divisionWon', 'championsWon', 'legendBeaten'}.contains(kind)),
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e['detail'], style: const TextStyle(fontSize: 15, height: 1.35)),
                    if (large) time,
                  ],
                ),
              ),
            ),
            if (!large) Padding(padding: const EdgeInsets.only(top: 8), child: time),
          ],
        ),
      ),
    );
  }
}

// ---------- The hall of fame ----------

/// Every franchise in the server's order: the first three on rocks, and all of them in a list.
class HallOfFamePage extends StatelessWidget {
  const HallOfFamePage(this.world, {super.key});
  final World world;

  @override
  Widget build(BuildContext context) => ScenePage(
    title: 'Hall of fame',
    body: Fetch('/v1/gullyverse/franchises', version: Visit.of(context), around: (blank) => Beach(child: blank), (context, answer, again) {
      final all = (answer['franchises'] as List).cast<Json>(), rocks = all.isNotEmpty && !largeText(context);
      return Coast(
        'hall',
        refresh: again,
        high: rocks ? Podium.high(context) : double.infinity,
        scene: (context, room) => rocks
            ? Podium('hall', [
                for (final (i, f) in all.take(3).indexed)
                  (
                    rank: i + 1,
                    jersey: f['jersey'],
                    emblem: f['emblem'],
                    figure: 'Division ${f['division']}',
                    name: f['name'],
                    label: '${f['name']}, Division ${f['division']}',
                    onTap: () => _show(context, f),
                  ),
              ], room.width)
            : const SizedBox(height: 18),
        sand: [const SizedBox(height: 8), if (all.isEmpty) const Nothing('Nobody here yet', 'The best franchises of the Gullyverse.')],
        rest: [
          if (all.isNotEmpty) FigureTable('', _columns, above: 0, [for (final (i, f) in all.indexed) _row(context, i + 1, f)]),
        ],
      );
    }),
  );

  static const Columns _columns = [('Division', 58), ('Crowns', 56), ('Titles', 48)];

  Widget _row(BuildContext context, int place, Json f) => FigureRow(
    f['name'],
    _columns,
    ['${f['division']}', '${f['crowns']}', '${f['titles']}'],
    about: f['you'] ? 'Yours' : f['manager'],
    lead: Ranked(place, Shirt(f['jersey'], f['emblem'], size: 40)),
    own: f['you'],
    onTap: () => _show(context, f),
  );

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
        ('All titles', '${f['titles']}'),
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

class _Records extends StatelessWidget {
  const _Records(this.of, {required this.nothing, this.above});
  final String of, nothing;
  final Widget? above;

  static const _figure = ('Figure', 92.0);
  static const _kinds = {
    'division': 'Divisions',
    'champions': 'Champions League',
    'region': 'Regions',
    'immortality': 'The last tournament',
  };
  static const _phases = {'qualifier': 'qualifiers', 'group': 'groups', 'quarter': 'quarterfinals', 'semi': 'semifinals', 'final': 'final'};

  @override
  Widget build(BuildContext context) => Listed(key: ValueKey(of), '/v1/gullyverse/records?mode=$of', _formats, above: above);

  List<Widget> _formats(BuildContext context, Json answer) {
    final formats = (answer['formats'] as List).cast<Json>();
    return [
      if (formats.isEmpty) Nothing('No records yet', nothing),
      for (final f in formats) ...[
        FigureTable(
          '${_kinds[f['kind']]}${f['phase'] == null ? '' : ', ${_phases[f['phase']]}'}',
          const [_figure],
          [
            for (final r in (f['records'] as List).cast<Json>())
              FigureRow(
                r['title'],
                const [_figure],
                [r['text']],
                about: [
                  if ((r['players'] as List).isNotEmpty) (r['players'] as List).map((p) => p['name']).join(' and '),
                  '${r['teamName']}, ${r['name']}',
                ].join('\n'),
                lines: 4,
                onTap: () => open<void>(context, CupPage(CupLink(r['cup']))),
              ),
          ],
        ),
      ],
    ];
  }
}
