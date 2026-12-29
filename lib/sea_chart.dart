/// The sea of Immortal: an island for each region with the crowns won there, and what the page of a region shows of its island.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'legacy.dart' show Crown;
import 'map.dart' show Tap;
import 'models.dart';
import 'scene.dart';
import 'theme.dart';
import 'widgets.dart';

// ---------- The sea ----------

/// The sea with an island for each region in two columns, and below them, in the middle, the one of the last tournament. A
/// dotted wake joins the regions in the order in which their crowns were won, until all are, and a boat sails to the campaign
/// under way.
/// In units, from the horizon down.
class SeaChart extends StatelessWidget {
  const SeaChart(this.room, this.regions, this.career, this.mode, this.visit, {super.key});
  final Size room;
  final List<({String id, String name})> regions;

  /// Null while it is on its way.
  final Career? career;
  final Contest mode;

  /// Without the place of a region among the [regions] it is the last tournament.
  final void Function(int? region) visit;

  static const _least = 0.72;

  /// How far from the middle of an island its water ends.
  static const _shore = 66.0;

  /// From island to island through the open water between the columns. [middle] keeps two of them apart there.
  static Path _wake(Offset a, Offset b, double middle) {
    final up = (a.dy - b.dy).abs() < 40 ? 28 : 0;
    return Path()
      ..moveTo(a.dx, a.dy)
      ..cubicTo(middle, a.dy - up, middle, b.dy - up, b.dx, b.dy);
  }

  /// To a place in the open water beside the island [to].
  static Path _sail(Offset from, Offset to) {
    final (x, turn) = to.dx < 195
        ? (to.dx + 88, 40)
        : to.dx > 195
        ? (to.dx - 88, -40)
        : (to.dx + 94, 0);
    final down = to.dy - from.dy;
    return Path()
      ..moveTo(from.dx, from.dy)
      ..cubicTo(195, from.dy + (down.abs() < 40 ? -20 : 0.35 * down), x + turn, to.dy - (turn == 0 ? 60 : 0), x, to.dy);
  }

