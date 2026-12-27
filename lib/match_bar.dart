/// Leads back to the match that was left while it was on.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'game.dart';
import 'scene.dart';
import 'session.dart';
import 'theme.dart';

/// It asks for the score and does not watch the match: the server takes a manager who watches for one who is there to lead the side.
class MatchBar extends StatefulWidget {
  const MatchBar(this.match, {super.key, required this.pages, required this.back, required this.close});

  /// None while there is nothing to lead back to.
  final int? match;

  /// What it stands under.
  final Widget pages;
  final VoidCallback back, close;

  @override
  State<MatchBar> createState() => _MatchBarState();
}

class _MatchBarState extends State<MatchBar> {
  static const _every = Duration(seconds: 10);
  Timer? _asking;
  Game? _game;

  @override
  void didUpdateWidget(MatchBar old) {
    super.didUpdateWidget(old);
    if (old.match == widget.match) return;
    _asking?.cancel();
    _game = null;
    if (widget.match == null) return;
    _asking = Timer.periodic(_every, (_) => _ask());
    _ask();
  }

  Future<void> _ask() async {
    if ((WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) != AppLifecycleState.resumed) return;
    final match = widget.match;
    try {
      final game = Game(await context.session.api.get('/v1/matches/$match', again: true));
      if (!mounted || match != widget.match) return;
      const {'toss', 'teams', 'playing'}.contains(game.status) ? setState(() => _game = game) : widget.close();
    } on NoAnswer {
      // The score stays as it is until there is a connection.
    } on Refused catch (e) {
      if (mounted && match == widget.match && e.gone) widget.close();
    }
  }

  @override
  void dispose() {
    _asking?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The keyboard has its place, and the pages reckon with the foot of the screen.
    final game = MediaQuery.viewInsetsOf(context).bottom > 0 ? null : _game;
    return Column(
      children: [
        Expanded(
          child: MediaQuery.removePadding(context: context, removeBottom: game != null, child: widget.pages),
        ),
        if (game != null) _bar(game),
      ],
    );
  }

  Widget _bar(Game game) {
    final card = game.play?.cards.lastOrNull;
    return Material(
      color: Shade.dark,
      child: SafeArea(
        top: false,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        card == null ? '${game.name(0)} v ${game.name(1)}' : game.name(card.batting),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: bold.copyWith(color: Shade.cream),
                      ),
                      Text(
                        card == null ? 'About to start' : '${card.runs}/${card.wickets}, ${oversText(card.balls)} overs',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: seaText,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Shade.gold, foregroundColor: Shade.dark),
                  onPressed: widget.back,
                  child: const Text('Back to match'),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: widget.close,
                  icon: const Icon(Icons.close_rounded, color: Shade.cream),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
