/// Players: a row, a sheet with everything about one, the pool of an auction, and the squads.
library;

import 'package:material_ui/material_ui.dart';

import 'bid_bar.dart';
import 'career.dart';
import 'compare.dart';
import 'cup.dart';
import 'grades.dart';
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
          columns: MediaQuery.textScalerOf(context).scale(10) > 15 ? 2 : 3,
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
      if (recent.isNotEmpty) Text('Last matches, latest first: ${recent.join(', ')}', style: small),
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

/// The one figure of a list that only says what players cost.
const Columns priced = [('Price', 72)];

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
    this.before,
    this.after = const [],
    this.onTap,
    this.last = false,
  });

  PlayerRow.price(this.player, int? price, {super.key, this.about, this.tags = const [], this.before, this.after = const [], this.onTap})
    : columns = priced,
      cells = [price == null ? '' : shortMoney(price)],
      main = null,
      lead = null,
      disc = true,
      more = null,
      lines = 1,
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
  final Widget? before;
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
    mark: disc && player.overseas ? _overseas : null,
    tags: [if (!disc && player.overseas) _overseas, ...tags],
    about: about ?? '${player.nation}, ${player.age}',
    aboutLabel: [
      if (disc) roleText(player),
      if (about case final about? when about.isNotEmpty) about,
      player.nation,
      player.age,
    ].join(', '),
    lines: lines,
    more: more,
    before: before,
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
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      RoleDisc(kind, size: 36),
                      Text('${players.where((p) => p.kind == kind).length}', style: big(25)),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(name, style: sandText.copyWith(fontSize: 13)),
                ],
              ),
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
                          ? const Blank('Nobody here.')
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

/// How high the strip of the [FarShore] is above the sand of the players and the teams.
const _bay = 90.0;

// ---------- Squads ----------

/// A team in a list: the money it has left and how many players it bought.
class TeamRow extends StatelessWidget {
  const TeamRow(this.team, {super.key, required this.room, this.tag, this.grade});
  final Team team;
  final Room room;
  final Widget? tag;

  /// Empty for a team without one in a list with grades.
  final String? grade;

  static Columns columns(Room room, {required bool graded}) => [
    if (graded) ('Grade', 50),
    if (room.cup.status == 'auction') ('Can bid', 62),
    ('Players', 54),
    ('Left', 62),
  ];

  @override
  Widget build(BuildContext context) => FigureRow(
    team.name,
    columns(room, graded: grade != null),
    [
      ?grade,
      if (room.cup.status == 'auction') team.mostToBid == null ? '' : mostText(team.mostToBid!),
      '${team.players}',
      shortMoney(team.left),
    ],
    main: grade == null ? (room.cup.status == 'auction' ? 2 : 1) : 0,
    lead: Shirt(team.jersey, team.emblem, size: 50, computer: team.computer),
    beside: tag,
    about: team.id == room.you.team ? 'You' : team.manager ?? team.character?['manager'] ?? 'Computer',
    onTap: () => showSquad(context, room, team.id),
  );

  /// How a team stands in the auction right now.
  static Widget? standing(Room room, Team t) {
    final lot = room.cup.auction;
    if (lot == null) return null;
    if (lot.phase == 'bidding' && t.id == lot.leader) return const Tag('Leads', color: Shade.dark, ink: Shade.cream);
    final text = lot.passed.contains(t.id)
        ? 'Passed'
        : t.doneBuying
        ? 'Done'
        : t.squadIsFull
        ? 'Full'
        : lot.waitingFor.contains(t.id)
        ? 'Choosing'
        : null;
    return text == null ? null : _tag(text);
  }
}

Widget _tag(String text) => Tag(text, color: Shade.line, ink: Shade.dark);

String mostText(int most) => most == 0 ? 'nothing' : shortMoney(most);

/// Opens the page of a team, over which the auction goes on.
void showSquad(BuildContext context, Room room, int team) => open<void>(
  context,
  ListenableBuilder(
    listenable: room,
    builder: (context, _) {
      final shown = room.loaded ? room.cup.team(team) : null;
      if (shown == null) {
        return ScenePage(
          title: '',
          body: OpenSky(child: Blank.broken(room.error ?? 'This team is no longer there.')),
        );
      }
      return ScenePage(
        title: shown.name,
        about: room.cup.name,
        bar: room.cup.auction == null ? null : AuctionBar(room),
        body: WithGrades(room, (context, grades) => _Squad(room, shown, grades)),
      );
    },
  ),
).ignore();

/// The players of [team] that are known, with what each cost.
List<(Player, int)> _boughtBy(BuildContext context, Team team) {
  final pool = context.session.players;
  return [
    for (final bought in team.squad)
      if (pool[bought.player] case final p?) (p, bought.price),
  ];
}

/// The far shore, over which the shirt of a [_about] reaches.
Widget _shore(BuildContext context, Size room) => const RepaintBoundary(
  child: SizedBox(
    height: _bay,
    width: double.infinity,
    child: CustomPaint(painter: FarShore(Offset(322, 28), 24)),
  ),
);

