/// The match while it is played: the score, the ground, the over ball by ball, and who is in the middle.
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ball_view.dart';
import 'game.dart';
import 'live_facts.dart';
import 'match_room.dart';
import 'motion.dart';
import 'oval.dart';
import 'players.dart';
import 'scene.dart';
import 'seen.dart';
import 'session.dart';
import 'stumps.dart';
import 'theme.dart';
import 'voice_commentary.dart';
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
    final begun = room.game.play != null;
    Widget told(WidgetBuilder part) => Told(room, () => (room.figures, room.film.value), part);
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
                      child: _Picture(
                        (controls) => [
                          Positioned.fill(top: 54, child: BallView(room)),
                          Positioned(right: 24, top: 66, child: controls(const _Speaker())),
                          Positioned(
                            left: 12,
                            right: 12,
                            bottom: 0,
                            child: ValueListenableBuilder(
                              valueListenable: no3d,
                              builder: (context, no, _) => Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                spacing: 8,
                                children: [
                                  if (scene3d != null && no != .cannot) controls(_View(no)),
                                  Expanded(
                                    child: VoiceCommentary(
                                      room,
                                      child: Told(room, () => room.figures, (context) {
                                        final play = room.game.play;
                                        return _Now(
                                          play?.result == null ? play : null,
                                          no3d: SessionScope.of(context).settings['match3d']! ? no?.text ?? '' : '',
                                        );
                                      }),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            left: 16,
                            right: 16,
                            top: 2,
                            height: _Band.height,
                            child: IgnorePointer(
                              child: Told(room, () => (room.shown.value, room.settled, room.checking, room.again), (_) => _Band(room)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (begun) Told(room, () => room.figures, (_) => _Middle(room, room.game.play!)),
                  told((_) => _Over(room)),
                  if (begun) told((_) => LiveMore(room)) else const SizedBox(height: 1),
                ],
              ),
            ),
          ),
        ),
        if (begun) SliverToBoxAdapter(child: Told(room, () => (room.figures, room.game.j), (_) => LiveFacts(room))),
      ],
    );
  }
}

/// The picture of the match. Its controls leave after a while and come back with a tap on it.
class _Picture extends StatefulWidget {
  const _Picture(this.parts);
  final List<Widget> Function(Widget Function(Widget) controls) parts;

  @override
  State<_Picture> createState() => _PictureState();
}

class _PictureState extends State<_Picture> {
  static const _stay = Duration(seconds: 4);
  final _shown = ValueNotifier(true);
  late Timer _leaving;
  Offset? _down;

  Timer _leave() => Timer(_stay, () => _shown.value = false);

  @override
  void initState() {
    super.initState();
    _leaving = _leave();
  }

  void _show() {
    _leaving.cancel();
    _leaving = _leave();
    _shown.value = true;
  }

  @override
  void dispose() {
    _leaving.cancel();
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (e) => _down = e.position,
    // A finger that moved scrolls the page.
    onPointerUp: (e) => (e.position - _down!).distance < kTouchSlop ? _show() : null,
    child: Stack(
      children: widget.parts(
        (child) => ValueListenableBuilder(
          valueListenable: _shown,
          child: child,
          builder: (context, shown, child) {
            // A screen reader has to find them.
            final on = shown || MediaQuery.accessibleNavigationOf(context);
            return IgnorePointer(
              ignoring: !on,
              child: AnimatedOpacity(opacity: on ? 1 : 0, duration: Motion.still ? Duration.zero : Motion.long, child: child),
            );
          },
        ),
      ),
    ),
  );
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
                          child: Rolling(score, big(42, color: Shade.ink, height: 1)),
                        ),
                      ),
                      if (begun && chase && needs > 0)
                        Text(
                          'Needs ${rate(needs, left)} an over\nScoring ${rate(runs, balls)}',
                          textAlign: TextAlign.end,
                          style: TextStyle(fontSize: 13, height: 1.25, fontWeight: FontWeight.w600, color: Shade.ink),
                        ),
                    ],
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      about,
                      style: TextStyle(fontSize: 14, height: 1.3, fontWeight: FontWeight.w600, color: Shade.ink),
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

