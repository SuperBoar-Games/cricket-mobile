/// Players: a row, a sheet with everything about one, and the pool of an auction.
library;

import 'package:material_ui/material_ui.dart';

import 'career.dart';
import 'compare.dart';
import 'models.dart';
import 'motion.dart';
import 'room.dart';
import 'scene.dart';
import 'sections.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

typedef Rated = (String, num);

List<Rated> batRatings(Player p) => [
  ('Timing', p.bat['timing']),
  ('Power', p.bat['power']),
  ('v pace', p.bat['pace']),
  ('v spin', p.bat['spin']),
  ('Rotation', p.bat['rotation']),
  ('Defence', p.bat['defence']),
];

List<Rated> bowlRatings(Player p) => [
  for (final (label, key) in [
    ...p.spins
        ? const [('Turn', 'turn'), ('Flight', 'flight'), ('Drift', 'drift')]
        : const [('Pace', 'pace'), ('Swing', 'swing'), ('Seam', 'seam')],
    ('Control', 'control'),
    ('Variations', 'variations'),
    ('Threat', 'wicketThreat'),
  ])
    (label, p.bowl![key] ?? 0),
];

/// Ratings from 0 to 100, three in a row, each with its bar.
class Ratings extends StatelessWidget {
  const Ratings(this.title, this.rows, {super.key});

  /// Null where nothing else stands beside them.
  final String? title;
  final List<Rated> rows;

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme, soft = colours.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        if (title != null)
          Text(
            title!,
            style: small.copyWith(color: soft, fontWeight: FontWeight.w600),
          ),
        Grid(
          columns: switch (MediaQuery.textScalerOf(context).scale(10)) {
            > 18 => 1,
            > 13 => 2,
            _ => 3,
          },
          gap: 12,
          children: [
            for (final (label, value) in rows)
              Column(
                spacing: 3,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: small.copyWith(color: soft, height: 1.2),
                        ),
                      ),
                      Text('${value.round()}', style: big(19, color: colours.onSurface)),
                    ],
                  ),
                  LinearProgressIndicator(value: value / 100),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

/// Who a player is: the same words on the block and in the sheet.
class PlayerHead extends StatelessWidget {
  const PlayerHead(this.player, {super.key, this.onTap, this.brief = false});
  final Player player;

  /// Without how the player bats and bowls.
  final bool brief;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = player, colours = Theme.of(context).colorScheme, large = largeText(context);
    final about = [
      p.leftHanded ? 'Left-hand bat' : 'Right-hand bat',
      if (p.plays.isNotEmpty) p.plays.toLowerCase(),
      if (p.bowl != null) '${p.bowl!['leftArm'] ? 'left' : 'right'}-arm ${p.bowl!['type']}',
      if (p.phase.isNotEmpty) 'best in the ${p.phase.toLowerCase()}',
    ].join(', ');
    return InkWell(
      onTap: onTap,
      child: Row(
        spacing: 14,
        children: [
          RoleDisc(p.kind, size: large ? 48 : 68),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text.rich(
                  TextSpan(
                    text: p.name,
                    children: [
                      if (p.shirt != null && !brief)
                        TextSpan(
                          text: '  #${p.shirt}',
                          style: big(16, color: colours.onSurfaceVariant),
                        ),
                    ],
                  ),
                  style: big(large ? 23 : 30, color: colours.onSurface, height: 1.05),
                ),
                Text(
                  '${roleText(p)}, ${p.age}, ${p.nation}',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: colours.onSurface),
                ),
                Text(
                  '${p.capped ? 'Capped' : 'Uncapped'}${p.overseas ? ', overseas' : ''}, form ${(p.details['form'] as num).toStringAsFixed(1)}',
                  style: small.copyWith(color: colours.onSurface),
                ),
                if (!brief) Text(about, style: small.copyWith(color: colours.onSurfaceVariant)),
              ],
            ),
          ),
          if (onTap != null && !large) Icon(Icons.chevron_right, color: colours.onSurface),
        ],
      ),
    );
  }
}

void showPlayer(BuildContext context, Player player) => openSheet<void>(context, OnSea(child: _PlayerSheet(player))).ignore();

class _PlayerSheet extends StatelessWidget {
  const _PlayerSheet(this.player);
  final Player player;

