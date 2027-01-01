/// Your matches as stops on a way from island to island: those of your cups as the server lists them, and quick ones.
library;

import 'package:material_ui/material_ui.dart';

import 'cup.dart';
import 'fixture.dart';
import 'fixtures.dart';
import 'frame.dart';
import 'kit.dart';
import 'mine.dart' show Stand;
import 'models.dart';
import 'motion.dart';
import 'room.dart';
import 'scene.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

/// A jersey and an emblem.
typedef Kit = (String, String?);

/// Which stop of the way it is, and whether the way comes from another one and goes on to another one.
typedef Leg = ({int stop, bool from, bool on});

/// An island with the shirts of a match, and beside it what there is to say. With a [button] it is the big one.
class Stop extends StatelessWidget {
  const Stop(
    this.title,
    this.leg, {
    super.key,
    required this.shirts,
    required this.lines,
    this.score,
    this.sign,
    this.button,
    required this.onTap,
  });
  final String title;
  final Leg leg;

  /// Stumps stand in for a shirt that is not known.
  final List<Kit?> shirts;
  final List<String> lines;
  final String? score;
  final Sign? sign;
  final Widget? button;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final main = button != null, u = unitOf(MediaQuery.sizeOf(context).width), left = leg.stop.isEven;
    // How wide the island, a shirt and the room for both are, and where the middle of the island is.
    final (isle, shirt, room, middle) = switch ((largeText(context), main)) {
      (false, true) => (176 * u, 80 * u, 192 * u, 92 * u),
      (false, false) => (112 * u, 60 * u, 176 * u, (left ? 70 : 96) * u),
      (true, true) => (104 * u, 50 * u, 116 * u, 52 * u),
      (true, false) => (84 * u, 45 * u, 104 * u, (left ? 42 : 54) * u),
    };
    final high = shirt * 310 / 272, above = high * 0.8, all = above + isle * 42 / 150;
    final picture = SizedBox(
      width: room,
      height: all,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: middle - isle / 2,
            top: above - isle * 32 / 150,
            child: CustomPaint(size: Size(isle, isle * SandIsle.ratio), painter: const SandIsle()),
          ),
          for (final (i, kit) in shirts.indexed)
            Positioned(
              left: middle - shirt / 2 + (i - (shirts.length - 1) / 2) * shirt * 0.85,
              top: 0,
              child: kit == null
                  ? SizedBox(
                      width: shirt,
                      height: high,
                      child: Align(
                        alignment: const Alignment(0, 0.6),
                        child: CustomPaint(size: Size(shirt * 0.8, shirt * 0.6), painter: const Wicket(Shade.gold)),
                      ),
                    )
                  : Shirt(kit.$1, kit.$2, size: high),
            ),
        ],
      ),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (sign != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: FittedBox(fit: BoxFit.scaleDown, child: sign),
          ),
        Text(
          title,
          semanticsLabel: 'Against $title',
          style: big(main ? 23 : 20, color: Shade.cream),
        ),
        const SizedBox(height: 2),
        if (score != null)
          Text(
            score!,
            style: seaText.copyWith(color: Shade.cream, fontWeight: FontWeight.w600),
          ),
        for (final line in lines) Text(line, style: seaText),
        if (main)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SizedBox(width: double.infinity, child: button),
          ),
      ],
    );
    final row = CustomPaint(
      painter: _Way(leg, middle, above - all / 2, room / 2, u),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: 96 * u),
        child: Row(
          children: [
            main
                ? ExcludeSemantics(
                    child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: picture),
                  )
                : picture,
            Expanded(child: words),
          ],
        ),
      ),
    );
    if (main) return row;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Give(GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: row)),
      ),
    );
  }
}

/// The dotted way through one stop. It meets those of the stops above and below half way between them.
class _Way extends CustomPainter {
  const _Way(this.leg, this.x, this.lower, this.line, this.unit);
  final Leg leg;

  /// The middle of the island, how far below that of the row it is, and the line the way winds around.
  final double x, lower, line, unit;

  double _side(int stop) => line + (stop.isEven ? 20 : -17) * unit;

  @override
  void paint(Canvas canvas, Size size) {
    const over = 6.0;
    final y = size.height / 2 + lower, path = Path();
    if (leg.from) {
      final side = _side(leg.stop - 1);
      path
        ..moveTo(side, -over)
        ..quadraticBezierTo(side, y / 2, x, y);
    }
    if (leg.on) {
      final side = _side(leg.stop);
      path
        ..moveTo(side, size.height + over)
        ..quadraticBezierTo(side, (y + size.height) / 2, x, y);
    }
    Dots(dotsOn(path, gap: 10 * unit), 1, size: 3.4 * unit).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_Way old) => old.leg != leg || old.x != x || old.lower != lower || old.line != line || old.unit != unit;
}

String? _score(String? you, String? they) => you == null || they == null ? null : 'You $you\nThey $they';

