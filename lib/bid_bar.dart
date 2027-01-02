/// The bar in reach of the thumb during an auction: the clock, who is on sale, the price, and what you can do.
library;

import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'countdown.dart';
import 'models.dart';
import 'motion.dart';
import 'room.dart';
import 'scene.dart';
import 'seen.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

/// It looks the same on every part of the cup and in every state: each part has its own box, and what cannot be used now is
/// only switched off.
class AuctionBar extends StatefulWidget {
  const AuctionBar(this.room, {super.key});
  final Room room;

  @override
  State<AuctionBar> createState() => _AuctionBarState();
}

class _AuctionBarState extends State<AuctionBar> {
  static const _saleShown = Duration(milliseconds: 2500);

  /// The last sale that was in sight, and whether a new one is told now.
  Object? _sale;
  Timer? _telling;

  /// Whether the clock ran out. Nobody can bid until the server says what comes next.
  bool _over(Lot lot) => lot.endsAt != null && _room.link.until(lot.endsAt!) <= 0;

  Room get _room => widget.room;
  late final _news = Listenable.merge([_room, _room.link, _room.nominees]);

  /// A part of the bar, which alone is built again when a bid changes [what] it shows.
  Widget _told(Object? Function() what, WidgetBuilder part) => Told(_news, () => _room.loaded ? what() : null, part);

  Object? get _key => switch (_room.loaded ? _room.cup.results.firstOrNull : null) {
    final last? => (last.player, _room.cup.results.length),
    null => null,
  };

  @override
  void initState() {
    super.initState();
    _sale = _key;
    _room.addListener(_heard);
  }

  void _heard() {
    final now = _key;
    if (now == _sale) return;
    _sale = now;
    _telling?.cancel();
    setState(() => _telling = now == null ? null : Timer(_saleShown, () => setState(() => _telling = null)));
  }

  void _second(int left, Lot lot) {
    if (lot.phase == 'bidding' && left > 0 && left <= 3) context.session.play('tick');
    // The clock may say this while the page is being built.
    if (left == 0) scheduleMicrotask(() => mounted ? setState(() {}) : null);
  }

