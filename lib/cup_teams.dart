/// The teams of a cup, each as a card with its shirt under its own sky, and the page of one team.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'bid_bar.dart';
import 'cup.dart';
import 'fixtures.dart';
import 'grades.dart';
import 'ground.dart';
import 'home.dart' show Bats, Pegs;
import 'kit.dart' show jerseys;
import 'legacy.dart' show placeText;
import 'models.dart';
import 'motion.dart';
import 'players.dart';
import 'room.dart';
import 'scene.dart';
import 'sections.dart' show Segments;
import 'seen.dart';
import 'session.dart';
import 'table.dart' show LastResults;
import 'team_report.dart';
import 'theme.dart';
import 'widgets.dart';

/// Opens the page of a team, over which the auction goes on. From a card its shirt [flies] there.
void showSquad(BuildContext context, Room room, int team, {bool flies = false}) => open<void>(
  context,
  Told(room, () => room.turn, (context) {
    final shown = room.loaded ? room.cup.team(team) : null;
    if (shown == null) {
      return ScenePage(
        title: 'Team',
        body: Beach(
          child: room.error == null
              ? const Blank.broken('This team is no longer there.')
              : Blank.failed(room.error!, gone: room.gone, again: () => room.link.catchUp(room)),
        ),
      );
    }
    return SquadDetails(room, shown, flies: flies);
  }),
).ignore();

class SquadDetails extends StatelessWidget {
  const SquadDetails(this.room, this.team, {super.key, this.flies = false});
  final Room room;
  final Team team;
  final bool flies;

  @override
  Widget build(BuildContext context) => ScenePage(
    title: team.name,
    about: room.cup.name,
    bar: room.cup.auction == null ? null : AuctionBar(room),
    body: WithGrades(room, (context, grades) => _TeamPage(room, team, grades, flies: flies)),
  );
}

/// The players of [team] that are known, with what each cost.
List<(Player, int)> boughtBy(BuildContext context, Team team) {
  final pool = context.session.players;
  return [
    for (final bought in team.squad)
      if (pool[bought.player] case final p?) (p, bought.price),
  ];
}

/// Its place in the table once it has played.
({int place, Standing s})? _standing(Cup cup, Team team) {
  final at = cup.table.indexWhere((s) => s.team == team.id);
  return at < 0 || cup.table[at].played == 0 ? null : (place: at + 1, s: cup.table[at]);
}

/// How a team stands in the auction right now.
String? _inAuction(Lot? lot, Team t) => lot == null
    ? null
    : lot.phase == 'bidding' && t.id == lot.leader
    ? 'Leads'
    : lot.passed.contains(t.id)
    ? 'Passed'
    : t.doneBuying
    ? 'Done'
    : t.squadIsFull
    ? 'Full'
    : lot.waitingFor.contains(t.id)
    ? 'Choosing'
    : null;

Widget _finish(BuildContext context, Room room) => Go('Finish buying', () async {
  final sure = await confirm(context, title: 'Finish buying?', body: 'You cannot buy more players in this auction.', yes: 'Finish buying');
  if (sure) await room.act('finishBuying', 'POST', 'auction/finish-buying');
}, primary: false);

// ---------- Every team ----------

class SquadsPage extends StatelessWidget {
  const SquadsPage(this.room, {super.key});
  final Room room;

  @override
  Widget build(BuildContext context) => WithGrades(room, (context, grades) {
    final own = room.you.team, lot = room.cup.auction;
    final teams = [
      for (final t in room.cup.teams)
        if (t.id == own) t,
      for (final t in room.cup.teams)
        if (t.id != own && !t.removed) t,
    ];
    return SandList('squads', refresh: room.ask, gap: 12, [
      if (room.you.can('finishBuying')) _finish(context, room),
      for (final t in teams) Told(room, () => _inAuction(lot, t), (_) => TeamCard(room, t, grades.of[t.id]), key: ValueKey(t.id)),
    ]);
  });
}

class TeamCard extends StatelessWidget {
  const TeamCard(this.room, this.team, this.grade, {super.key});
  final Room room;
  final Team team;
  final SquadGrade? grade;

