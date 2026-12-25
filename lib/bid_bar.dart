/// The bar in reach of the thumb during an auction: the clock, who is on sale, the price, and what you can do.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'countdown.dart';
import 'models.dart';
import 'motion.dart';
import 'room.dart';
import 'scene.dart';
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
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_room, _room.link, _room.nominees]),
    builder: (context, _) {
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
    },
  );

  Widget _parts(BuildContext context, Lot lot) {
    final room = _room, you = room.you, own = room.own, said = _words(context, lot);
    final bidding = lot.phase == 'bidding', nominating = lot.phase == 'nominating';
    final open = bidding && !room.link.offline && !_over(lot);
    final player = bidding ? context.session.players[lot.player] : null;
    final chosen = room.chosen(lot), limit = bidding ? you.autoBidLimit : null;
    VoidCallback? act(String action, String path) => open && you.can(action) && !room.busy.contains(action)
        ? () => attempt(context, () => room.act(action, 'POST', 'auction/$path', {'player': lot.player, 'round': lot.round}))
        : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        SizedBox(
          height: 48,
          child: Row(
            children: [
              Countdown.lot(lot, link: room.link, size: 48, face: Face.disc, onSecond: (s) => _second(s, lot)),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Fading(said.title, bold.copyWith(fontSize: 16, height: 1.25, color: Shade.cream)),
                      _Fading(_telling == null ? said.line : _sold(context), seaText.copyWith(fontSize: 13, height: 1.25)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                key: const ValueKey('price'),
                width: 86,
                height: 48,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: player != null
                      ? Roll(
                          lot.price ?? player.basePrice,
                          shortMoney,
                          // The next player starts at their own price instead of counting down from the last one's.
                          key: ValueKey((lot.player, lot.round)),
                          style: big(26, color: Shade.cream),
                        )
                      : nominating && you.can('nominate')
                      ? Text('${chosen.length} of ${you.nominateMost}', style: big(26, color: Shade.cream))
                      : const SizedBox(),
                ),
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
        SizedBox(
          height: 50,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Expanded(
                flex: 5,
                child: _Main(
                  said.main,
                  // The room writes each change into the lot it already has.
                  seen: () => Lot({...lot.j}),
                  leads: own != null && bidding && lot.leader == own.id,
                  act: nominating
                      ? you.can('nominate') && chosen.length >= you.nominateLeast && !room.busy.contains('nominate')
                            ? (_) =>
                                  attempt(context, () => room.act('nominate', 'PUT', 'auction/nominations', {'players': chosen.toList()}))
                            : null
                      : open && you.can('bid') && lot.nextBid != null && !room.busy.contains('bid')
                      ? _bid
                      : null,
                ),
              ),
              _Small(
                'Auto bid',
                limit == null ? 'Off' : shortMoney(limit),
                limit != null || open && you.can('autoBid')
                    ? () => openSheet<void>(context, OnSea(child: _AutoBidSheet(room, Lot({...lot.j}))))
                    : null,
                on: limit != null,
              ),
              _Small('+30 s', '${you.extraTimesLeft} left', act('extraTime', 'extra-time'), label: 'Add 30 seconds'),
              _Small('Pass', null, act('pass', 'pass')),
            ],
          ),
        ),
      ],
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
    // The name of a team can be long, so it comes last.
    return buyer == null ? '$name unsold' : '$name, ${shortMoney(last.price ?? 0)} to ${buyer.id == _room.you.team ? 'you' : buyer.name}';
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
        main: yours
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
          : own == null
          ? 'Watching'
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

/// Words that change at their place with a short fade, which is not read out.
class _Fading extends StatelessWidget {
  const _Fading(this.text, this.style, {this.fits = false});
  final String text;
  final TextStyle style;

  /// In the middle, and smaller when there is too little room, instead of cut at the end.
  final bool fits;

  @override
  Widget build(BuildContext context) => Semantics(
    label: text,
    excludeSemantics: true,
    child: AnimatedSwitcher(
      duration: Motion.still ? Duration.zero : Motion.short,
      layoutBuilder: (now, before) => Stack(alignment: fits ? Alignment.center : Alignment.centerLeft, children: [...before, ?now]),
      child: KeyedSubtree(
        key: ValueKey(text),
        child: fits
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(text, style: style),
              )
            : Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
      ),
    ),
  );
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
class _Small extends StatelessWidget {
  const _Small(this.name, this.state, this.press, {this.on = false, this.label});
  final String name;
  final String? state, label;
  final VoidCallback? press;
  final bool on;

  @override
  Widget build(BuildContext context) => Expanded(
    flex: 2,
    child: Give(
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
          label: [label ?? name, ?state].join(', '),
          excludeSemantics: true,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              children: [
                Text(name, style: const TextStyle(fontSize: 14, height: 1.2)),
                if (state != null) Text(state!, style: const TextStyle(fontSize: 12.5, height: 1.2)),
              ],
            ),
          ),
        ),
      ),
      on: press != null,
    ),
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
        limit == null ? 'Bids for this player up to your target. Only you see it.' : 'Bids are made for you up to ${money(limit)}.',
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