/// The switch between 2D and 3D, the same choice as in the settings. Upright, for the batter at the near end stands beside it.
class _View extends StatelessWidget {
  const _View(this.no);
  final No3d? no;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context), on = session.settings['match3d']! && no == null;
    final tabs = Theme.of(context).tabBarTheme;
    return Padding(
      padding: on ? const EdgeInsets.only(left: 12, bottom: 12) : EdgeInsets.zero,
      child: Material(
        color: Shade.box,
        borderRadius: nameGround.borderRadius,
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (name, chosen) in [('2D', !on), ('3D', on)])
              Semantics(
                button: true,
                selected: chosen,
                enabled: no == null,
                inMutuallyExclusiveGroup: true,
                child: InkWell(
                  onTap: no == null
                      ? () => session.set('match3d', name == '3D')
                      : name == '3D'
                      ? () => say(
                          context,
                          no == No3d.cannot
                              ? '3D is not available on this phone. The match stays in 2D.'
                              : '${no!.text}. The match stays in 2D.',
                        )
                      : null,
                  child: Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: chosen ? const Pill(Shade.gold, 11, EdgeInsets.all(3)) : null,
                    child: Text(
                      name,
                      style: tabs.labelStyle!.copyWith(
                        color: chosen
                            ? Shade.dark
                            : no == null
                            ? Shade.cream
                            : Shade.cream.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The switch over all sounds, the same as in the settings.
class _Speaker extends StatelessWidget {
  const _Speaker();

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context), on = session.settings['sound']!;
    return IconButton.filled(
      style: IconButton.styleFrom(
        backgroundColor: Shade.box,
        foregroundColor: Shade.cream,
        fixedSize: const Size.square(48),
        shape: RoundedRectangleBorder(borderRadius: nameGround.borderRadius!),
      ),
      tooltip: on ? 'Turn the sound off' : 'Turn the sound on',
      icon: Icon(on ? Icons.volume_up_rounded : Icons.volume_off_rounded, size: 24),
      onPressed: () => session.set('sound', !on),
    );
  }
}

/// In the corners that the ground leaves free: what makes the next ball a special one. Why there is [no3d] takes the place of
/// the phase, for a second line would cover the pitch on a small phone.
class _Now extends StatelessWidget {
  const _Now(this.play, {required this.no3d});
  final Play? play;
  final String no3d;

  @override
  Widget build(BuildContext context) {
    final play = this.play, p = play?.now.pressure ?? 0;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (no3d.isNotEmpty)
            Semantics(liveRegion: true, child: Sign(no3d))
          else if (play != null && (play.superOver || play.now.fieldPhase == 0))
            Sign(phaseText(play)),
          const Spacer(),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 4,
            children: [
              if (play?.now.freeHit ?? false) const Sign('Free hit', gold: true),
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
    final b = room.shown.value?.event.ball, seen = b != null && (room.settled || room.again != null);
    final text = b == null
        ? 'The players are coming out'
        : !seen
        ? (room.checking ? 'The third umpire is checking' : '${context.who(b.bowler)} to ${context.who(b.batter)}')
        : b.out != null
        ? 'Out: ${outText(b, context.who)}'
        : _with(b.result, ballText(b, Oval(room.game.edge, b.over.isOdd), context.who));
    final out = seen && b.out != null;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: out
            ? Tone.dangerFill
            : seen
            ? Shade.gold
            : Shade.box,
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
        if (e.ball case final b? when e.innings == film?.innings && b.over == film?.ball?.over) (e, b),
    ];
    final int all = balls.length + max(0, 6 - balls.where((b) => b.$2.legal).length);
    Widget beside(Widget words) => Padding(
      padding: const EdgeInsets.only(bottom: _thumb - 2 * _middle),
      child: words,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          beside(
            Text(
              'Over ${(film?.ball?.over ?? 0) + 1}',
              style: seaText.copyWith(color: Shade.cream, fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(
            child: SizedBox(
              // Also when wides make the balls smaller: the ground above fills what is left.
              height: _thumb,
              child: LayoutBuilder(
                builder: (_, box) {
                  // The words beside the balls are 10 away from them.
                  final wide = box.maxWidth - 20, natural = all * _step - (_step - BallDot.size), part = min(1.0, wide / natural);
                  final size = BallDot.size * part,
                      step = _step * part,
                      gap = (step - size) / 2,
                      from = 10 + max(0.0, wide - natural * part);
                  double left(int i) => from + i * step;
                  Widget dot(int i, double edge, Widget ball) => Padding(
                    padding: EdgeInsets.only(left: left(i) - edge, top: _middle - size / 2),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: SizedBox.square(
                        dimension: size,
                        child: FittedBox(child: ball),
                      ),
                    ),
                  );
                  // Neighbours share the gap between them. The first and the last reach further, where nothing else can be touched.
                  (double, double) reach(int i) {
                    var (start, end) = (left(i) - gap, left(i) + size + gap);
                    if (i == balls.length - 1) end = min(box.maxWidth, max(end, start + _thumb));
                    if (i == 0) start = max(0, min(start, end - _thumb));
                    return (start, end);
                  }

                  return Stack(
                    children: [
                      for (var i = balls.length; i < all; i++) Positioned.fill(child: dot(i, 0, const BallDot(null))),
                      for (final (i, (e, b)) in balls.indexed)
                        if (reach(i) case (final start, final end))
                          Positioned(
                            key: ValueKey(e.number),
                            left: start,
                            width: end - start,
                            top: 0,
                            bottom: 0,
                            child: _ball(e, b, (ball) => dot(i, start, ball)),
                          ),
                    ],
                  );
                },
              ),
            ),
          ),
          beside(Rolling('${balls.fold(0, (sum, b) => sum + b.$2.runs)}', big(20, color: Shade.cream))),
        ],
      ),
    );
  }

  /// What a thumb needs, which is more than the circles; how far their middle is from the top; and from one to the next.
  static const _thumb = 48.0, _middle = 20.5, _step = BallDot.size + 7;

  /// After the match it can be watched again.
  Widget _ball(Event e, Ball b, Widget Function(Widget ball) place) {
    final can = room.game.play?.result != null, on = room.again?.event.number == e.number, go = can ? () => room.replay(e) : null;
    return Semantics(
      button: can ? true : null,
      selected: can ? on : null,
      label: can ? 'Replay: ${b.result}' : null,
      onTap: go,
      excludeSemantics: can,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: go,
        child: place(
          TweenAnimationBuilder(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: Motion.still ? Duration.zero : Motion.long,
            curve: Curves.easeOutBack,
            builder: (_, t, child) => Transform.scale(scale: t, child: child),
            child: BallDot(b, on: on),
          ),
        ),
      ),
    );
  }
}

class BallDot extends StatelessWidget {
  const BallDot(this.ball, {super.key, this.on = false});
  final Ball? ball;
  final bool on;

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
          boxShadow: on ? const [BoxShadow(color: Shade.cream, spreadRadius: 3)] : null,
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
      return _Figure(id, faced ? '${b.runs}' : '', id == now.striker && play.result == null ? '$about, on strike' : about, end: end);
    }

    final bowls = bowled != null && (bowled.balls > 0 || bowled.runs > 0), control = players[bowler]?.bowl?['control'];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Column(
        children: [
          _Pair(batter(now.striker), batter(now.nonStriker, end: true)),
          // Between two overs, and always on a small phone, a break needs the room for its choices, and the end for the result.
          if (room.game.stop == null && play.result == null || next != null && MediaQuery.sizeOf(context).height >= 700)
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
                  Flexible(child: Fits([name ?? p?.name ?? context.who(id)], big(19, color: Shade.cream))),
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

/// The words at the top edge of the ground, with the play below them in sight. A wicket, a boundary or a milestone comes first,
/// and then what happened. Each is gone before the next one comes, so that two never stand in the same place.
class _Band extends StatefulWidget {
  const _Band(this.room);
  final MatchRoom room;

  static const height = 46.0;

  @override
  State<_Band> createState() => _BandState();
}

class _BandState extends State<_Band> with SingleTickerProviderStateMixin {
  // A phone without animations would run through it at once.
  late final _play = AnimationController(vsync: this, duration: _splash, animationBehavior: AnimationBehavior.preserve)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) setState(() => _big = null);
    });
  (Event, (String, String, Color))? _big;

  @override
  void initState() {
    super.initState();
    widget.room.moment.addListener(_look);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Behind another part of the page it would stand still, and go on when it is long out of date
    if (_big == null || TickerMode.valuesOf(context).enabled) return;
    _play.stop();
    _big = null;
  }

  void _look() {
    final e = widget.room.moment.value, what = e == null ? null : _of(e);
    if (what == null || !TickerMode.valuesOf(context).enabled) return;
    setState(() => _big = (e!, what));
    _play.forward(from: 0);
    context.session.buzz(e!.ball?.out != null ? HapticFeedback.heavyImpact : HapticFeedback.mediumImpact);
  }

  (String, String, Color)? _of(Event e) {
    final b = e.ball;
    if (b == null) return null;
    if (b.out != null) return ('Wicket', outText(b, context.who), Tone.dangerFill);
    if (e.reached case (:final mark, :final runs, :final balls)?) {
      return (mark == 100 ? 'Century' : 'Half-century', '${context.who(b.batter)}, $runs from $balls', Shade.box);
    }
    return switch (b.boundary) {
      6 => ('Six', context.who(b.batter), Shade.box),
      4 => ('Four', context.who(b.batter), Shade.box),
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
    final room = widget.room, now = room.shown.value?.event, seen = room.settled || room.again != null;
    // The next ball ends the moment of the last one, and one that is watched again has none.
    final big = seen && _big?.$1 == now ? _big : null;
    return Semantics(
      liveRegion: true,
      child: AnimatedSwitcher(
        duration: Motion.still ? Duration.zero : Motion.long,
        switchInCurve: _half,
        switchOutCurve: _half,
        child: Center(
          key: ValueKey(big == null ? '${now?.number}$seen${room.checking}' : big.$1.number),
          child: big == null ? _Said(room) : _moment(big.$2),
        ),
      ),
    );
  }

  /// One text goes in the first half of the time, the other comes in the second.
  static const _half = Interval(0.5, 1);

  Widget _moment((String, String, Color) what) {
    final (title, about, colour) = what;
    return AnimatedBuilder(
      animation: _play,
      builder: (context, child) {
        final into = Motion.still ? 1.0 : Curves.easeOutBack.transform((_play.value / 0.3).clamp(0, 1));
        return Transform.translate(offset: Offset(0, -16 * (1 - into)), child: child);
      },
      child: Container(
        height: _Band.height,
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