  @override
  void dispose() {
    _telling?.cancel();
    _room.removeListener(_heard);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Told(_news, () => (_room.turn, _room.link.offline, _room.nominees.value, _room.busy.contains('nominate')), (context) {
        final lot = _room.loaded ? _room.cup.auction : null;
        if (lot == null) return const SizedBox();
        return MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.25,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: RepaintBoundary(
              child: Night(floats: true, padding: const EdgeInsets.all(8), child: _parts(context, lot)),
            ),
          ),
        );
      });

  Widget _parts(BuildContext context, Lot lot) {
    final room = _room, you = room.you, own = room.own;
    final bidding = lot.phase == 'bidding', nominating = lot.phase == 'nominating';
    final player = bidding ? context.session.players[lot.player] : null;
    final chosen = room.chosen(lot);
    // These change with a bid, and are asked for afresh by each part.
    ({String title, String line, String main}) said() => _words(context, lot);
    bool may(String action) => bidding && !room.link.offline && !_over(lot) && room.you.can(action) && !room.busy.contains(action);
    int? limit() => bidding ? room.you.autoBidLimit : null;
    VoidCallback? act(String action, String path) => may(action)
        ? () => attempt(context, () => room.act(action, 'POST', 'auction/$path', {'player': lot.player, 'round': lot.round}))
        : null;
    final sale = _telling == null ? null : _sold(context);
    final title = bold.copyWith(fontSize: 16, height: 1.25, color: Shade.cream);
    final line = seaText.copyWith(fontSize: 13, height: 1.25), told = line.copyWith(height: 1.07);
    // Room for the title and two lines, as a sale has them, at any size of the letters.
    final top = max(48.0, OneLine.highOf(context, title) + 2 * OneLine.highOf(context, told));
    final figure = player != null
        ? _told(
            () => lot.price,
            (_) => Roll(
              lot.price ?? player.basePrice,
              shortMoney,
              // The next player starts at their own price instead of counting down from the last one's.
              key: ValueKey((lot.player, lot.round)),
              style: big(26, color: Shade.cream),
            ),
          )
        : nominating && you.can('nominate')
        ? Text('${chosen.length} of ${you.nominateMost}', style: big(26, color: Shade.cream))
        : const SizedBox();
    Widget clock(double size) =>
        _told(() => lot.endsAt, (_) => Countdown.lot(lot, link: room.link, size: size, face: Face.disc, onSecond: (s) => _second(s, lot)));
    if (own == null) return _watched(lot, clock(72), said, sale, figure, top + _gap + _foot);
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: _gap,
      children: [
        _Needs(room.cup, own, [for (final bought in own.squad) ?context.session.players[bought.player]], player),
        SizedBox(
          height: top,
          child: Row(
            children: [
              clock(48),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Fading(said().title, title, lines: 1),
                      // The title keeps its place whether one line follows or two.
                      SizedBox(
                        height: 2 * OneLine.highOf(context, told),
                        child: sale == null ? _told(() => said().line, (_) => _Fading(said().line, line)) : _Fading(sale, told, lines: 2),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                key: const ValueKey('price'),
                width: 86,
                height: 48,
                child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: figure),
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
        SizedBox(
          height: _foot,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Expanded(
                flex: 5,
                child: _told(
                  () => (said().main, may('bid'), lot.leader == own.id),
                  (_) => _Main(
                    said().main,
                    // The room writes each change into the lot it already has.
                    seen: () => Lot({...lot.j}),
                    leads: bidding && lot.leader == own.id,
                    act: nominating
                        ? !room.link.offline && you.can('nominate') && chosen.length >= you.nominateLeast && !room.busy.contains('nominate')
                              ? (_) =>
                                    attempt(context, () => room.act('nominate', 'PUT', 'auction/nominations', {'players': chosen.toList()}))
                              : null
                        : may('bid') && lot.nextBid != null
                        ? _bid
                        : null,
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: _told(
                  () => (limit(), may('autoBid')),
                  (_) => _Small(
                    Icons.my_location,
                    limit() == null ? _limitName : shortMoney(limit()!),
                    limit() != null || may('autoBid')
                        ? () => openSheet<void>(context, OnSea(child: _AutoBidSheet(room, Lot({...lot.j}))))
                        : null,
                    on: limit() != null,
                    label: limit() == null ? '$_limitName, off' : '$_limitName, ${shortMoney(limit()!)}',
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: _told(
                  () => (room.you.extraTimesLeft, may('extraTime')),
                  (_) => _Small(
                    Icons.timer_outlined,
                    '+30 s',
                    act('extraTime', 'extra-time'),
                    left: room.you.extraTimesLeft,
                    label: 'Add 30 seconds, ${room.you.extraTimesLeft} left',
                  ),
                ),
              ),
              Expanded(flex: 2, child: _told(() => may('pass'), (_) => _Small(Icons.close, 'Pass', act('pass', 'pass')))),
            ],
          ),
        ),
      ],
    );
  }

  String get _limitName => _room.cup.friendly ? 'Bid limit' : 'Auto bid';

  /// The space between the two rows of the bar, and the height of the lower one.
  static const _gap = 6.0, _foot = 50.0;

  /// The bar of who has no team here: as [high], with who leads in place of the buttons.
  Widget _watched(
    Lot lot,
    Widget clock,
    ({String title, String line, String main}) Function() said,
    String? sale,
    Widget figure,
    double high,
  ) {
    final style = seaText.copyWith(fontSize: 14, height: 1.25);
    Widget state(BuildContext _) {
      final leader = lot.phase == 'bidding' ? _room.cup.team(lot.leader) : null, line = said().line;
      final now = _room.link.offline
          ? 'Reconnecting'
          : sale ??
                (leader != null
                    ? '${lot.paused ? 'Paused, led' : 'Led'} by\n${leader.name}'
                    : lot.paused
                    ? 'Paused\n$line'
                    : line);
      return Row(
        spacing: 10,
        children: [
          if (leader != null && sale == null) Shirt(leader.jersey, leader.emblem, size: 46),
          Expanded(child: _Fading(now, style, lines: now.contains('\n') ? 2 : 1)),
        ],
      );
    }

    return SizedBox(
      height: high,
      child: Row(
        spacing: 12,
        children: [
          clock,
          Expanded(
            child: Semantics(
              container: true,
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    spacing: 10,
                    children: [
                      Expanded(child: _Fading(said().title, big(24, color: Shade.cream), lines: 1)),
                      SizedBox(
                        key: const ValueKey('price'),
                        width: 92,
                        height: 36,
                        child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: figure),
                      ),
                    ],
                  ),
                  Expanded(child: _told(() => (lot.leader, said().line), state)),
                ],
              ),
            ),
          ),
          const SizedBox(),
        ],
      ),
    );
  }

  /// A price that moved while the bid was on its way is in sight already, so nothing is said about it.
  void _bid(Lot seen) => attempt(context, () async {
    try {
      await _room.bid(seen);
    } on Refused catch (e) {
      if (e.code != 'price_moved') rethrow;
    }
  });

  String _sold(BuildContext context) {
    final last = _room.cup.results.first, buyer = _room.cup.team(last.team);
    final name = context.session.players[last.player]?.name ?? '';
    return buyer == null ? '$name\nunsold' : '$name, ${shortMoney(last.price ?? 0)}\nto ${buyer.id == _room.you.team ? 'you' : buyer.name}';
  }

  ({String title, String line, String main}) _words(BuildContext context, Lot lot) {
    final you = _room.you, own = _room.own, cup = _room.cup, pool = context.session.players;
    if (lot.phase == 'break') {
      return (
        title: opens(_room) ? 'Begins soon' : 'Break',
        line: 'Next: ${pool[lot.coming.firstOrNull]?.name ?? 'nominations'}',
        main: lot.paused
            ? 'Paused'
            : opens(_room)
            ? 'Waiting'
            : 'Break',
      );
    }
    if (lot.phase == 'nominating') {
      final yours = you.can('nominate');
      return (
        title: 'Nominations',
        line: yours ? 'Choose ${you.nominateLeast} to ${you.nominateMost} players' : 'Waiting for ${count(lot.waitingFor.length, 'team')}',
        main: _room.link.offline
            ? 'Reconnecting'
            : yours
            ? 'Nominate'
            : lot.paused
            ? 'Paused'
            : 'Waiting',
      );
    }
    final leader = cup.team(lot.leader), leads = own != null && lot.leader == own.id;
    final passed = own != null && lot.passed.contains(own.id);
    final outbid = own != null && lot.bids.any((b) => b.team == own.id && b.price != null);
    return (
      title: pool[lot.player]?.name ?? 'Next player',
      line:
          whyNoBid(_room, lot) ??
          (leader == null
              ? 'No bids yet'
              : leads
              ? 'You lead'
              // The name of a team can be long, so it comes last.
              : '${outbid ? 'Outbid' : 'Led'} by ${leader.name}'),
      main: _room.link.offline
          ? 'Reconnecting'
          : lot.paused
          ? 'Paused'
          : _room.busy.contains('bid')
          ? 'Bidding'
          : leads
          ? 'You lead'
          : passed
          ? 'Passed'
          : _over(lot)
          ? 'Waiting'
          : lot.nextBid == null
          ? 'Bid'
          : 'Bid ${shortMoney(lot.nextBid!)}',
    );
  }
}

