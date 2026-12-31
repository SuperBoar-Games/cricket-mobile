/// A Friendly manager's private auction bookmarks and the reminder when a saved player is on sale.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'room.dart';
import 'scene.dart';
import 'seen.dart';
import 'session.dart';
import 'widgets.dart';

const auctionShortlistLimit = 10;

class ShortlistButton extends StatelessWidget {
  const ShortlistButton(this.room, this.player, {super.key});
  final Room room;
  final Player player;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([room.shortlist, room.shortlistBusy]),
    builder: (context, _) {
      final list = room.shortlist.value, saved = list?.contains(player.id) ?? false;
      final full = room.activeShortlist.length >= auctionShortlistLimit;
      return IconButton(
        tooltip: saved
            ? 'Remove ${player.name} from shortlist'
            : full
            ? 'Shortlist full'
            : 'Shortlist ${player.name}',
        icon: Icon(saved ? Icons.bookmark : Icons.bookmark_outline, color: Shade.dark),
        onPressed: list == null || room.shortlistBusy.value || !saved && full
            ? null
            : () => attempt(context, () => room.changeShortlist(player.id, add: !saved)),
      );
    },
  );
}

/// Visible on all tabs of the cup without covering its bid bar.
class FriendlyLotReminder extends StatefulWidget {
  const FriendlyLotReminder(this.room, this.viewLot, this.child, {super.key});
  final Room room;
  final VoidCallback viewLot;
  final Widget child;

  @override
  State<FriendlyLotReminder> createState() => _FriendlyLotReminderState();
}

class _FriendlyLotReminderState extends State<FriendlyLotReminder> {
  (int, String)? _showing;
  Timer? _timer;
  bool _queued = false;

  @override
  void initState() {
    super.initState();
    widget.room.addListener(_check);
    widget.room.shortlist.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.room.loadShortlist().ignore();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    TickerMode.valuesOf(context);
    _check();
  }

  void _check() {
    if (_queued) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (!mounted) return;
      final room = widget.room, lot = room.loaded ? room.cup.auction : null, id = lot?.player;
      if (lot == null || id == null || lot.phase != 'bidding' || !room.activeShortlist.contains(id)) {
        _hide();
        return;
      }
      if (!seenNow(context)) return;
      final next = (lot.round, id);
      if (_showing == next) return;
      final session = context.session;
      if (!session.markShortlistedLot(room.id, lot.round, id)) {
        _hide();
        return;
      }
      _timer?.cancel();
      setState(() => _showing = next);
      _timer = Timer(const Duration(seconds: 6), _hide);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _hide() {
    _timer?.cancel();
    if (mounted && _showing != null) setState(() => _showing = null);
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.room.removeListener(_check);
    widget.room.shortlist.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      if (_showing case (_, final player))
        Positioned(
          top: 8,
          left: 12,
          right: 12,
          child: Material(
            elevation: 3,
            color: Shade.dark,
            borderRadius: BorderRadius.circular(14),
            child: SafeArea(
              top: false,
              bottom: false,
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  const Icon(Icons.bookmark, color: Shade.gold),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text('${context.session.players[player]?.name ?? player} is up for auction', style: seaText),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      _hide();
                      widget.viewLot();
                    },
                    child: const Text('View lot', style: TextStyle(color: Shade.gold)),
                  ),
                  IconButton(
                    onPressed: _hide,
                    tooltip: 'Dismiss reminder',
                    icon: const Icon(Icons.close, color: Shade.cream),
                  ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}
