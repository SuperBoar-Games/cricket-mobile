/// The auctions of regional contests that go on while other pages are open: how they stand, and the way back.
library;

import 'package:material_ui/material_ui.dart';

import 'countdown.dart';
import 'cup.dart' show CupLink;
import 'models.dart';
import 'recruitment.dart';
import 'room.dart';
import 'scene.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

class FollowedAuctions extends StatefulWidget {
  const FollowedAuctions(this.links, {super.key, required this.pages, required this.within, required this.back, required this.close});

  /// Those whose own page is not there.
  final List<CupLink> links;

  /// What it stands under.
  final Widget pages;

  /// Where a sheet opens, so that it lies on the pages and not on the menu.
  final BuildContext? Function() within;
  final void Function(CupLink link) back, close;

  @override
  State<FollowedAuctions> createState() => _FollowedAuctionsState();
}

class _FollowedAuctionsState extends State<FollowedAuctions> {
  late final Session _session = context.session;
  final _rooms = <int, (CupLink, Room)>{};

  @override
  void didUpdateWidget(FollowedAuctions old) {
    super.didUpdateWidget(old);
    final wanted = {for (final link in widget.links) link.id};
    for (final id in [..._rooms.keys]) {
      if (!wanted.contains(id)) _leave(id);
    }
    for (final link in widget.links) {
      if (_rooms.containsKey(link.id)) continue;
      final CupLink(:id, :code) = link;
      final room = _session.cups.enter('$id ${code ?? ''}', () => Room(_session.api, _session.link, id, code: code, me: _session.user!.id))
        ..addListener(_look);
      _rooms[id] = (link, room);
    }
  }

  void _leave(int id) {
    final (_, room) = _rooms.remove(id)!;
    room.removeListener(_look);
    _session.cups.leave(room);
  }

  static bool _runs(Room room) => room.loaded && room.cup.auction != null && room.you.team != null;

  /// The one that is over is not followed any more.
  void _look() {
    if (!mounted) return;
    for (final (link, room) in [..._rooms.values]) {
      if (room.gone || room.loaded && !_runs(room)) widget.close(link);
    }
    setState(() {});
  }

  @override
  void dispose() {
    [..._rooms.keys].forEach(_leave);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The keyboard has its place, as with the bar of a match.
    final shown = MediaQuery.viewInsetsOf(context).bottom > 0
        ? const <(CupLink, Room)>[]
        : [
            for (final entry in _rooms.values)
              if (_runs(entry.$2)) entry,
          ];
    return Column(
      children: [
        Expanded(
          child: MediaQuery.removePadding(context: context, removeBottom: shown.isNotEmpty, child: widget.pages),
        ),
        if (shown.isNotEmpty)
          Material(
            color: Shade.dark,
            child: SafeArea(
              top: false,
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: Column(mainAxisSize: MainAxisSize.min, children: [for (final (link, room) in shown) _bar(link, room)]),
              ),
            ),
          ),
      ],
    );
  }

  static String _saleOf(Room room, Map<String, Player> players) {
    final lot = room.cup.auction!, price = lot.price ?? lot.nextBid;
    return switch (lot.phase) {
      'nominating' => 'Nominations',
      'break' => 'Set break',
      _ => [players[lot.player]?.name ?? 'Bidding', if (price != null && price > 0) shortMoney(price)].join(' · '),
    };
  }

  Widget _bar(CupLink link, Room room) {
    final lot = room.cup.auction!;
    Widget line(String text, TextStyle style) => Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                line(room.cup.name, bold.copyWith(color: Shade.cream)),
                line('${lot.paused ? 'Paused · ' : ''}${_saleOf(room, _session.players)}', seaText),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (!lot.paused) Countdown.lot(lot, link: room.link, size: 44, face: Face.disc),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Shade.gold, foregroundColor: Shade.dark),
            onPressed: () => widget.back(link),
            child: const Text('Back to auction'),
          ),
          if (ContestControls.any(room))
            IconButton(
              tooltip: 'Auction controls',
              onPressed: () {
                if (widget.within() case final pages?) openSheet<void>(pages, _Controls(room)).ignore();
              },
              icon: const Icon(Icons.more_vert, color: Shade.cream),
            )
          else
            const SizedBox(width: 12),
        ],
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls(this.room);
  final Room room;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: room,
    builder: (context, _) => Sheet(room.loaded ? room.cup.name : 'Auction', [
      if (!room.loaded || room.cup.auction == null)
        const Text('This auction is over.', style: seaText)
      else ...[
        if (room.you.autoRecruit) const Text('Auto auction is on', style: seaText),
        ContestControls(room, inline: true),
      ],
    ]),
  );
}