  @override
  Widget build(BuildContext context) {
    final own = team.id == room.you.team, ink = own ? Shade.cream : Shade.ink;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Give(
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => showSquad(context, room, team.id, flies: true),
            child: DecoratedBox(
              decoration: own ? SandCard.ground.copyWith(color: Shade.box) : SandCard.ground,
              child: DefaultTextStyle.merge(
                style: TextStyle(color: ink),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRRect(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                      child: _Sky(room, team, grade),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                      child: _Means(room.cup, team, own: own),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The name and how the team stands, on a sky of its colour that is dark enough for them, and its shirt before the sun.
class _Sky extends StatelessWidget {
  const _Sky(this.room, this.team, this.grade);
  final Room room;
  final Team team;
  final SquadGrade? grade;

  @override
  Widget build(BuildContext context) {
    final cup = room.cup, table = _standing(cup, team), tag = _inAuction(cup.auction, team), large = largeText(context);
    final (String, String)? stand = cup.champion == team.id
        ? ('Champions', table == null ? '' : placeText(table.place))
        : table != null
        ? (placeText(table.place), count(table.s.points, 'point'))
        : cup.status == 'auction'
        ? ('${team.players}', 'of ${cup.minPlayers} players')
        : grade == null
        ? null
        : (grade!.grade, 'Rating ${grade!.rating}');
    const words = TextStyle(fontSize: 14, height: 1.4, color: Shade.cream, fontWeight: FontWeight.w500);
    final name = Text(team.name, style: big(22, color: Shade.cream));
    final about = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!large) name,
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            if (team.computer) const Robot(size: 18),
            Flexible(
              child: Text(team.id == room.you.team ? 'You' : team.manager ?? team.character?['manager'] ?? 'Computer', style: words),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (stand != null)
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: stand.$1,
                      style: big(22, color: Shade.gold),
                    ),
                    TextSpan(text: '  ${stand.$2}', style: words),
                  ],
                ),
              ),
            if (tag != null) Tag(tag, color: tag == 'Leads' ? Shade.gold : Shade.dark2, ink: tag == 'Leads' ? Shade.dark : Shade.cream),
          ],
        ),
        if (table != null && table.s.form.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: LastResults(table.s.form)),
      ],
    );
    final line = large
        ? 120.0
        : MediaQuery.sizeOf(context).width < 380
        ? 134.0
        : 156.0;
    final shirt = HungShirt(team, line, rope: Shade.cream, shade: const Color(0x592f2531), flies: true);
    return CustomPaint(
      painter: _SkyPainter(Color(jerseys[team.jersey]?.base ?? 0xff4b404d), line),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: line * 252 / 390 + 8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (large) name,
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 4,
                children: [
                  Expanded(
                    child: Container(
                      constraints: BoxConstraints(minHeight: line * 252 / 390),
                      alignment: Alignment.topLeft,
                      padding: const EdgeInsets.only(bottom: 8),
                      child: about,
                    ),
                  ),
                  shirt,
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SkyPainter extends CustomPainter {
  const _SkyPainter(this.team, this.line);
  final Color team;
  final double line;

  @override
  void paint(Canvas canvas, Size size) {
    final night = Color.lerp(Shade.box, team, 0.25)!, all = Offset.zero & size;
    canvas
      ..clipRect(all)
      ..drawRect(
        all,
        Paint()
          ..shader = LinearGradient(
            colors: [night, night, Color.lerp(const Color(0xffc9683f), team, 0.45)!],
            stops: const [0, 0.5, 1],
          ).createShader(all),
      )
      ..drawCircle(
        Offset(size.width - 6 - line / 2, size.height - line * 0.27),
        line * 0.31,
        Paint()..color = Color.lerp(const Color(0xffffe3a6), team, 0.25)!,
      );
  }

  @override
  bool shouldRepaint(_SkyPainter old) => old.team != team || old.line != line;
}

/// The shirt of a team on a line between two bats, [wide] pixels from one side to the other.
class HungShirt extends StatelessWidget {
  const HungShirt(this.team, this.wide, {super.key, this.rope, this.shade, this.flies = false});
  final Team team;
  final double wide;
  final Color? rope, shade;

  /// It goes from page to page.
  final bool flies;

  @override
  Widget build(BuildContext context) {
    final u = wide / 390, size = Size(wide, 252 * u), across = 146 * u;
    // Drawn at one size and fitted, so that it grows on its way.
    final shirt = FittedBox(child: Shirt(team.jersey, team.emblem, size: 150));
    return ExcludeSemantics(
      child: SizedBox.fromSize(
        size: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            CustomPaint(
              size: size,
              painter: Bats(cord: rope, ground: shade),
            ),
            Positioned(
              left: 195 * u - across / 2,
              top: 70 * u,
              width: across,
              height: across * 310 / 272,
              child: flies ? Hero(tag: ('shirt', team.id), transitionOnUserGestures: true, child: shirt) : shirt,
            ),
            CustomPaint(size: size, painter: const Pegs(1)),
          ],
        ),
      ),
    );
  }
}