  @override
  Widget build(BuildContext context) {
    final p = player, career = p.career;
    final Json? bat = career?['batting'], bowl = career?['bowling'];
    final recent = (career?['form'] as List?) ?? const [];
    final num? india = p.details['conditions']?['indianConditionsAdaptability'];
    String one(Object? n) => (n as num).toStringAsFixed(1);
    final person = [
      if (p.details['height'] case final num tall) 'Height ${tall.round()} cm',
      if (p.details['birthday'] case [final int month, final int day])
        'Birthday ${MaterialLocalizations.of(context).formatShortMonthDay(DateTime(2000, month, day))}',
    ];
    final batting = [Ratings('Batting ratings', batRatings(p))];
    final bowling = [if (p.bowl != null) Ratings(p.spins ? 'Spin bowling ratings' : 'Pace bowling ratings', bowlRatings(p))];
    final facts = [
      if (bat != null && bat['innings'] > 0)
        _Career('T20 batting', [
          ('Innings', '${bat['innings']}'),
          ('Runs', '${bat['runs']}'),
          ('Average', one(bat['average'])),
          ('Strike rate', one(bat['strikeRate'])),
          ('Highest', '${bat['best']}'),
          ('50s / 100s', '${bat['fifties']} / ${bat['hundreds']}'),
        ]),
      if (bowl != null && bowl['wickets'] > 0)
        _Career('T20 bowling', [
          ('Overs', '${bowl['overs']}'),
          ('Wickets', '${bowl['wickets']}'),
          ('Economy', one(bowl['economy'])),
          ('Average', one(bowl['average'])),
          ('Strike rate', one(bowl['strikeRate'])),
          ('Best', '${bowl['best']}'),
        ]),
    ];
    final parts = <Widget>[
      PlayerHead(p),
      Facts(
        [
          ('Base price', shortMoney(p.basePrice)),
          ('T20 matches', '${career?['matches'] ?? 0}'),
          if (p.overseas && india != null) ('In India', '${one(india)} / 10'),
        ],
        columns: p.overseas && india != null ? 3 : 2,
        color: Shade.dark2,
      ),
      if (recent.isNotEmpty || person.isNotEmpty)
        Text([if (recent.isNotEmpty) 'Last matches, latest first: ${recent.join(', ')}', ...person].join('\n'), style: small),
      if (p.role == 'Bowler') ...[...bowling, ...batting] else ...[...batting, ...bowling],
      Ratings('Fielding and mind', [
        ('Catching', p.details['fielding']['catching']),
        ('Ground', p.details['fielding']['ground']),
        ('Keeping', p.details['fielding']['keeping']),
        ('Composure', p.details['composure']),
        ('Leadership', p.details['leadership']),
      ]),
      if (p.role == 'Bowler') ...facts.reversed else ...facts,
      if (facts.isEmpty) const Text('No T20 record yet.', style: small),
      Give(FilledButton(style: second, onPressed: () => open<void>(context, CareerPage(p)), child: const Text('Matches in this game'))),
    ];
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.viewPaddingOf(context).bottom),
      itemCount: parts.length,
      separatorBuilder: (_, _) => const SizedBox(height: 20),
      itemBuilder: (_, i) => parts[i],
    );
  }
}

class _Career extends StatelessWidget {
  const _Career(this.title, this.rows);
  final String title;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      Text(title, style: small.copyWith(fontWeight: FontWeight.w600)),
      Facts(rows, color: Shade.dark2),
    ],
  );
}

/// What each part of the game brought a player, in a match or in all of them.
class PointsRow extends StatelessWidget {
  const PointsRow(this.name, this.points, {super.key, required this.shirt, required this.team, this.onTap});
  final String name;
  final Json points;

  /// The [shirt] shows the [team], and a screen reader says it.
  final Widget shirt;
  final String team;
  final VoidCallback? onTap;

  static const Columns columns = [('Batting', 56), ('Bowling', 60), ('Fielding', 60), ('Points', 52)];

  @override
  Widget build(BuildContext context) => FigureRow(
    name,
    columns,
    [
      for (final part in const ['batPoints', 'bowlPoints', 'fieldPoints', 'points']) '${(points[part] as num?)?.round() ?? ''}',
    ],
    main: 3,
    about: '',
    aboutLabel: team,
    lead: shirt,
    onTap: onTap,
  );
}

/// The one figure of a list that only says what players cost.
const Columns priced = [('Price', 84)];

class PlayerRow extends StatelessWidget {
  const PlayerRow(
    this.player, {
    super.key,
    this.columns = priced,
    required this.cells,
    this.main,
    this.lead,
    this.disc = true,
    this.tags = const [],
    this.about,
    this.lines = 1,
    this.more,
    this.after = const [],
    this.onTap,
    this.last = false,
  });

  PlayerRow.price(this.player, int? price, {super.key, this.about, this.lines = 1, this.tags = const [], this.after = const [], this.onTap})
    : columns = priced,
      cells = [price == null ? '' : shortMoney(price)],
      main = null,
      lead = null,
      disc = true,
      more = null,
      last = false;

  final Player player;
  final Columns columns;
  final List<String> cells;
  final int? main;

  /// Before the sign of the role.
  final Widget? lead;

  /// Shows the sign of the role. Without it [about] names the role.
  final bool disc;
  final List<Widget> tags;

  /// In place of the country and the age.
  final String? about;
  final int lines;

  /// Under the row.
  final Widget? more;
  final List<Widget> after;

  /// Without it the player opens.
  final VoidCallback? onTap;
  final bool last;

  static const _overseas = Icon(Icons.flight, size: 15, color: Shade.onSand, semanticLabel: 'Overseas');