  @override
  Widget build(BuildContext context) {
    final c = career, crowns = c?.crownsOf(mode) ?? const [], wonLast = c?.wonLast(mode) ?? false, sign = Sign.height(context);
    final all = c?.of(mode) ?? const <Tournament>[], running = [...all.where((t) => !t.over && !t.practice)];
    final now = running.where((t) => t.cup == c?.immortal?.cup).firstOrNull ?? running.firstOrNull;
    final on = {for (final t in running.reversed) t.region: t};
    final widest = unitOf(room.width), apart = largeText(context) ? 131 + 1.7 * (sign - 24) / widest : 131;
    Offset region(int i) => Offset(i.isEven ? 102 : 289, 90.0 + apart * (i ~/ 2) + (i.isEven ? 0 : 28));
    final low = region(regions.length - 1).dy, last = Offset(195, low + (largeText(context) ? 150 : 88));
    // Every region is in sight at once, and the last tournament too where that costs little. When the islands would get too
    // small the chart scrolls.
    final whole = (room.height - sign - 24) / (last.dy + 26), fit = whole > 0.88 * widest ? whole : room.height / (low + 54);
    final k = fit < _least ? widest : min(fit, widest), side = (room.width - 390 * k) / 2;

    final order = <int>[];
    for (final t in all.reversed) {
      final i = t.champion && t.crowning ? regions.indexWhere((r) => r.id == t.region) : -1;
      if (i >= 0 && !order.contains(i)) order.add(i);
    }
    final goal = now == null
        ? null
        : now.kind == 'immortality'
        ? last
        : region(max(0, regions.indexWhere((r) => r.id == now.region)));
    // The first campaign comes from beyond the horizon.
    final from = [for (final i in order) region(i)].where((p) => p != goal).lastOrNull;

    Widget place(Offset at, String name, Widget picture, {required bool won, required Tournament? here, required VoidCallback onTap}) {
      return Positioned(
        left: side + (at.dx - 78) * k,
        top: (at.dy - 78) * k,
        width: 156 * k,
        height: 104 * k + sign,
        child: Tap(
          label: [name, if (won) 'crown won', if (here != null) 'campaign on now'].join(', '),
          onTap: onTap,
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              picture,
              Positioned(
                top: 104 * k,
                left: 0,
                right: 0,
                child: Center(
                  child: FittedBox(fit: BoxFit.scaleDown, child: Sign(name)),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 4,
                children: [
                  if (won && at != last) Crown(true, size: 48 * k),
                  if (here != null)
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Sign(here.status == 'auction' ? 'Auction on now' : 'On now', gold: true),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      height: (last.dy + 26) * k + sign + 24,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            left: side,
            child: CustomPaint(
              painter: Dots([
                // All of them together would be a tangle.
                for (var i = 1; i < order.length && crowns.length < regions.length; i++)
                  ...dotsOn(_wake(region(order[i - 1]), region(order[i]), 195 + 22.0 * (i % 3 - 1)), from: _shore, to: _shore),
              ], k),
            ),
          ),
          if (goal != null)
            Positioned.fill(left: side, child: _Boat(now!.cup, _sail(from ?? const Offset(195, 0), goal), from == null ? 0 : _shore, k)),
          for (final (i, r) in regions.indexed)
            place(
              region(i),
              r.name,
              Positioned(
                top: 17 * k,
                child: Image.asset(
                  'assets/map/${r.id}.webp',
                  width: 132 * k,
                  height: 123 * k,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox(),
                ),
              ),
              won: crowns.contains(r.id),
              here: on[r.id],
              onTap: () => visit(i),
            ),
          place(
            last,
            mode.last,
            Positioned(
              top: 42 * k,
              child: SizedBox(
                width: 130 * k,
                height: 72 * k,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.topCenter,
                  children: [
                    const Positioned.fill(child: CustomPaint(painter: SandIsle())),
                    Positioned(
                      top: -10 * k,
                      child: Crown(wonLast, size: 58 * k),
                    ),
                  ],
                ),
              ),
            ),
            won: wonLast,
            here: running.where((t) => t.kind == 'immortality').firstOrNull,
            onTap: () => visit(null),
          ),
        ],
      ),
    );
  }
}

/// The boat on its last leg, which it sails the first time it is seen, with its wake behind it.
class _Boat extends StatelessWidget {
  const _Boat(this.cup, this.way, this.from, this.scale);
  final int cup;
  final Path way;
  final double from, scale;

  @override
  Widget build(BuildContext context) {
    final leg = way.computeMetrics().first, begin = min(from, leg.length), wake = dotsOn(way, from: from, to: 24);
    Offset at(double t) => leg.getTangentForOffset(begin + (leg.length - begin) * t)!.position;
    return Once(
      'boat $cup',
      builder: (_, sailed) => Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(painter: Dots(wake, scale, grown: sailed)),
            ),
          ),
          AnimatedBuilder(
            animation: sailed,
            child: RepaintBoundary(
              child: CustomPaint(size: Size(30 * scale, 38 * scale), painter: const _Sails()),
            ),
            builder: (_, boat) => Transform.translate(offset: (at(sailed.value) - const Offset(15, 24)) * scale, child: boat),
          ),
        ],
      ),
    );
  }
}

/// In a box of 30 by 38.
class _Sails extends CustomPainter {
  const _Sails();

  static final _hull = Path()
    ..moveTo(0, 29)
    ..lineTo(30, 29)
    ..quadraticBezierTo(26, 38, 18, 38)
    ..lineTo(9, 38)
    ..quadraticBezierTo(2, 37, 0, 29)
    ..close();
  static final _main = Path()..addPolygon(const [Offset(16, 26), Offset(16, 1), Offset(1, 26)], true);
  static final _jib = Path()..addPolygon(const [Offset(19, 26), Offset(19, 7), Offset(29, 26)], true);

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..scale(size.width / 30)
    ..drawPath(_hull, Paint()..color = Shade.dark)
    ..drawPath(_main, Paint()..color = Shade.cream)
    ..drawPath(_jib, Paint()..color = Shade.gold);

  @override
  bool shouldRepaint(_Sails old) => false;
}

// ---------- One region ----------