/// What the squad is made of, as lengths of one bar, and the money that is left of all it had.
class _Means extends StatelessWidget {
  const _Means(this.cup, this.team, {this.own = false, this.named = false});
  final Cup cup;
  final Team team;
  final bool own;

  /// With the names of the roles in place of the bar.
  final bool named;

  static const _one = ['batter', 'keeper', 'all-rounder', 'fast bowler', 'spin bowler'];
  static const _least = 42.0, _gap = 3.0;

  @override
  Widget build(BuildContext context) {
    final squad = [for (final (p, _) in boughtBy(context, team)) p];
    final counts = [for (var k = 0; k < 5; k++) squad.where((p) => p.kind == k).length];
    final free = cup.status == 'auction' ? max(0, cup.minPlayers - team.players) : 0;
    final fill = own ? Shade.gold : Shade.pick, onFill = own || Shade.night ? Shade.dark : Shade.gold;
    final ink = own ? Shade.cream : Shade.ink,
        soft = !own
            ? Shade.onSand
            : Shade.night
            ? Shade.onSea
            : Shade.sand,
        track = ink.withValues(alpha: 0.16);
    final words = sandText.copyWith(color: soft);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (named)
          RoleCounts(squad)
        else
          Semantics(
            label: [for (final (k, n) in counts.indexed) count(n, _one[k])].join(', '),
            excludeSemantics: true,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: SizedBox(
                height: 30,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final parts = free > 0 ? 6 : 5, all = counts.fold(free, (a, b) => a + b);
                    final room = max(0.0, box.maxWidth - _gap * (parts - 1) - _least * 5);
                    double wide(int n) => all == 0 ? room / 5 : room * n / all;
                    BorderRadius round(int i) =>
                        BorderRadius.horizontal(left: Radius.circular(i == 0 ? 9 : 4), right: Radius.circular(i == parts - 1 ? 9 : 4));
                    return Row(
                      spacing: _gap,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (k, n) in counts.indexed)
                          Container(
                            width: _least + wide(n),
                            decoration: BoxDecoration(color: n == 0 ? track : fill, borderRadius: round(k)),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              spacing: 3,
                              children: [
                                Art(RoleDisc.icons[k], size: 16, color: n == 0 ? ink : onFill),
                                Text('$n', style: big(15, color: n == 0 ? ink : onFill)),
                              ],
                            ),
                          ),
                        if (free > 0)
                          Expanded(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                border: Border.all(color: soft.withValues(alpha: 0.6), width: 1.5),
                                borderRadius: round(5),
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        SizedBox(height: named ? 14 : 8),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: shortMoney(team.left),
                    style: big(17, color: ink),
                  ),
                  TextSpan(
                    text: cup.status == 'auction' && team.mostToBid != null ? ' left, can bid ${mostText(team.mostToBid!)}' : ' left',
                    style: words,
                  ),
                ],
              ),
            ),
            Text('${squad.where((p) => p.overseas).length} of ${cup.maxOverseas} overseas', style: words),
          ],
        ),
        if (cup.j['purse'] case final int purse)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: ExcludeSemantics(
              child: LinearProgressIndicator(
                value: (team.left / purse).clamp(0, 1),
                minHeight: 7,
                color: fill,
                backgroundColor: track,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
      ],
    );
  }
}

