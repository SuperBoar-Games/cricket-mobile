/// The auction room: the player on the block before the setting sun, which is the clock, then on the sand the highest bid,
/// the ratings, the bids and your squad. Also breaks, nominations and the prices afterwards.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'auction_audio.dart';
import 'bid_bar.dart';
import 'countdown.dart';
import 'cup.dart';
import 'cup_teams.dart';
import 'game.dart' show lastName;
import 'models.dart';
import 'motion.dart';
import 'nominate.dart';
import 'players.dart';
import 'recruitment.dart' show BreakPick, ContestControls;
import 'room.dart';
import 'scene.dart';
import 'seen.dart';
import 'session.dart';
import 'team_report.dart';
import 'theme.dart';
import 'widgets.dart';

Widget _auctionTeamBadge(Room room, Team team, double size, {bool emblem = false}) => room.cup.friendly && team.computer
    ? Robot(size: size)
    : Shirt(team.jersey, emblem ? team.emblem : null, size: size, computer: emblem && team.computer);

/// Whether you choose players yourself now, on a page without the evening sky.
bool _nominates(Room room) => room.cup.auction?.phase == 'nominating' && room.you.can('nominate');

/// Whether the sky of the auction is that of an evening.
bool isEvening(Room room) => room.cup.auction != null && !_nominates(room);

/// What is on sale, in one line for the bar of the page.
String saleText(Room room, Map<String, Player> pool) {
  final lot = room.cup.auction;
  if (lot == null || opens(room)) return 'Auction';
  if (lot.phase == 'break') return 'Break';
  if (lot.phase != 'bidding') return 'Nominations';
  final set = lot.set;
  final left = set == null ? lot.coming.length : lot.coming.where((id) => pool[id]?.set == set['number'] - 1).length;
  // The names of the sets are too long for the bar.
  final part = set == null ? (lot.accelerated ? 'Accelerated' : 'Nominated') : 'Set ${set['number']} of ${set['of']}';
  return '$part, ${left == 0 ? 'last player' : '$left more'}';
}

class AuctionPage extends StatelessWidget {
  const AuctionPage(this.room, {super.key});
  final Room room;

  @override
  Widget build(BuildContext context) {
    final lot = room.cup.auction;
    if (lot == null) return AuctionPrices(room);
    final friendly = room.cup.friendly;
    final own = room.own, pool = context.session.players, player = lot.phase == 'bidding' ? pool[lot.player] : null;
    final squad = [
      if (own != null && friendly)
        AuctionDesk(room, own)
      else if (own != null) ...[
        SandHead('Your squad', aside: Text('${own.players} of at least ${room.cup.minPlayers}')),
        MergeSemantics(
          child: Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showSquad(context, room, own.id),
              child: SandCard([
                RoleCounts([for (final s in own.squad) ?pool[s.player]]),
              ]),
            ),
          ),
        ),
      ],
    ];
    final controls = [
      if (room.you.can('pace')) _Run(room, lot),
      if (ContestControls.any(room)) ...[const SizedBox(height: 14), ContestControls(room)],
    ];
    if (_nominates(room)) {
      return Beach(
        child: OnSand(
          child: Nominate(
            room,
            key: ValueKey(lot.round),
            before: friendly ? [...controls, if (own != null) AuctionDesk(room, own, compact: true)] : const [],
          ),
        ),
      );
    }
    // The page itself stays as it is while the bids come.
    Widget told(Widget Function() part) =>
        Told(room, () => room.loaded ? (lot.price, lot.leader, lot.bids.length, whyNoBid(room, lot)) : null, (_) => part());
    return Coast(
      'auction',
      refresh: room.ask,
      late: true,
      scene: (context, size) => _Evening(room, lot, small: size.height < 420),
      sand: [
        AuctionAudioButton(room),
        for (final (text, warn) in [
          if (lot.paused) ('The auction is paused. Nobody can bid.', true),
          if (lot.problem case final problem?) (problem, true),
          if (lot.accelerated && lot.round == 0) ('The accelerated auction starts after this player.', false),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Notice(text, warn: warn),
          ),
        if (player != null) ...[
          told(() => _Highest(room, lot, player)),
          // The second line of the words above is mostly free.
          SizedBox(height: own == null ? 12 : 4),
          if (friendly) ...[
            told(() => _Bids(room, lot, player)),
            const SandHead('Player attributes'),
            SandCard([
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [AuctionScout(player, own?.pitch, featured: true), ...playerRatingGroups(player)],
              ),
            ]),
            SandCard([
              SandMore('Style and T20 records', name: 'auction player records', last: true, [
                Text(playerStyle(player), style: sandText),
                ...playerCareerRecords(player),
              ]),
            ]),
          ] else
            SandCard([Ratings(null, player.role == 'Bowler' ? bowlRatings(player) : batRatings(player))]),
          if (!friendly) told(() => _Bids(room, lot, player)),
          if (!friendly && player.role == 'All-rounder')
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: SandCard([Ratings(player.spins ? 'Spin bowling' : 'Pace bowling', bowlRatings(player))]),
            ),
        ],
        if (friendly) ...squad,
        if (friendly) ...controls,
        if (room.you.can('endBreak'))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Go(opens(room) ? 'Start now' : 'Start next set', () => room.act('endBreak', 'POST', 'auction/end-break')),
          ),
        if (!friendly) ...squad,
        if (room.cup.results.isNotEmpty)
          FigureTable('Last sales', room.cup.results.take(5).any((r) => r.team != null) ? priced : const [], [
            for (final r in room.cup.results.take(5))
              if (pool[r.player] case final p?)
                PlayerRow.price(
                  p,
                  r.team == null ? null : r.price,
                  about: r.team == null
                      ? 'Unsold'
                      : r.team == room.you.team
                      ? 'You'
                      : room.cup.team(r.team)?.name,
                ),
          ]),
        if (!friendly) ...controls,
      ],
    );
  }
}

