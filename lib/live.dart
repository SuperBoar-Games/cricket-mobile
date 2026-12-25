/// The match while it is played: the score, the ground, the over ball by ball, and who is in the middle.
library;

import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ball_view.dart';
import 'game.dart';
import 'live_facts.dart';
import 'match_room.dart';
import 'models.dart';
import 'motion.dart';
import 'oval.dart';
import 'players.dart';
import 'scene.dart';
import 'session.dart';
import 'stumps.dart';
import 'theme.dart';
import 'widgets.dart';

const _splash = Duration(milliseconds: 1500);

extension Names on BuildContext {
  /// The short name of a player, or nothing when the pool does not have them.
  String who(String? id) => session.called[id] ?? shortName(session.players[id]?.name ?? '');

  /// The same for [Fits]: the short name with what comes [after] it, then the last name, with it and alone.
  List<String> names(String? id, [String after = '']) {
    final name = who(id), last = lastName(name);
    return ['$name$after', '$last$after', if (after.isNotEmpty) last];
  }
}

String phaseText(Play p) => switch (p.now.fieldPhase) {
  _ when p.superOver => 'Super Over',
  0 => p.powerplay?['surge'] ?? p.now.over >= 6 ? 'Power Surge' : 'Powerplay',
  1 => 'Middle overs',
  _ => 'Death overs',
};

/// The side with the bat, also before the first ball.
int battingIn(Game g) => g.play?.cards.lastOrNull?.batting ?? (g.tossChoice == 'bat' ? g.tossWinner! : 1 - (g.tossWinner ?? 0));

class LiveTab extends StatelessWidget {
  const LiveTab(this.room, {super.key});
  final MatchRoom room;

  @override
  Widget build(BuildContext context) {
    final play = room.game.play;
    return CustomScrollView(
      key: const PageStorageKey('live'),
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          // Larger words would leave no room for the ground.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: OnSea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 160),
                      child: Stack(
                        children: [
                          Positioned.fill(top: 40, child: BallView(room)),
                          if (play != null) Positioned(left: 12, right: 12, bottom: 0, child: _Now(play)),
                          Positioned(left: 16, right: 16, top: 8, child: _Said(room)),
                          Positioned(left: 16, right: 16, top: 4, child: IgnorePointer(child: _Splash(room))),
                        ],
                      ),
                    ),
                  ),
                  if (play != null) _Middle(room, play),
                  _Over(room),
                  if (play != null) LiveMore(room) else const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
        if (play != null) SliverToBoxAdapter(child: LiveFacts(room)),
      ],
    );
  }
}

/// Text whose characters roll when they change.
class Rolling extends StatelessWidget {
  const Rolling(this.text, this.style, {super.key});
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Semantics(
    label: text,
    child: ExcludeSemantics(
      child: ClipRect(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, c) in text.split('').indexed)
              AnimatedSwitcher(
                duration: Motion.still ? Duration.zero : Motion.long,
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, a) => SlideTransition(
                  position: Tween(begin: Offset(0, child.key == ValueKey('$i$c') ? 0.9 : -0.9), end: Offset.zero).animate(a),
                  child: FadeTransition(opacity: a, child: child),
                ),
                child: Text(c, key: ValueKey('$i$c'), style: style),
              ),
          ],
        ),
      ),
    ),
  );
}

/// The score under the open sky, in sight on every part of the page.
class ScoreLine extends StatelessWidget {
  const ScoreLine(this.room, {super.key});
  final MatchRoom room;

