/// A match that is on, in three lines: what kind it is, and both sides with who bats and the score. For the home page, the
/// inbox and your matches.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'game.dart' show oversText;
import 'mine.dart';
import 'models.dart';
import 'scene.dart';
import 'seen.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

/// What a cup is part of. A friendly one is of none and has a name of its own.
const competitions = {'season': 'Tournament', 'glory': 'Glory', 'immortal': 'Immortal'};

String kindOf(Json match, Mine mine) =>
    competitions[match['competition']] ??
    (match['cup'] == null ? 'Quick match' : mine.cups?.where((c) => c.id == match['cup']).firstOrNull?.name ?? 'Friendly');

class LiveChip extends StatelessWidget {
  const LiveChip({super.key, this.small = false});
  final bool small;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(color: Color(0xffc4303c), borderRadius: BorderRadius.all(Radius.circular(99))),
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: small ? 6 : 9, vertical: small ? 1 : 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          if (!small)
            const DecoratedBox(
              decoration: BoxDecoration(color: Shade.cream, shape: BoxShape.circle),
              child: SizedBox.square(dimension: 7),
            ),
          Text(
            'Live',
            style: TextStyle(fontSize: small ? 10.5 : 13, height: 1.35, fontWeight: FontWeight.w700, color: Shade.cream),
          ),
        ],
      ),
    ),
  );
}

/// [names] are those of both sides as the server numbers them; [first] stands above. Its rows are there before the score is,
/// so that nothing moves when it comes.
class Scoreboard extends StatelessWidget {
  const Scoreboard(this.kind, this.names, this.stand, {super.key, this.first = 0});
  final String kind;
  final List<String> names;
  final Stand? stand;
  final int first;

  @override
  Widget build(BuildContext context) {
    final soft = seaText.copyWith(fontWeight: FontWeight.w600);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 3,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                const LiveChip(),
                Flexible(child: Whole(kind, lines: 1, style: soft)),
              ],
            ),
            if (stand case final now?)
              Text(
                now.batting == null
                    ? 'About to start'
                    : now.target == null
                    ? 'First innings'
                    : 'Target ${now.target}',
                style: soft.copyWith(color: Shade.cream),
              ),
          ],
        ),
        const SizedBox(height: 1),
        for (final of in [first, 1 - first]) _side(context, of),
      ],
    );
  }

  Widget _side(BuildContext context, int of) {
    final now = stand, bats = now?.batting == of, card = now?.sides[of], jersey = now?.jerseys.elementAtOrNull(of);
    final ink = bats ? Shade.cream : Shade.onSea;
    return MergeSemantics(
      child: Row(
        spacing: 8,
        children: [
          SizedBox(width: 24, height: 27, child: jersey == null || jersey.isEmpty ? null : Shirt(jersey, null, size: 26)),
          Expanded(
            child: Row(
              spacing: 8,
              children: [
                Flexible(
                  child: Whole(
                    names[of],
                    lines: largeText(context) ? 2 : 1,
                    style: big(18, color: names[of] == 'You' ? ink : Shade.cream),
                  ),
                ),
                if (bats)
                  Semantics(
                    label: 'Batting',
                    child: const Art('Batter', size: 17, color: Shade.gold),
                  ),
              ],
            ),
          ),
          if (card != null) ...[
            Text('${oversText(card.balls)} ov', style: seaText.copyWith(fontSize: 13)),
            Text('${card.runs}/${card.wickets}', style: big(19, color: bats ? Shade.gold : Shade.onSea)),
          ] else if (now?.batting != null)
            const Text('Yet to bat', style: seaText),
        ],
      ),
    );
  }
}

/// The [Scoreboard] of a match of yours, which the server names in its list.
class OwnScore extends StatelessWidget {
  const OwnScore(this.match, this.mine, {super.key});
  final Json match;
  final Mine mine;

  @override
  Widget build(BuildContext context) {
    final int side = match['side'];
    return Scoreboard(
      kindOf(match, mine),
      [side == 0 ? 'You' : match['host'], side == 1 ? 'You' : match['guest']],
      mine.scores[match['id']],
      first: side,
    );
  }
}

/// Asks for the scores of what is on again and again while somebody sees it.
class KeepScores extends StatefulWidget {
  const KeepScores(this.mine, {super.key, required this.child});
  final Mine mine;
  final Widget child;

  @override
  State<KeepScores> createState() => _KeepScoresState();
}

class _KeepScoresState extends State<KeepScores> {
  late final Timer _asking = Timer.periodic(const Duration(seconds: 10), (_) {
    if (seenNow(context) && context.session.user != null) widget.mine.askScores().ignore();
  });

  @override
  void initState() {
    super.initState();
    _asking;
  }

  @override
  void dispose() {
    _asking.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