// ---------- A squad ----------

/// The players of a team in an order to choose, each with all ratings. Those of a franchise stand by what each does in a side.
class _Squad extends StatefulWidget {
  const _Squad(this.room, this.team, {required this.season});
  final Room room;
  final Team team;

  /// Fitness is known only then.
  final bool season;

  @override
  State<_Squad> createState() => _SquadState();
}

class _SquadState extends State<_Squad> {
  final _only = <String>{};
  bool get _glory => widget.room.cup.glory;

  /// No player is both, so choosing one drops the other.
  static const _opposite = {
    'Indian': 'Overseas',
    'Overseas': 'Indian',
    'Capped': 'Uncapped',
    'Uncapped': 'Capped',
    'Available': 'Injured',
    'Injured': 'Available',
  };
  String _by = 'price';

  static const _orders = {'price': 'Priciest first', 'age': 'Youngest first', 'form': 'Best form first'};
  static const _rated = {'batting': 'Batting rating', 'bowling': 'Bowling rating'};
  static const _places = {
    'Opener': 'Opening batters',
    'Top order': 'Top-order batters',
    'Middle order': 'Middle-order batters',
    'Finisher': 'Finishers',
  };

  @override
  Widget build(BuildContext context) => widget.season
      ? Fetch(
          '/v1/cups/${widget.room.id}/teams/${widget.team.id}/condition',
          version: widget.room.version,
          loading: const Loading.part('Loading the squad', [Pale.list]),
          instead: (context, _) => _list(context, const {}),
          (context, answer, _) => _list(context, {for (final c in Condition(answer).players) c.player: c}),
        )
      : _list(context, const {});

  Widget _list(BuildContext context, Map<String, Fitness> states) {
    final orders = {..._orders, if (states.isNotEmpty && _glory) ..._rated}, by = orders.containsKey(_by) ? _by : 'price';
    num first((Player, int) row) {
      final (p, price) = row;
      return switch (by) {
        'age' => p.age,
        'form' => -(p.details['form'] ?? 0),
        'batting' => -(states[p.id]?.batting ?? -1),
        'bowling' => -(states[p.id]?.bowling ?? -1),
        _ => -price,
      };
    }

    bool fits(Player p, String only) => switch (only) {
      'Indian' => !p.overseas,
      'Overseas' => p.overseas,
      'Capped' => p.capped,
      'Uncapped' => !p.capped,
      'Injured' => states[p.id]?.injury != null,
      _ => states[p.id]?.injury == null,
    };
    final whole = boughtBy(context, widget.team), auction = widget.room.cup.status == 'auction';
    final filters = [..._opposite.keys.take(states.isEmpty ? 4 : 6)], only = _only.where(filters.contains);
    final squad = [...whole.where((r) => only.every((o) => fits(r.$1, o)))]..sort((a, b) => first(a).compareTo(first(b)));
    final groups = <String, List<(Player, int)>>{};
    for (final (kind, rows) in groupsOf(squad, Player.kinds, (r) => r.$1.kind)) {
      for (final row in rows) {
        (groups[_glory ? _partOf(row.$1, states[row.$1.id], kind) : kind] ??= []).add(row);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!auction) ...[
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final name in filters)
                ChoiceChip(
                  label: Text('$name ${whole.where((r) => fits(r.$1, name)).length}'),
                  selected: _only.contains(name),
                  showCheckmark: false,
                  onSelected: (on) => setState(() {
                    _only.remove(_opposite[name]);
                    on ? _only.add(name) : _only.remove(name);
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Pick<String>(by, orders, (o) => setState(() => _by = o), label: 'Order'),
        ],
        if (squad.isEmpty && whole.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Nothing('Nobody fits every filter', null, button: 'Show everyone', go: () => setState(_only.clear)),
          ),
        for (final MapEntry(key: name, value: group) in groups.entries)
          FigureTable(name, priced, count: group.length, [
            for (final (p, price) in group)
              if (states[p.id] case final state)
                PlayerRow.price(
                  p,
                  price,
                  lines: 2,
                  about: [
                    '${p.nation}, ${p.age}',
                    if (state != null) state.injury ?? '${state.band.toLowerCase()} ${state.fitness.floor()}%',
                  ].join(', '),
                  tags: [if (state?.injury != null) const Tag('Hurt', color: Tone.dangerFill)],
                  strip: AllRatings(p),
                ),
          ]),
      ],
    );
  }

  static String _partOf(Player p, Fitness? state, String kind) => switch (p.role) {
    'Batter' => _places[p.plays] ?? kind,
    'All-rounder' when state != null => state.batting > state.bowling ? 'Batting all-rounders' : 'Bowling all-rounders',
    _ => kind,
  };
}

// ---------- One team ----------

class _TeamPage extends StatefulWidget {
  const _TeamPage(this.room, this.team, this.grades, {required this.flies});
  final Room room;
  final Team team;
  final Grades grades;
  final bool flies;