/// The first things on the sand about a team: its shirt, money and places, what it has of each kind, and its grade.
List<Widget> _about(BuildContext context, Room room, Team team, Grades grades, {required bool named, List<Widget> between = const []}) {
  final cup = room.cup, squad = [for (final (p, _) in _boughtBy(context, team)) p], needs = team.needs;
  final have = count(team.players, 'player'), money = '${shortMoney(team.left)} left';
  final buying = cup.status == 'auction';
  final lacks = [
    if (needs != null && needs['keepers'] > 0) count(needs['keepers'], 'keeper'),
    if (needs != null && needs['bowlers'] > 0) count(needs['bowlers'], 'bowler'),
  ];
  final places = switch (needs) {
    _ when !buying => have,
    null => '$have of at least ${cup.minPlayers}',
    {'places': 0} => '$have, the squad is full',
    {'players': 0, 'places': final most} => '$have, up to $most more',
    {'players': final least, 'places': final most} => '$have, $least to $most more to buy',
    _ => have,
  };
  return [
    Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(top: -82, left: -2, child: Shirt(team.jersey, team.emblem, size: 128)),
        Padding(
          padding: largeText(context) ? const EdgeInsets.only(top: 54) : const EdgeInsets.only(left: 122, top: 8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 46),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(named ? team.name : money, style: big(27, height: 1.05)),
                Text(named ? '$money, $places' : places, style: sandText),
                if (buying && lacks.isNotEmpty) Text('Still needs ${lacks.join(' and ')}', style: sandText),
              ],
            ),
          ),
        ),
      ],
    ),
    const SizedBox(height: 14),
    if (team.id != room.you.team) ...[
      if (team.computer)
        Row(
          spacing: 12,
          children: [
            const Robot(),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (team.character?['manager'] case final String who) Text(who, style: big(21)),
                  Text(['Computer manager', ?team.character?['philosophy'], ?team.character?['personality']].join(', '), style: sandText),
                ],
              ),
            ),
          ],
        )
      else
        Text('Managed by ${team.manager}', style: sandText),
      if (team.character?['legend'] == true)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Tag('Legendary franchise', color: Shade.gold, ink: Shade.dark),
          ),
        ),
      const SizedBox(height: 14),
    ],
    RoleCounts(squad),
    const SizedBox(height: 8),
    Text(
      [
        '${squad.where((p) => p.overseas).length} of ${cup.maxOverseas} overseas',
        '${squad.where((p) => p.bowl != null).length} can bowl',
        if (buying)
          if (team.mostToBid case final most?) 'can bid ${mostText(most)}',
        pitches[team.pitch]!.$1.toLowerCase(),
      ].join(', '),
      style: sandText,
    ),
    ...between,
    if (grades.of[team.id] case final grade?)
      GradeCard(grade, grades.of.length)
    else if (grades.error case final error?)
      Padding(padding: const EdgeInsets.only(top: 14), child: Notice('The squad grade could not be loaded. $error', warn: true)),
    if (team.id == room.you.team && room.you.can('finishBuying')) ...[
      const SizedBox(height: 14),
      Go('Finish buying', () async {
        final sure = await confirm(
          context,
          title: 'Finish buying?',
          body: 'You cannot buy more players in this auction.',
          yes: 'Finish buying',
        );
        if (sure) await room.act('finishBuying', 'POST', 'auction/finish-buying');
      }, primary: false),
    ],
  ];
}

/// One team: what is known about it, and its players by kind with what each cost.
class _Squad extends StatelessWidget {
  const _Squad(this.room, this.team, this.grades);
  final Room room;
  final Team team;
  final Grades grades;

  @override
  Widget build(BuildContext context) {
    final groups = groupsOf(_boughtBy(context, team), Player.kinds, (r) => r.$1.kind);
    return Coast(
      'squad ${team.id}',
      refresh: room.ask,
      high: _bay - 20,
      scene: _shore,
      sand: [..._about(context, room, team, grades, named: false), if (groups.isEmpty) const Blank('No players bought yet.')],
      rest: [
        for (final (name, group) in groups) ...[
          FigureHead(name, priced, count: group.length),
          for (final (player, price) in group) PlayerRow.price(player, price),
        ],
      ],
    );
  }
}

/// Your squad in short, and the other teams.
class SquadsPage extends StatelessWidget {
  const SquadsPage(this.room, {super.key});
  final Room room;

  @override
  Widget build(BuildContext context) => WithGrades(room, _page);

  Widget _page(BuildContext context, Grades grades) {
    final own = room.own;
    return Coast(
      'squads',
      refresh: room.ask,
      high: _bay - 20,
      scene: _shore,
      sand: [
        if (own != null)
          ..._about(
            context,
            room,
            own,
            grades,
            named: room.cup.status != 'auction',
            between: [if (own.players > 0) SandRow('Your ${count(own.players, 'player')}', onTap: () => showSquad(context, room, own.id))],
          ),
        FigureHead(own == null ? 'Teams' : 'Other teams', TeamRow.columns(room, graded: grades.of.isNotEmpty)),
        for (final t in room.cup.teams)
          if (t.id != own?.id)
            TeamRow(t, room: room, tag: TeamRow.standing(room, t), grade: grades.of.isEmpty ? null : grades.of[t.id]?.grade ?? ''),
      ],
    );
  }
}