enum _BoughtGroup {
  all('All players'),
  batters('Batters'),
  allrounders('All-rounders'),
  bowlers('Bowlers'),
  keepers('Wicketkeepers'),
  overseas('Overseas');

  const _BoughtGroup(this.label);
  final String label;
  bool includes(Player p) => switch (this) {
    .all => true,
    .batters => p.role == 'Batter',
    .allrounders => p.role == 'All-rounder',
    .bowlers => p.role == 'Bowler',
    .keepers => p.role == 'Keeper',
    .overseas => p.overseas,
  };
}

/// A manager's own purchases and role counts, kept in the auction while bidding continues.
class AuctionDesk extends StatefulWidget {
  const AuctionDesk(this.room, this.team, {super.key, this.compact = false});
  final Room room;
  final Team team;
  final bool compact;

  @override
  State<AuctionDesk> createState() => _AuctionDeskState();
}

class _AuctionDeskState extends State<AuctionDesk> {
  var _group = _BoughtGroup.all;

  @override
  Widget build(BuildContext context) {
    final bought = boughtBy(context, widget.team), shown = bought.where((r) => _group.includes(r.$1)).toList();
    final total = '${widget.team.players} of at least ${widget.room.cup.minPlayers} players';
    final rows = [
      RoleCounts([for (final (p, _) in bought) p], overseasLimit: widget.room.cup.maxOverseas),
      SandMore('Purchased players', name: 'purchases ${widget.room.id}/${widget.team.id}', about: count(widget.team.players, 'player'), [
        if (bought.isEmpty)
          Text('No players bought yet.', style: sandText)
        else ...[
          Pick(_group, {for (final g in _BoughtGroup.values) g: g.label}, (g) => setState(() => _group = g), label: 'Filter by role'),
          const SizedBox(height: 8),
          if (shown.isEmpty) Text('No purchases in this group.', style: sandText),
          if (shown.isNotEmpty) const FigureHead('Player', priced),
          for (final (p, price) in shown) PlayerRow.price(p, price, about: roleText(p)),
        ],
      ]),
      SandRow('Open squad', onTap: () => showSquad(context, widget.room, widget.team.id), last: true),
    ];
    if (widget.compact) return SandCard([SandMore('Auction desk', about: total, last: true, rows)]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SandHead('Auction desk', aside: Text(total)),
        SandCard(rows),
      ],
    );
  }
}