/// Whether the first player is still to come.
bool opens(Room room) => room.cup.auction?.phase == 'break' && room.cup.auction!.round == 0 && room.cup.results.isEmpty;

/// What the rules have against a bid of yours, unless the button says it already.
String? whyNoBid(Room room, Lot lot) =>
    room.own == null || lot.paused || lot.leader == room.you.team || lot.passed.contains(room.you.team) ? null : room.you.why('bid');

/// Words in as many [lines] as they have, always as high: what is too long gets smaller letters instead of another line.
class OneLine extends StatelessWidget {
  const OneLine(this.text, this.style, {super.key, this.lines = 1});
  final String text;

  /// With its size and height.
  final TextStyle style;
  final int lines;

  static double highOf(BuildContext context, TextStyle style) => MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: highOf(context, style) * lines,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(text, semanticsLabel: text.replaceAll('\n', ' '), style: style),
    ),
  );
}

/// Words that change at their place with a short fade, which is not read out.
class _Fading extends StatelessWidget {
  const _Fading(this.text, this.style, {this.fits = false, this.lines});
  final String text;
  final TextStyle style;

  /// In the middle, and smaller when there is too little room, instead of cut at the end.
  final bool fits;

  /// As in [OneLine].
  final int? lines;

  @override
  Widget build(BuildContext context) => Semantics(
    label: text.replaceAll('\n', ' '),
    excludeSemantics: true,
    child: AnimatedSwitcher(
      duration: Motion.still ? Duration.zero : Motion.short,
      layoutBuilder: (now, before) =>
          Stack(alignment: fits ? Alignment.center : Alignment.centerLeft, children: eachOnce([...before, ?now])),
      child: KeyedSubtree(
        key: ValueKey(text),
        child: fits
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(text, style: style),
              )
            : lines != null
            ? OneLine(text, style, lines: lines!)
            : Whole(text, lines: 1, style: style),
      ),
    ),
  );
}