  @override
  State<_TeamPage> createState() => _TeamPageState();
}

enum _Part { squad, matches, ratings, fitness }

class _TeamPageState extends State<_TeamPage> {
  /// So much sky is above the sand; the line reaches over it.
  static const _sky = 104.0;

  var _chosen = _Part.squad;

  static const _icons = {
    _Part.squad: Icons.groups_outlined,
    _Part.matches: Icons.event_outlined,
    _Part.ratings: Icons.leaderboard_outlined,
    _Part.fitness: Icons.favorite_outline,
  };

  Room get room => widget.room;
  Team get team => widget.team;

  @override
  Widget build(BuildContext context) {
    final cup = room.cup, grades = widget.grades;
    final groups = groupsOf(boughtBy(context, team), Player.kinds, (r) => r.$1.kind);
    final season = const {'league', 'playoffs', 'finished'}.contains(cup.status);
    final matches = [
      for (final f in cup.fixtures)
        if (f.has(team.id)) f,
    ];
    final parts = [
      _Part.squad,
      if (season && matches.isNotEmpty) _Part.matches,
      if (cup.status != 'auction' && team.squad.isNotEmpty) _Part.ratings,
      if (season) _Part.fitness,
    ];
    final part = parts.contains(_chosen) ? _chosen : _Part.squad;
    return Coast(
      'squad ${team.id}',
      refresh: room.ask,
      high: _sky - 20,
      scene: (_, _) => const RepaintBoundary(
        child: SizedBox(
          height: _sky,
          width: double.infinity,
          child: CustomPaint(painter: FarShore(Offset(195, 46), 34)),
        ),
      ),
      sand: [
        _line(context),
        ..._stand(context),
        const SizedBox(height: 14),
        SandCard([
          _Means(cup, team, named: true),
          const SizedBox(height: 14),
          _facts(context),
          const SizedBox(height: 6),
          const CustomPaint(size: Size.fromHeight(2), painter: SandRule()),
          if (team.ground.isNotEmpty)
            SandRow(
              team.ground,
              about: 'Home ground, ${pitches[team.pitch]!.$1.toLowerCase()}',
              lead: const Icon(Icons.stadium_outlined),
              onTap: () => open<void>(context, GroundPage(room, team.id)),
              last: true,
            ),
        ]),
        if (team.id == room.you.team && room.you.can('finishBuying')) ...[const SizedBox(height: 14), _finish(context, room)],
        if (parts.length > 1) ...[
          const SizedBox(height: 16),
          Segments(
            [for (final p in parts) p.name[0].toUpperCase() + p.name.substring(1)],
            {parts.indexOf(part)},
            (i) => setState(() => _chosen = parts[i]),
            signs: [for (final p in parts) Icon(_icons[p])],
          ),
        ],
        if (part == _Part.squad && groups.isEmpty)
          SandPart('Players', [
            Text(cup.status == 'auction' ? 'Who this team buys stands here.' : 'This team bought nobody.', style: sandText),
          ]),
      ],
      rest: switch (part) {
        _Part.squad => [if (groups.isNotEmpty) _Squad(room, team, season: season)],
        _Part.matches => [
          for (final (title, list) in [
            ('Latest matches', [...matches.reversed.where((f) => f.result != null)]),
            ('Next matches', [...matches.where((f) => f.result == null)]),
          ])
            if (list.isNotEmpty) SandPart(title, [for (final f in list) MatchRow(room, f, of: team.id, last: f == list.last)]),
        ],
        _Part.ratings => [
          if (grades.of[team.id] case final grade?)
            GradeCard(grade, grades.of.length)
          else if (grades.error case final error?) ...[
            const SandHead('Squad grade'),
            Notice('The squad grade could not be loaded. $error', warn: true),
          ],
          SquadReport(room, team.id),
        ],
        _Part.fitness => [TeamCondition(room, team.id)],
      },
    );
  }