class PauseButton extends StatelessWidget {
  const PauseButton(this.room, {super.key});
  final Room room;

  @override
  Widget build(BuildContext context) {
    final action = room.you.can('resume') ? 'resume' : 'pause';
    return Told(
      room,
      () => room.busy.contains(action),
      (context) => IconButton(
        tooltip: action == 'resume' ? 'Resume the auction' : 'Pause the auction',
        icon: Icon(action == 'resume' ? Icons.play_arrow : Icons.pause),
        onPressed: room.busy.contains(action) ? null : () => attempt(context, () => room.act(action, 'POST', 'auction/$action')),
      ),
    );
  }
}

// ---------- The evening ----------

/// What the auction is doing now, on the evening sky, with the sun as its clock. The last sale floats on the sea below.
class _Evening extends StatelessWidget {
  const _Evening(this.room, this.lot, {required this.small});
  final Room room;
  final Lot lot;

  /// Little of the page is in sight.
  final bool small;

  static Color get _sea => Shade.seas.first;
  static BoxDecoration _sky(List<Color> colors) => BoxDecoration(
    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors),
  );
  static final _high = _sky(evening.sublist(0, 2)), _low = _sky(evening.sublist(1));

  @override
  Widget build(BuildContext context) => OnSea(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: _high,
          child: Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 6), child: _Lots(room, lot)),
        ),
        DecoratedBox(
          decoration: _low,
          child: Center(
            child: Told(room, () => lot.endsAt, (_) => Countdown.lot(lot, link: room.link, size: small ? 116 : 144, face: Face.sunset)),
          ),
        ),
        // The shadow is more sea, down to the lowest point of the shoreline.
        DecoratedBox(
          decoration: BoxDecoration(
            color: _sea,
            boxShadow: [BoxShadow(color: _sea, offset: Offset(0, 8))],
          ),
          child: _LastSale(room),
        ),
      ],
    ),
  );
}

class _LastSale extends StatelessWidget {
  const _LastSale(this.room);
  final Room room;