  @override
  Widget build(BuildContext context) {
    final g = room.game, card = g.play?.cards.lastOrNull;
    final balls = card?.balls ?? 0, runs = card?.runs ?? 0, limit = card?.limit ?? 120;
    String rate(num runs, int balls) => balls == 0 ? '0.00' : (runs * 6 / balls).toStringAsFixed(2);
    final chase = card != null && card.target > 0, needs = chase ? card.target - runs : 0, left = limit - balls;
    final overs = g.play?.superOver ?? false ? count(balls, 'ball') : countOvers(balls);
    final begun = (card?.deliveries ?? 0) > 0, all = g.play?.superOver ?? false ? count(limit, 'ball') : '${oversText(limit)} overs';
    final score = begun
        ? card!.at(runs, card.wickets, tight: true)
        : chase
        ? 'Needs ${card.target}'
        : 'Yet to start';
    final about = !begun
        ? (chase ? 'From $all, ${rate(needs, left)} an over' : 'They bat first, $all')
        : !chase
        ? '$overs of ${g.play?.superOver ?? false ? limit : oversText(limit)}, run rate ${rate(runs, balls)}'
        : needs <= 0
        ? 'Target reached, ${count(left, 'ball')} left'
        : '$overs, needs $needs from ${count(left, 'ball')}';
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 16, 0),
        child: Row(
          spacing: 12,
          children: [
            Shirt(g.teams[battingIn(g)].jersey, null, size: 60),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Rolling(score, big(42, color: Shade.dark, height: 1)),
                        ),
                      ),
                      if (begun && chase && needs > 0)
                        Text(
                          'Needs ${rate(needs, left)} an over\nScoring ${rate(runs, balls)}',
                          textAlign: TextAlign.end,
                          style: const TextStyle(fontSize: 13, height: 1.25, fontWeight: FontWeight.w600, color: Shade.dark),
                        ),
                    ],
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      about,
                      style: const TextStyle(fontSize: 14, height: 1.3, fontWeight: FontWeight.w600, color: Shade.dark),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// In the corners that the ground leaves free: the part of the innings, and what makes the next ball a special one.
class _Now extends StatelessWidget {
  const _Now(this.play);
  final Play play;

  @override
  Widget build(BuildContext context) {
    final p = play.now.pressure;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Sign(phaseText(play)),
          const Spacer(),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 4,
            children: [
              if (play.now.freeHit) const Sign('Free hit', gold: true),
              if (p >= 0.3) Sign(p < 0.6 ? 'Pressure' : 'High pressure'),
            ],
          ),
        ],
      ),
    );
  }
}

/// Who bowls to whom, and then what happened.
class _Said extends StatelessWidget {
  const _Said(this.room);
  final MatchRoom room;

  static String _with(String title, String about) {
    final text = about.endsWith('.') ? about.substring(0, about.length - 1) : about;
    return text.isEmpty ? title : '$title, ${text[0].toLowerCase()}${text.substring(1)}';
  }

  @override
  Widget build(BuildContext context) {
    final e = room.film.value?.event, b = e?.ball, seen = room.settled && b != null;
    final text = b == null
        ? 'The players are coming out'
        : !seen
        ? (room.checking ? 'The third umpire is checking' : '${context.who(b.bowler)} to ${context.who(b.batter)}')
        : b.out != null
        ? 'Out: ${outText(b, context.who)}'
        : _with(b.result, ballText(b, Oval(room.game.edge, b.over.isOdd), context.who));
    final out = seen && b.out != null;
    return Semantics(
      liveRegion: true,
      child: AnimatedSwitcher(
        duration: Motion.still ? Duration.zero : Motion.short,
        child: Center(
          key: ValueKey('${e?.number}${room.settled}${room.checking}'),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: out
                  ? Tone.dangerFill
                  : seen
                  ? Shade.gold
                  : Shade.dark,
              borderRadius: const BorderRadius.all(Radius.circular(18)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  text,
                  style: TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w600, color: seen && !out ? Shade.dark : Shade.cream),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The balls of this over, each dropping in as it is seen.
class _Over extends StatelessWidget {
  const _Over(this.room);
  final MatchRoom room;

  @override
  Widget build(BuildContext context) {
    final film = room.film.value?.event;
    final balls = [
      for (final e in room.events)
        if (e.ball case final b? when e.innings == film?.innings && b.over == film?.ball?.over) (e.number, b),
    ];
    final legal = balls.where((b) => b.$2.legal).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Row(
        spacing: 10,
        children: [
          Text('Over ${(film?.ball?.over ?? 0) + 1}', style: seaText),
          Expanded(
            child: SizedBox(
              // Also when wides make the balls smaller: the ground above fills what is left.
              height: BallDot.size,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  spacing: 7,
                  children: [
                    for (final (number, b) in balls)
                      TweenAnimationBuilder(
                        key: ValueKey(number),
                        tween: Tween(begin: 0.0, end: 1.0),
                        duration: Motion.still ? Duration.zero : Motion.long,
                        curve: Curves.easeOutBack,
                        builder: (_, t, child) => Transform.scale(scale: t, child: child),
                        child: BallDot(b),
                      ),
                    for (var i = legal; i < 6; i++) const BallDot(null),
                  ],
                ),
              ),
            ),
          ),
          Rolling('${balls.fold(0, (sum, b) => sum + b.$2.runs)}', big(20, color: Shade.cream)),
        ],
      ),
    );
  }
}

class BallDot extends StatelessWidget {
  const BallDot(this.ball, {super.key});
  final Ball? ball;

  static const size = 33.0;

  @override
  Widget build(BuildContext context) {
    final b = ball;
    final (fill, ink) = b == null
        ? (null, Shade.cream)
        : b.out != null
        ? (Turf.ball, Shade.cream)
        : b.boundary > 0
        ? (Shade.gold, Shade.dark)
        : (Shade.dark2, Shade.cream);
    return Semantics(
      label: b?.result,
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: fill,
          shape: BoxShape.circle,
          border: b == null ? Border.all(color: Shade.onSea.withValues(alpha: 0.35), width: 1.5) : null,
        ),
        child: FittedBox(
          child: Text(b?.mark ?? '', style: big(17, color: ink)),
        ),
      ),
    );
  }
}