  @override
  Widget build(BuildContext context) => FigureRow(
    player.name,
    columns,
    cells,
    main: main,
    lead: Row(mainAxisSize: MainAxisSize.min, children: [?lead, if (disc) RoleDisc(player.kind, size: 36)]),
    mark: player.overseas ? _overseas : null,
    tags: tags,
    about: about ?? '${player.nation}, ${player.age}',
    aboutLabel: [
      if (disc) roleText(player),
      if (about case final about? when about.isNotEmpty) about,
      player.nation,
      player.age,
    ].join(', '),
    lines: lines,
    more: more,
    after: after,
    last: last,
    onTap: onTap ?? () => showPlayer(context, player),
  );
}

/// [rows] under their [names], without the empty groups.
List<(String, List<T>)> groupsOf<T extends Object>(List<T> rows, List<String> names, int Function(T) groupOf) => [
  for (final (i, name) in names.indexed)
    if (rows.where((r) => groupOf(r) == i).toList() case final group when group.isNotEmpty) (name, group),
];

/// How many of each kind there are, with their icons.
class RoleCounts extends StatelessWidget {
  const RoleCounts(this.players, {super.key});
  final List<Player> players;

  static const _names = ['Batters', 'Keepers', 'All-round', 'Fast', 'Spin'];

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.6,
    child: Grid(
      columns: largeText(context) ? 3 : _names.length,
      children: [
        for (final (kind, name) in _names.indexed)
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                // Apart, so that a long name leaves the signs of one size.
                for (final part in [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      RoleDisc(kind, size: 36),
                      Text('${players.where((p) => p.kind == kind).length}', style: big(25)),
                    ],
                  ),
                  Text(name, softWrap: false, style: sandText.copyWith(fontSize: 13)),
                ])
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.topLeft, child: part),
              ],
            ),
          ),
      ],
    ),
  );
}

enum _List { coming, sold, unsold }

/// The players still to come, sold and unsold.
class PlayersPage extends StatefulWidget {
  const PlayersPage(this.room, {super.key});
  final Room room;

  @override
  State<PlayersPage> createState() => _PlayersPageState();
}

class _PlayersPageState extends State<PlayersPage> with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: _List.values.length, vsync: this)..addListener(() => setState(() {}));
  _List get _shown => _List.values[_tabs.index];
  final _finder = Finder('Price');

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.session, cup = widget.room.cup, lot = cup.auction;
    final results = {
      for (final r in cup.results)
        if (r.team != null) r.player: r,
    };
    final counts = {_List.coming: lot?.coming.length ?? 0, _List.sold: results.length, _List.unsold: lot?.unsold.length ?? 0};
    final ids = switch (_shown) {
      _List.coming => lot?.coming ?? const <String>[],
      _List.sold => results.keys,
      _List.unsold => lot?.unsold ?? const <String>[],
    };
    final sold = _shown == _List.sold;
    int price(Player p) => results[p.id]?.price ?? p.basePrice;
    final players = [
      for (final id in ids)
        if (session.players[id] case final p? when _finder.fits(p)) p,
    ]..sort((a, b) => sold && _finder.by == 'Price' && price(a) != price(b) ? price(b) - price(a) : _finder.order(a, b));
    final bySet = _shown == _List.coming && lot?.round == 0;
    final groups = bySet ? groupsOf(players, session.sets, (p) => p.set) : groupsOf(players, Player.kinds, (p) => p.kind);
    return OpenSky(
      child: Pull(
        widget.room.ask,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: _bay,
              child: CustomPaint(
                painter: const FarShore(Offset(258, -26), 20),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: NameBar(
                      [
                        for (final (l, name) in const [(_List.coming, 'To come'), (_List.sold, 'Sold'), (_List.unsold, 'Unsold')])
                          '$name ${counts[l]}',
                      ],
                      controller: _tabs,
                      height: 46,
                      ground: nameGround,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Shore(
                child: Column(
                  children: [
                    const SizedBox(height: 14),
                    FinderBar(_finder, () => setState(() {})),
                    Expanded(
                      child: groups.isEmpty
                          ? EmptyList(
                              const Nothing('Nobody here', null),
                              padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
                            )
                          : PinnedLists(key: PageStorageKey(_shown), bottom: 24 + MediaQuery.paddingOf(context).bottom, [
                              for (final (name, group) in groups)
                                if (sold)
                                  (
                                    FigureHead(name, priced, count: group.length, size: 20, above: 12),
                                    group.length,
                                    (i) => PlayerRow.price(
                                      group[i],
                                      results[group[i].id]!.price,
                                      about: cup.team(results[group[i].id]!.team)?.name,
                                    ),
                                  )
                                else if (figuresFor(group.map((p) => p.kind), _finder.by) case final names)
                                  (
                                    FigureHead(name, columnsOf(names), count: group.length, size: 20, above: 12),
                                    group.length,
                                    (i) => compared(group[i], names, _finder.by),
                                  ),
                            ]),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// How high the strip of the [FarShore] is above the sand of the players.
const _bay = 90.0;

String mostText(int most) => most == 0 ? 'nothing' : shortMoney(most);