  @override
  Widget build(BuildContext context) {
    const ink = TextStyle(fontSize: 14, height: 1.25, fontWeight: FontWeight.w600, color: Shade.cream);
    const around = EdgeInsets.fromLTRB(16, 2, 16, 12);
    final last = room.cup.results.firstOrNull;
    if (last == null) return SizedBox(height: OneLine.highOf(context, ink) * 2 + around.vertical);
    final buyer = room.cup.team(last.team), name = context.session.players[last.player]?.name ?? '';
    final large = largeText(context), price = last.price == null ? null : shortMoney(last.price!);
    return TweenAnimationBuilder(
      key: ValueKey(room.cup.results.length),
      tween: Tween(begin: Motion.still ? 1.0 : 0.0, end: 1.0),
      duration: Motion.long,
      curve: Curves.easeOutCubic,
      builder: (_, at, child) => Transform.translate(offset: Offset(-24 * (1 - at), 0), child: child),
      child: Semantics(
        liveRegion: true,
        child: Padding(
          padding: around,
          child: Row(
            spacing: 10,
            children: [
              if (buyer != null) _auctionTeamBadge(room, buyer, 34),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OneLine(name, ink),
                    OneLine(
                      buyer == null
                          ? 'Unsold'
                          : 'to ${buyer.id == room.you.team ? 'you' : buyer.name}${large && price != null ? ', $price' : ''}',
                      ink,
                    ),
                  ],
                ),
              ),
              if (price != null && !large) Text(price, style: big(22, color: Shade.cream)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Who is on the block, and for a moment who was before: a player who is sold leaves while the next one comes in. The new
/// one is in place at once, only the drawing follows.
class _Lots extends StatefulWidget {
  const _Lots(this.room, this.lot);
  final Room room;
  final Lot lot;

  @override
  State<_Lots> createState() => _LotsState();
}

class _LotsState extends State<_Lots> with SingleTickerProviderStateMixin {
  late final _in = AnimationController(vsync: this, value: 1)..addStatusListener(_done);
  Widget? _old;

  /// A copy: the room writes each change into the lot it already has.
  late Lot _seen;

  static Object _what(Lot lot) => (lot.phase, lot.player, lot.round);

  @override
  void initState() {
    super.initState();
    _seen = Lot({...widget.lot.j});
  }

  void _done(AnimationStatus status) {
    if (status == AnimationStatus.completed && _old != null) setState(() => _old = null);
  }

  @override
  void didUpdateWidget(_Lots old) {
    super.didUpdateWidget(old);
    final before = _seen;
    _seen = Lot({...widget.lot.j});
    if (_what(before) == _what(_seen) || Motion.still) return;
    _old = _Block(old.room, before);
    _in
      ..value = 0
      ..spring(1, Motion.page);
  }

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _in,
    child: RepaintBoundary(child: _Block(widget.room, widget.lot)),
    builder: (context, child) {
      final at = _in.value, wide = MediaQuery.sizeOf(context).width, old = _old;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Opacity(
            opacity: at.clamp(0, 1),
            child: Transform.scale(scale: 0.94 + 0.06 * at, child: child),
          ),
          if (old != null && at < 1)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: Transform.translate(
                    offset: Offset(at * wide * 1.1, 0),
                    child: RepaintBoundary(child: old),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// The words above the sun.
class _Block extends StatelessWidget {
  const _Block(this.room, this.lot);
  final Room room;
  final Lot lot;

  @override
  Widget build(BuildContext context) {
    final pool = context.session.players;
    switch (lot.phase) {
      case 'bidding':
        return _OnSale(pool[lot.player]!, friendly: room.cup.friendly);
      case 'break':
        return opens(room) ? _words('The auction begins soon') : _words(lot.set?['name'] ?? 'Nominated players', 'Next up');
      default:
        final nominated = room.you.nominated, waiting = [for (final id in lot.waitingFor) room.cup.team(id)?.name].nonNulls;
        return _words(
          'Nominations',
          [
            if (nominated != null && nominated.isNotEmpty) 'You nominated ${nominated.map((id) => pool[id]?.name).nonNulls.join(', ')}.',
            if (nominated == null && room.you.team != null) ?room.you.why('nominate'),
            if (waiting.isNotEmpty) 'Waiting for ${waiting.join(', ')}.',
          ].join(' '),
        );
    }
  }

  static Widget _words(String title, [String about = '']) => SizedBox(
    width: double.infinity,
    child: Column(
      spacing: 4,
      children: [
        if (about == 'Next up') const Text('Next up', style: seaText),
        Text(
          title,
          textAlign: TextAlign.center,
          style: big(28, color: Shade.cream),
        ),
        if (about.isNotEmpty && about != 'Next up') Text(about, textAlign: TextAlign.center, style: seaText),
      ],
    ),
  );
}

/// The player on the block: the shirt from behind in no team's colours yet, and who it is. As high for every player, so that the
/// sun and the price keep their places.
class _OnSale extends StatelessWidget {
  const _OnSale(this.player, {required this.friendly});
  final Player player;
  final bool friendly;

  @override
  Widget build(BuildContext context) {
    final p = player, large = largeText(context), space = p.name.lastIndexOf(' ');
    const kind = TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w600, color: Shade.cream);
    const about = TextStyle(fontSize: 14, height: 1.3, color: Shade.cream);
    final capped = '${p.capped ? 'Capped' : 'Uncapped'}${p.overseas ? ', overseas' : ''}';
    final score = p.details['form'];
    final form = score is num ? 'Form ${score.toStringAsFixed(1)}' : null;
    return InkWell(
      onTap: () => showPlayer(context, p),
      child: Row(
        spacing: 14,
        children: [
          ShirtBack(null, size: large ? 76 : 84, name: lastName(p.name), number: p.shirt),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                if (large)
                  OneLine(space < 0 ? p.name : p.name.replaceRange(space, space + 1, '\n'), big(23, color: Shade.cream), lines: 2)
                else
                  OneLine(p.name, big(30, color: Shade.cream)),
                Row(
                  spacing: 7,
                  children: [
                    RoleDisc(p.kind, size: 22),
                    if (friendly && p.overseas) const Icon(Icons.flight, color: Shade.cream, size: 16, semanticLabel: 'Overseas'),
                    Expanded(child: OneLine(large ? roleText(p) : '${roleText(p)}, ${p.age}, ${p.nation}', kind)),
                  ],
                ),
                for (final line
                    in large
                        ? ['${p.age}, ${p.nation}', capped, if (!friendly) ?form]
                        : [
                            [capped, if (!friendly) ?form].join(', '),
                          ])
                  OneLine(line, about),
              ],
            ),
          ),
          if (!large) const Icon(Icons.chevron_right, color: Shade.cream),
        ],
      ),
    );
  }
}

// ---------- On the sand ----------

/// The highest bid and whose it is, or the price to start at, and how far you can go. As high whatever it says.
class _Highest extends StatelessWidget {
  const _Highest(this.room, this.lot, this.player);
  final Room room;
  final Lot lot;
  final Player player;

  /// The longest sentence with which the server refuses a bid.
  static const _longest = 'This bid would leave too little money for a team to complete its squad.';

  @override
  Widget build(BuildContext context) {
    final leader = room.cup.team(lot.leader), own = room.own;
    const wide = 74.0, high = wide * 310 / 272;
    final scaler = MediaQuery.textScalerOf(context), figure = big(42, height: 1.08);
    final (what, whose) = leader == null
        ? ('Starting price', 'No bids yet')
        : leader.id == room.you.team
        ? ('Highest bid', 'Yours')
        : ('Highest bid', leader.name);
    return Row(
      crossAxisAlignment: own == null ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      spacing: 16,
      children: [
        // As high as a shirt from the start, so that the first bid moves nothing.
        SizedBox(
          width: wide,
          height: high,
          child: leader == null
              ? Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: Shade.line, shape: BoxShape.circle),
                    child: Padding(padding: EdgeInsets.all(16), child: Icon(Icons.gavel, size: 32)),
                  ),
                )
              : TweenAnimationBuilder(
                  key: ValueKey((lot.player, lot.round, lot.leader, lot.price)),
                  tween: Tween(begin: Motion.still ? 1.0 : 0.0, end: 1.0),
                  duration: Motion.long,
                  curve: Curves.easeOutCubic,
                  builder: (_, at, child) => Transform.translate(offset: Offset(0, -14 * (1 - at)), child: child),
                  child: _auctionTeamBadge(room, leader, high, emblem: true),
                ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                what,
                style: TextStyle(fontSize: 15, height: 1.2, fontWeight: FontWeight.w500, color: Shade.ink),
              ),
              SizedBox(
                key: const ValueKey('highest'),
                width: double.infinity,
                height: scaler.scale(42) * 1.08,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Roll(lot.price ?? player.basePrice, shortMoney, key: ValueKey((lot.player, lot.round)), style: figure),
                ),
              ),
              // Below the price, so that a long name does not move it.
              _AsHighAs(whose, ['Yours', for (final t in room.cup.teams) t.name], fontWeight: FontWeight.w600),
              if (own != null)
                _AsHighAs(whyNoBid(room, lot) ?? 'You can bid up to ${mostText(own.mostToBid ?? own.left)}', const [
                  _longest,
                ], fontSize: 14),
            ],
          ),
        ),
      ],
    );
  }
}