/// The two batters beside each other, and below them the bowler and the partnership.
class _Middle extends StatelessWidget {
  const _Middle(this.room, this.play);
  final MatchRoom room;
  final Play play;

  @override
  Widget build(BuildContext context) {
    final players = context.session.players;
    // There is no card before the first ball.
    final now = play.now, card = play.cards.lastOrNull, own = card != null && card.batting == now.batting;
    final next = now.bowler ?? now.nextBowler;
    // Until the next one is chosen, whoever bowled the last over stays.
    final bowler = next ?? (own ? lastBall(room)?.bowler : null), bowled = own ? card.bowler(bowler) : null;
    _Figure? batter(String? id, {bool end = false}) {
      if (id == null) return null;
      final b = own ? card.batter(id) : null, faced = b != null && (b.balls > 0 || b.runs > 0);
      final about = faced ? count(b.balls, 'ball') : 'Timing ${players[id]?.bat['timing'] ?? 'unknown'}';
      return _Figure(id, faced ? '${b.runs}' : '', id == now.striker ? '$about, on strike' : about, end: end);
    }

    final bowls = bowled != null && (bowled.balls > 0 || bowled.runs > 0), control = players[bowler]?.bowl?['control'];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Column(
        children: [
          _Pair(batter(now.striker), batter(now.nonStriker, end: true)),
          // Between two overs, and always on a small phone, a break needs the room for its choices.
          if (room.game.stop == null || next != null && MediaQuery.sizeOf(context).height >= 700)
            _Pair(
              bowler == null
                  ? null
                  : _Figure(
                      bowler,
                      bowls ? '${bowled.wickets}/${bowled.runs}' : '',
                      bowls
                          ? '${countOvers(bowled.balls)}, ${count(bowled.dots, 'dot')}'
                          : [if (control != null) 'Control $control', now.bowler == null ? 'bowls next' : 'first over'].join(', '),
                    ),
              own && card.standBalls > 0
                  ? _Figure(null, '${card.standRuns}', count(card.standBalls, 'ball'), name: 'Partnership', end: true)
                  : null,
            ),
        ],
      ),
    );
  }
}

class _Pair extends StatelessWidget {
  const _Pair(this.left, this.right);
  final Widget? left, right;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 14,
    children: [
      // As high as a figure, also when there is none on both sides.
      Expanded(child: left ?? const SizedBox(height: 48)),
      Expanded(child: right ?? const SizedBox(height: 48)),
    ],
  );
}

/// A name with its number, and below it a few words.
class _Figure extends StatelessWidget {
  const _Figure(this.id, this.number, this.about, {this.name, this.end = false});
  final String? id, name;
  final String number, about;
  final bool end;