/// What a squad has of what it must have, and of the overseas players it may have. What the [player] on the block would fill
/// stands out.
class _Needs extends StatelessWidget {
  const _Needs(this.cup, this.own, this.squad, this.player);
  final Cup cup;
  final Team own;
  final List<Player> squad;
  final Player? player;

  @override
  Widget build(BuildContext context) {
    int of(String kind) => own.needs?[kind] ?? 0;
    final keepers = squad.where((p) => p.role == 'Keeper').length, bowlers = squad.where((p) => p.bowl != null).length;
    Widget art(String name, Color ink) => Art(name, size: 17, color: ink);
    Widget icon(IconData data, Color ink) => Icon(data, size: 17, color: ink);
    final rows = <(String, Widget Function(Color), int, int, bool, bool)>[
      ('Wicketkeepers', (ink) => art('Keeper', ink), keepers, keepers + of('keepers'), player?.role == 'Keeper', false),
      ('Bowlers', (ink) => art('pace', ink), bowlers, bowlers + of('bowlers'), player?.bowl != null, false),
      ('Players', (ink) => icon(Icons.group, ink), squad.length, squad.length + of('players'), false, false),
      ('Overseas, at most', (ink) => icon(Icons.flight, ink), squad.where((p) => p.overseas).length, cup.maxOverseas, false, true),
    ];
    return SizedBox(
      height: 28,
      child: Row(
        spacing: 6,
        children: [
          for (final (name, sign, has, needed, fits, most) in rows)
            if ((fits && has < needed, !most && has >= needed) case (final wanted, final done))
              if (wanted
                      ? Shade.dark
                      : done
                      ? const Color(0xff14381c)
                      : Shade.cream
                  case final ink)
                Expanded(
                  child: Semantics(
                    label: '$name, $has of $needed',
                    excludeSemantics: true,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: wanted
                            ? Shade.gold
                            : done
                            ? const Color(0xffcdebc8)
                            : const Color(0x1affffff),
                        borderRadius: const BorderRadius.all(Radius.circular(8)),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          spacing: 6,
                          children: [
                            sign(ink),
                            Text('$has/$needed', style: figures.copyWith(fontSize: 15, color: ink)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        ],
      ),
    );
  }
}

/// Bids the price that was on it when the finger came down, or sends what was nominated.
class _Main extends StatefulWidget {
  const _Main(this.text, {required this.seen, required this.leads, required this.act});
  final String text;
  final Lot Function() seen;
  final bool leads;
  final void Function(Lot seen)? act;

  @override
  State<_Main> createState() => _MainState();
}

class _MainState extends State<_Main> {
  Lot? _seen;

  @override
  Widget build(BuildContext context) {
    final act = widget.act;
    return Listener(
      onPointerDown: (_) => _seen = widget.seen(),
      child: Give(
        FilledButton(
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            disabledForegroundColor: widget.leads ? Shade.gold : Shade.onSea,
          ),
          onPressed: act == null
              ? null
              : () {
                  final seen = _seen ?? widget.seen();
                  _seen = null;
                  act(seen);
                },
          child: _Fading(widget.text, const TextStyle(fontSize: 18, height: 1.2), fits: true),
        ),
        on: act != null,
      ),
    );
  }
}

/// One of the smaller buttons, with how it stands below its name.
/// A sign with its word below, and how many times it is [left].
class _Small extends StatelessWidget {
  const _Small(this.sign, this.name, this.press, {this.on = false, this.left, this.label});
  final IconData sign;
  final String name;
  final int? left;
  final String? label;
  final VoidCallback? press;
  final bool on;

  @override
  Widget build(BuildContext context) => Give(
    FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: Size.zero,
        padding: const EdgeInsets.symmetric(horizontal: 3),
        backgroundColor: on ? Shade.gold : Shade.dark2,
        foregroundColor: on ? Shade.dark : Shade.cream,
        disabledBackgroundColor: Shade.dark2.withValues(alpha: 0.5),
        disabledForegroundColor: Shade.onSea.withValues(alpha: 0.75),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
      onPressed: press,
      child: Semantics(
        label: label ?? name,
        excludeSemantics: true,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  Icon(sign, size: 20),
                  if (left != null)
                    DecoratedBox(
                      decoration: const BoxDecoration(color: Shade.cream, borderRadius: BorderRadius.all(Radius.circular(99))),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5.5),
                        child: Text('$left', style: figures.copyWith(fontSize: 12, height: 1.5, color: Shade.dark)),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              Text(name, style: const TextStyle(fontSize: 13, height: 1.2)),
            ],
          ),
        ),
      ),
    ),
    on: press != null,
  );
}

class _AutoBidSheet extends StatefulWidget {
  const _AutoBidSheet(this.room, this.lot);
  final Room room;
  final Lot lot;

  @override
  State<_AutoBidSheet> createState() => _AutoBidSheetState();
}

class _AutoBidSheetState extends State<_AutoBidSheet> {
  final _target = TextEditingController();

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  Future<void> _set(int? limit) async {
    await widget.room.act('autoBid', 'PUT', 'auction/auto-bid', {'player': widget.lot.player, 'round': widget.lot.round, 'limit': limit});
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final limit = widget.room.you.autoBidLimit;
    final crore = double.tryParse(_target.text.trim());
    return Sheet('Auto bid for ${context.session.players[widget.lot.player]!.name}', [
      Text(
        limit == null ? 'Bids for this player up to your target. Only you see it.' : 'Auto bid is on up to ${money(limit)}.',
        style: seaText,
      ),
      if (limit == null) ...[
        TextField(
          controller: _target,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(hintText: 'Target', prefixText: '₹ ', suffixText: 'crore'),
        ),
        Go('Start', crore == null ? null : () => _set((crore * 100).round()), inline: true),
      ] else
        Go('Stop', () => _set(null), inline: true, danger: true),
    ]);
  }
}