/// Words with the room of the longest of [others], so that nothing below them moves when they change.
class _AsHighAs extends StatelessWidget {
  const _AsHighAs(this.text, this.others, {this.fontSize = 15, this.fontWeight});
  final String text;
  final List<String> others;
  final double fontSize;
  final FontWeight? fontWeight;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: fontSize, height: 1.2, color: Shade.ink, fontWeight: fontWeight);
    return Stack(
      children: [
        for (final other in others) Visibility.maintain(visible: false, child: Text(other, style: style)),
        Text(text, style: style),
      ],
    );
  }
}

/// What was bid before the highest bid, the latest first, and until then how many of this kind there are. As high with any number
/// of rows.
class _Bids extends StatelessWidget {
  const _Bids(this.room, this.lot, this.player);
  final Room room;
  final Lot lot;
  final Player player;

  static const _rows = 3;

  @override
  Widget build(BuildContext context) {
    final before = [
      for (final b in lot.bids)
        if (b.price == null || b.price != lot.price) b,
    ];
    final bids = before.where((b) => b.price != null).length, scaler = MediaQuery.textScalerOf(context);
    final rows = bids == 0
        ? [for (final (name, value) in _facts(context.session.players)) _row(context, name, value)]
        : [
            for (final b in before.take(_rows))
              if (room.cup.team(b.team) case final team?)
                _row(
                  context,
                  b.team == room.you.team ? 'You' : team.name,
                  b.price == null ? 'More time' : shortMoney(b.price!),
                  lead: _auctionTeamBadge(room, team, 34),
                ),
          ];
    final each = max(48.0, largeText(context) ? scaler.scale(16) * 1.3 + scaler.scale(18) * 1.2 + 14 : 0.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SandHead('Earlier bids', aside: Text(bids == 0 ? 'None yet' : count(bids, 'bid'))),
        RowCard([
          SizedBox(
            key: const ValueKey('earlier bids'),
            height: each * _rows,
            child: Column(
              children: [
                for (final (i, row) in rows.indexed)
                  SizedBox(
                    height: bids == 0 ? each * _rows / rows.length : each,
                    child: SandLine(last: i == rows.length - 1, child: row),
                  ),
              ],
            ),
          ),
        ]),
      ],
    );
  }

  List<(String, String)> _facts(Map<String, Player> pool) {
    final own = room.own, kinds = Player.kinds[player.kind];
    Iterable<Player> alike(Iterable<String> ids) => ids.map((id) => pool[id]).nonNulls.where((p) => p.kind == player.kind);
    final coming = alike(lot.coming), now = coming.where((p) => p.set == player.set).length;
    final (needed, need) = player.role == 'Keeper'
        ? ('Wicketkeepers', own?.needs?['keepers'])
        : player.bowl != null
        ? ('Bowlers', own?.needs?['bowlers'])
        : ('Players', own?.needs?['players']);
    return [
      if (own != null)
        ('$kinds in your squad', '${alike(own.squad.map((s) => s.player)).length}')
      else
        (
          '$kinds sold so far',
          '${alike([for (final r in room.cup.results)
            if (r.team != null) r.player]).length}',
        ),
      if (need != null) ('$needed you still need', need == 0 ? 'None' : '$need'),
      ('$kinds to come', lot.set == null ? '${coming.length}' : '$now in this set, ${coming.length - now} later'),
    ];
  }

  static Widget _row(BuildContext context, String name, String value, {Widget? lead}) {
    final large = largeText(context), title = OneLine(name, bold.copyWith(fontSize: 16, height: 1.3, color: Shade.ink));
    final said = lead == null || value == 'More time'
        ? bold.copyWith(fontSize: 15, height: 1.3, color: Shade.ink)
        : big(20, color: Shade.ink);
    return Row(
      spacing: 12,
      children: [
        ?lead,
        Expanded(
          child: large
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [title, OneLine(value, said.copyWith(fontSize: 18, height: 1.2))],
                )
              : title,
        ),
        if (!large) Text(value, style: said),
      ],
    );
  }
}