  @override
  Widget build(BuildContext context) {
    final p = context.session.players[id];
    return MergeSemantics(
      child: InkWell(
        onTap: p == null ? null : () => showPlayer(context, p),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Flexible(child: Fits(name == null ? context.names(id) : [name!], big(19, color: Shade.cream))),
                  if (number.isNotEmpty) Rolling(number, big(21, color: Shade.gold)),
                ],
              ),
              Fits([about, about.split(',').first], seaText.copyWith(height: 1.2)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The game's mark. The wicket has fallen already, so the ball is at the stumps from the start and the bails fly at once.
class _Bowled extends CustomPainter {
  _Bowled(this.play, this.ground) : super(repaint: play);
  final Animation<double> play;
  final Color ground;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.height / 54)
      ..translate(-1.5, -6);
    drawBowled(canvas, ground: ground, rim: true, fallen: Motion.still ? 1 : (play.value / 0.35).clamp(0.0, 1.0), ball: struck, trail: 14);
  }

  @override
  bool shouldRepaint(_Bowled old) => false;
}

/// A sign at the top edge of the ground for a wicket, a boundary or a milestone. The play below it stays in sight.
class _Splash extends StatefulWidget {
  const _Splash(this.room);
  final MatchRoom room;

  @override
  State<_Splash> createState() => _SplashState();
}

class _SplashState extends State<_Splash> with SingleTickerProviderStateMixin {
  late final _play = AnimationController(vsync: this, duration: _splash);
  (String, String, Color)? _what;

  @override
  void initState() {
    super.initState();
    widget.room.moment.addListener(_look);
  }

  void _look() {
    final e = widget.room.moment.value, what = e == null ? null : _of(e);
    if (what == null) return;
    setState(() => _what = what);
    _play.forward(from: 0);
    context.session.buzz(e!.ball?.out != null ? HapticFeedback.heavyImpact : HapticFeedback.mediumImpact);
  }

  (String, String, Color)? _of(Event e) {
    final b = e.ball;
    if (b == null) return null;
    if (b.out != null) return ('Wicket', outText(b, context.who), Tone.dangerFill);
    final line = ((e.j['bat'] as List?) ?? const []).cast<Json>().where((l) => l['player'] == b.batter).firstOrNull;
    final int runs = line?['runs'] ?? 0;
    for (final (mark, word) in const [(100, 'Century'), (50, 'Half-century')]) {
      if (runs >= mark && runs - b.bat < mark) return (word, '${context.who(b.batter)}, $runs from ${line!['balls']}', Shade.dark);
    }
    return switch (b.boundary) {
      6 => ('Six', context.who(b.batter), Shade.dark),
      4 => ('Four', context.who(b.batter), Shade.dark),
      _ => null,
    };
  }

  @override
  void dispose() {
    widget.room.moment.removeListener(_look);
    _play.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final what = _what;
    if (what == null) return const SizedBox();
    final (title, about, colour) = what;
    return AnimatedBuilder(
      animation: _play,
      builder: (context, child) {
        final t = _play.value;
        if (t == 0 || t == 1) return const SizedBox();
        final into = Motion.still ? 1.0 : Curves.easeOutBack.transform((t / 0.22).clamp(0, 1)), out = ((t - 0.8) / 0.2).clamp(0.0, 1.0);
        return Opacity(
          opacity: (t / 0.1).clamp(0.0, 1.0) * (1 - out),
          child: Transform.translate(offset: Offset(0, -16 * (1 - into)), child: child),
        );
      },
      // As wide as the page and always as high: it covers what is [_Said] whole.
      child: Container(
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: colour, borderRadius: BorderRadius.circular(23)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: [
                if (title == 'Wicket') CustomPaint(size: const Size(38, 32), painter: _Bowled(_play, colour)),
                Text(title, style: big(26, color: title == 'Wicket' ? Shade.cream : Shade.gold, height: 1.25)),
                Text(
                  about,
                  style: const TextStyle(color: Shade.cream, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// How high the [ScoreLine] is, with a little sky below it on a high page.
double scoreHeight(BuildContext context) =>
    68 * min(MediaQuery.textScalerOf(context).scale(1), 1.3) + (MediaQuery.sizeOf(context).height > 700 ? 22 : 10);