/// Of a quick match.
String? _played(Json match) {
  final sides = {
    for (final i in (match['result']?['innings'] as List? ?? const []).cast<Json>())
      i['batting']: total(i['runs'], i['wickets'], i['balls'], i['wickets'] == 10),
  };
  final int side = match['side'];
  return _score(sides[side], sides[1 - side]);
}

Sign? _outcome(String? outcome) => switch (outcome) {
  'won' => const Sign('Won', gold: true),
  'lost' => const Sign('Lost'),
  'tied' => const Sign('Tied'),
  _ => null,
};

class MyMatch extends StatelessWidget {
  const MyMatch(this.match, this.leg, {super.key, this.main = false, this.late = false});
  final MyFixture match;
  final Leg leg;

  /// The next one, with its button.
  final bool main;

  /// It needs you before any other of its cup.
  final bool late;

  Room? _room(BuildContext context) {
    final room = Frame.of(context)?.mine.rooms[match.cup];
    return room != null && room.loaded ? room : null;
  }

  void _open(BuildContext context) {
    final m = match, room = _room(context);
    if (m.match != null && (!m.over || m.scorecard)) return openMatch(context, m.match!);
    final known = !m.over && room != null && room.cup.fixtures.any((f) => f.id == m.id);
    open<void>(
      context,
      known ? FixturePage(room, m.id) : CupPage(CupLink(m.cup), room: Frame.of(context)?.mine.rooms[m.cup], part: Part.matches),
    ).ignore();
  }

  @override
  Widget build(BuildContext context) {
    final m = match, at = m.startsAt, live = !m.over && m.match != null, room = _room(context);
    return Stop(
      m.against,
      leg,
      shirts: [if (main) (m.jersey, m.emblem), m.rival],
      score: _score(m.score?.you, m.score?.them),
      lines: [
        if (m.text != null)
          m.text!
        else if (!live)
          at == null
              ? 'No date yet'
              : at.millisecondsSinceEpoch < context.session.link.now
              ? 'Was due ${whenMid(context, at)}'
              : when(context, at),
        '${m.cupName}, ${(stages[m.stage] ?? 'Round ${m.round}').toLowerCase()}',
        if (!m.over && !live && m.waitingFor != 'you') 'Waiting for your opponent',
      ],
      sign: m.over
          ? _outcome(m.outcome)
          : live
          ? const Sign('Being played now', gold: true)
          : late
          ? const Sign('Waiting for you', gold: true)
          : null,
      button: !main
          ? null
          : live
          ? _button(context, 'Go to the match')
          : room == null
          ? _button(context, stepOf(null))
          : Fetch(
              '/v1/cups/${m.cup}/fixtures/${m.id}',
              version: room.version,
              instead: (context, _) => _button(context, stepOf(null)),
              (context, answer, _) => _button(context, stepOf(Preparation(answer))),
            ),
      onTap: () => _open(context),
    );
  }

  Widget _button(BuildContext context, String text) => Give(
    FilledButton(
      onPressed: () => _open(context),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
}

/// A quick match, with how it stands or how it ended for you.
class QuickMatch extends StatelessWidget {
  const QuickMatch(this.match, this.leg, {super.key, this.main = false, this.now});
  final Json match;
  final Leg leg;

  /// How it stands while it is played.
  final Stand? now;

  /// The next one, with its button.
  final bool main;

  /// The teams of a quick match play in the shirt they are named after.
  static Kit? _kit(String team) {
    for (final MapEntry(key: jersey, value: kit) in jerseys.entries) {
      if (kit.name == team) return (jersey, null);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final int side = match['side'];
    final Json? result = match['result'];
    final int? winner = result?['winner'];
    final invited = result == null && match['status'] == 'invited', live = result == null && !invited;
    final String own = match[side == 0 ? 'host' : 'guest'], rival = match[side == 0 ? 'guest' : 'host'];
    void go() => openMatch(context, match['id']);
    return Stop(
      rival,
      leg,
      shirts: main ? [_kit(own), _kit(rival)] : [_kit(rival)],
      score: switch (now) {
        final now? when live => '${now.batting == side ? 'You' : 'They'} ${now.scores[now.batting]}',
        _ => _played(match),
      },
      lines: [
        if (result != null) result['text'] else if (invited && side == 0) 'Invited, not accepted yet',
        'Quick match, ${whenMid(context, DateTime.parse(match['createdAt']).toLocal())}',
      ],
      sign: live
          ? const Sign('Being played now', gold: true)
          : invited && side == 1
          ? const Sign('You are invited', gold: true)
          : invited
          ? null
          : _outcome(winner == null ? result!['kind'] : (winner == side ? 'won' : 'lost')),
      button: main
          ? Give(
              FilledButton(
                onPressed: go,
                child: Text(live ? 'Go to the match' : 'Open the invitation', textAlign: TextAlign.center),
              ),
            )
          : null,
      onTap: go,
    );
  }
}