/// The server divides the two halves with a dot.
String cultureOf(Region r) => r.culture.replaceAll(' · ', ', ');

/// What the region is known for, with its icon: a short form of its culture.
(String, String) strengthOf(Region r) => switch (r.id) {
  'suryagarh' => ('Batter', 'Strong in batting'),
  'haritpur' => ('pace', 'Strong in swing'),
  'rudrakot' => ('pace', 'Strong in pace'),
  'mayavan' => ('spin', 'Strong in spin'),
  'neelapur' => ('Batter', 'Strong in chases'),
  'veerabad' => ('All-rounder', 'Strong all round'),
  'himadri' => ('Keeper', 'Strong discipline'),
  _ => ('All-rounder', r.culture.split(' · ').first),
};

/// The island of a region with its crown on top, as large as the water allows, or without a [region] the last crown on sand.
class Isle extends StatelessWidget {
  const Isle(this.region, this.won, {super.key});
  final Region? region;
  final bool won;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 380),
      child: RepaintBoundary(
        child: SizedBox.expand(
          child: FittedBox(
            child: SizedBox(
              width: 240,
              height: 244,
              child: Stack(
                alignment: Alignment.topCenter,
                children: region == null
                    ? [
                        const Positioned(
                          top: 112,
                          width: 216,
                          height: 216 * SandIsle.ratio,
                          child: CustomPaint(painter: SandIsle()),
                        ),
                        Positioned(top: 42, child: Crown(won, size: 126)),
                      ]
                    : [
                        Positioned(
                          top: 32,
                          child: Image.asset(
                            'assets/map/${region!.id}.webp',
                            width: 212,
                            height: 198,
                            filterQuality: FilterQuality.medium,
                            semanticLabel: region!.name,
                            errorBuilder: (_, _, _) => const SizedBox(),
                          ),
                        ),
                        Positioned(top: 6, child: Crown(won, size: 76)),
                      ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Facts side by side, each a picture or a number over its name. When the words are large they stand below each other.
class Tiles extends StatelessWidget {
  const Tiles(this.facts, {super.key});
  final List<(Widget, String)> facts;

  static const _name = TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.3);

  static Widget number(String text) => Text(text, style: big(30, color: Shade.dark, height: 1));

  @override
  Widget build(BuildContext context) {
    final large = largeText(context);
    return Grid(
      columns: large ? 1 : facts.length,
      children: [
        for (final (sign, name) in facts)
          MergeSemantics(
            child: DecoratedBox(
              decoration: BoxDecoration(color: Shade.dark.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14)),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: large ? 10 : 16, horizontal: large ? 14 : 4),
                child: Flex(
                  direction: large ? Axis.horizontal : Axis.vertical,
                  spacing: large ? 14 : 8,
                  children: [
                    sign,
                    if (large)
                      Expanded(child: Text(name, style: _name))
                    else
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(name, maxLines: 1, style: _name),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The strip seen from one end, with what makes it that kind of pitch: cracks, grass, a ball that does a bit of everything,
/// or nothing at all. In a box of 30 by 30.
class PitchMark extends CustomPainter {
  const PitchMark(this.pitch);
  final String pitch;

  static final _edge = Path()..addPolygon(const [Offset(10, 3), Offset(20, 3), Offset(25, 27), Offset(5, 27)], true);
  static final _crack = Path()..addPolygon(const [Offset(14, 8), Offset(17, 13), Offset(13, 17), Offset(16, 22)], false);
  static final _grass = Path()
    ..moveTo(15, 21)
    ..lineTo(15, 11)
    ..moveTo(12.5, 21)
    ..lineTo(10.5, 14)
    ..moveTo(17.5, 21)
    ..lineTo(19.5, 14);

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = Shade.dark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..scale(size.width / 30)
      ..drawPath(_edge, line);
    line.strokeWidth = 2;
    switch (pitch) {
      case 'dry':
        canvas.drawPath(_crack, line);
      case 'green':
        canvas.drawPath(_grass, line);
      case 'sporting':
        canvas.drawCircle(const Offset(15, 16), 3.4, Paint()..color = Shade.dark);
    }
  }

  @override
  bool shouldRepaint(PitchMark old) => old.pitch != pitch;
}