  /// The bats stand in the sand a little below its edge.
  Widget _line(BuildContext context) {
    final wide = min(MediaQuery.sizeOf(context).width - 32, 360) * 0.78, high = wide * 252 / 390;
    return SizedBox(
      height: 46,
      child: OverflowBox(
        minHeight: high,
        maxHeight: high,
        minWidth: wide,
        maxWidth: wide,
        alignment: Alignment.bottomCenter,
        child: HungShirt(team, wide, flies: widget.flies),
      ),
    );
  }

  /// How it stands, and who runs it.
  List<Widget> _stand(BuildContext context) {
    final cup = room.cup, table = _standing(cup, team), who = team.character, won = cup.champion == team.id;
    final place = table == null ? null : '${placeText(table.place)}, ${count(table.s.points, 'point')}';
    Widget centred(String text) => Text(text, textAlign: TextAlign.center, style: sandText);
    return [
      const SizedBox(height: 8),
      Text(
        won
            ? 'Champions'
            : place ??
                  (cup.status == 'auction' ? '${team.players} of ${cup.minPlayers} players' : team.slogan ?? count(team.players, 'player')),
        textAlign: TextAlign.center,
        style: big(28, color: Shade.ink),
      ),
      if (won && place != null) centred(place),
      if (table != null && team.slogan != null) centred(team.slogan!),
      if (table != null && table.s.form.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Center(child: IntrinsicWidth(child: LastResults(table.s.form))),
        ),
      const SizedBox(height: 6),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 8,
        children: [
          if (team.computer) const Robot(size: 28),
          Flexible(
            child: Text(
              team.id == room.you.team
                  ? 'Your team'
                  : team.manager != null
                  ? 'Managed by ${team.manager}'
                  : [who?['manager'] ?? 'Computer manager', ?who?['philosophy'], ?who?['personality']].join(', '),
              style: sandText,
            ),
          ),
        ],
      ),
      if (who?['legend'] == true)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Center(
            child: Tag('Legendary franchise', color: Shade.gold, ink: Shade.dark),
          ),
        ),
    ];
  }

  /// What the rules still ask for, and who can bowl.
  Widget _facts(BuildContext context) {
    final needs = room.cup.status == 'auction' ? team.needs : null;
    final places = switch (needs) {
      {'players': final least, 'places': final most} when most > 0 => least == 0 ? 'Up to $most' : '$least to $most',
      _ => null,
    };
    return Numbers([
      if (needs == null) ...[
        ('Players', '${team.players}'),
        ('Can bowl', '${boughtBy(context, team).where((b) => b.$1.bowl != null).length}'),
      ],
      if (needs != null) ('Still to buy', places ?? 'None'),
      if (needs != null && needs['keepers'] > 0) ('Keepers needed', '${needs['keepers']}'),
      if (needs != null && needs['bowlers'] > 0) ('Bowlers needed', '${needs['bowlers']}'),
    ]);
  }
}