/// For the organiser: the clocks, and the ways to end.
class _Run extends StatelessWidget {
  const _Run(this.room, this.lot);
  final Room room;
  final Lot lot;

  @override
  Widget build(BuildContext context) {
    final you = room.you, late = lot.accelerated && lot.round > 0, short = late && lot.problem != null;
    final end = short
        ? 'Finish with short squads'
        : late
        ? 'Finish accelerated auction'
        : 'End auction';
    // A shared contest goes on until all squads are there, and one's own is completed in another way.
    final ends = !you.can('completeConquest') && you.codeOf('endAuction') != 'dominion_auction_running';
    void pace(String name, int n) => attempt(context, () => room.act('pace', 'PUT', 'auction/pace', {name: n}));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SandHead('Run the auction'),
        SandCard([
          Text('Time per player, in seconds', style: sandText),
          const SizedBox(height: 6),
          Choice(const [5, 10, 15, 20], lot.bidMs ~/ 1000, (n) => pace('bidSeconds', n)),
          if (!lot.fixedBreak) ...[
            const SizedBox(height: 14),
            if (room.cup.onDemand) ...[
              BreakPick(lot.breakMs ~/ 60000, (n) => pace('breakMinutes', n)),
              const SizedBox(height: 6),
              Text('Applies to the current break and later sets', style: sandText),
            ] else ...[
              Text('Break between sets, in minutes', style: sandText),
              const SizedBox(height: 6),
              Choice(const [1, 2, 3, 5, 10], lot.breakMs ~/ 60000, (n) => pace('breakMinutes', n)),
            ],
          ],
        ]),
        if (you.can('accelerate') && !room.cup.onDemand) ...[
          const SizedBox(height: 14),
          Go('Start accelerated auction', () async {
            final sure = await confirm(
              context,
              title: 'Start accelerated auction?',
              body:
                  'All unsold and unoffered players will be available for nominations. '
                  '${lot.phase == 'bidding' ? 'The current player will finish bidding first. ' : ''}'
                  'Managers can nominate up to 10 players for each round.',
              yes: 'Start it',
            );
            if (sure) await room.act('accelerate', 'POST', 'auction/accelerate');
          }, primary: false),
        ],
        if (ends) ...[
          const SizedBox(height: 14),
          Go(
            end,
            you.can('endAuction')
                ? () async {
                    // The state the organiser decides on, not one that arrives while the question is open.
                    final seen = room.version;
                    final sure = await confirm(
                      context,
                      title: short ? 'Finish with short squads?' : 'End the auction?',
                      body: short
                          ? 'The remaining affordable unsold players will be assigned at base price. The auction will finish and teams can '
                                'recover through trading. Temporary stand-ins will be available if needed to field a legal side.'
                          : late
                          ? 'The current player goes to the highest bidder. Teams with incomplete squads are automatically assigned suitable '
                                'unsold players at their base prices, within their remaining budgets. Trading opens once every squad is complete.'
                          : 'The player up for sale goes to the highest bid. Managers stop buying, and the computer teams finish buying at '
                                'once. Trading opens after.',
                      yes: end,
                      danger: true,
                    );
                    if (sure) await room.act('endAuction', 'POST', 'auction/end', short ? {'problemSeen': seen} : null);
                  }
                : null,
            primary: false,
          ),
          if (you.why('endAuction') != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(you.why('endAuction')!, textAlign: TextAlign.center, style: sandText),
            ),
        ],
      ],
    );
  }
}

/// After the auction: the dearest players, and what each team spent of the money that all began with.
class AuctionPrices extends StatelessWidget {
  const AuctionPrices(this.room, {super.key});
  final Room room;

  @override
  Widget build(BuildContext context) {
    final pool = context.session.players, own = room.own;
    final sold = [
      for (final r in room.cup.results)
        if (r.team != null) r,
    ]..sort((a, b) => b.price! - a.price!);
    final teams = [
      for (final t in room.cup.teams)
        if (!t.removed) t,
    ]..sort((a, b) => a.left - b.left);
    return SandList('prices', [
      Row(
        spacing: 16,
        children: [
          if (own != null) Shirt(own.jersey, own.emblem, size: 96),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text('The auction is over', style: big(28)),
                Text(
                  own == null
                      ? '${count(sold.length, 'player')} sold'
                      : 'You bought ${count(own.players, 'player')}, ${shortMoney(own.left)} left',
                  style: sandText,
                ),
              ],
            ),
          ),
        ],
      ),
      if (sold.isNotEmpty)
        FigureTable('Highest prices', priced, [
          for (final r in sold.take(3))
            if (pool[r.player] case final p?) PlayerRow.price(p, r.price, about: room.cup.team(r.team)?.name, lines: 2),
        ]),
      if (room.cup.j['purse'] case final int purse)
        SandPart('Spending', aside: Text('Of ${shortMoney(purse)} each'), [
          for (final t in teams)
            BarRow(
              t.name,
              1 - t.left / purse,
              shortMoney(purse - t.left),
              about: '${t.id == own?.id ? 'You, ' : ''}${shortMoney(t.left)} left',
              lead: _auctionTeamBadge(room, t, 34),
              own: t.id == own?.id,
              wide: 72,
              onTap: () => showSquad(context, room, t.id),
              last: t == teams.last,
            ),
        ]),
    ]);
  }
}
