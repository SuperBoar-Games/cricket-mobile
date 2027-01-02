/// How far a cup is: six stations on a dotted way, the present one with its drawing, and its name below; and the row of a list
/// that shows a cup with it.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'scene.dart';
import 'theme.dart';

const _names = ['Joining', 'Auction', 'Trading', 'Signing off squads', 'League', 'Playoffs'];
const _at = {'open': 0, 'auction': 1, 'trading': 2, 'signing': 3, 'league': 4, 'playoffs': 5, 'finished': 5};

/// The size of the way as it is drawn; on the page it is as wide as there is room, up to [_widest].
const _wide = 284.0, _high = 44.0, _widest = 336.0;
Offset _spot(int i) => Offset(22 + 48.0 * i, i.isOdd ? 19 : 25);

/// Tells the name of a station after a touch, until the next one.
class CupWay extends StatefulWidget {
  const CupWay(this.status, {super.key, this.teams, this.night = false, this.aside = false});
  final String status;

  /// Who is in, and how many places there are. Shown only while teams join.
  final ({int taken, int places})? teams;

  /// On a dark card.
  final bool night;

  /// The name of the station stands beside the way, not below it.
  final bool aside;

  @override
  State<CupWay> createState() => _CupWayState();
}

class _CupWayState extends State<CupWay> {
  int? _told;

  /// Where the sign was last, so that it goes from there and fades there.
  int _last = 0;
  bool _slides = false;

  void _tell(int i) => setState(() {
    _slides = _told != null;
    _told = _last = i;
  });

  @override
  Widget build(BuildContext context) {
    final now = _at[widget.status] ?? 0, over = widget.status == 'finished', teams = widget.status == 'open' ? widget.teams : null;
    final soft = widget.night ? Shade.onSea : Shade.onSand;
    final ink = over
        ? soft
        : widget.night
        ? Shade.cream
        : Shade.ink;
    final way = Semantics(
      label: over ? 'Finished, all ${_names.length} stages done' : 'Stage ${now + 1} of ${_names.length}: ${_names[now].toLowerCase()}',
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _widest),
        child: AspectRatio(
          aspectRatio: _wide / _high,
          child: LayoutBuilder(
            builder: (context, room) => TapRegion(
              onTapOutside: _told == null ? null : (_) => setState(() => _told = null),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTapUp: (d) => _tell((d.localPosition.dx / room.maxWidth * _names.length).floor().clamp(0, _names.length - 1)),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: TweenAnimationBuilder(
                        key: ValueKey(_told),
                        tween: Tween(begin: Motion.still ? 1.0 : 0.0, end: 1.0),
                        duration: Motion.short,
                        curve: Curves.easeOut,
                        builder: (context, grown, _) => CustomPaint(
                          painter: _Way(now, over: over, night: widget.night, ink: ink, soft: soft, told: _told, grown: grown),
                        ),
                      ),
                    ),
                    Positioned(left: 0, right: 0, bottom: room.maxHeight + 5, child: _tip(now, over, room.maxWidth)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final name = ExcludeSemantics(
      child: Text(over ? 'Finished' : _names[now], style: bold.copyWith(color: ink, height: 1.25)),
    );
    final places = teams == null ? null : Text('${teams.taken} of ${teams.places} teams', style: sandText.copyWith(color: soft));
    if (widget.aside) {
      return Row(
        spacing: 14,
        children: [
          Expanded(flex: 9, child: way),
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [name, ?places, if (widget.status == 'auction') const Sign('On now', gold: true)],
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        way,
        const SizedBox(height: 4),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 2,
          children: [name, ?places, if (widget.status == 'auction') const Sign('On now', gold: true)],
        ),
        if (teams != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (var i = 0; i < teams.places; i++)
                  CustomPaint(size: const Size.square(18), painter: _Place(i < teams.taken ? ink : null, soft)),
              ],
            ),
          ),
      ],
    );
  }

  /// The sign over a station. As much of its width stands left of the station as of the way, so it never leaves the way.
  Widget _tip(int now, bool over, double wide) {
    final share = _spot(_last).dx / _wide, slide = _slides && !Motion.still ? Motion.short : Duration.zero;
    const arrow = 11.0;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: AnimatedOpacity(
          opacity: _told == null ? 0 : 1,
          duration: Motion.still ? Duration.zero : Motion.short,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: -4,
                child: AnimatedAlign(
                  alignment: Alignment((share * wide - arrow / 2) / (wide - arrow) * 2 - 1, 0),
                  duration: slide,
                  child: Transform.rotate(
                    angle: pi / 4,
                    child: ColoredBox(
                      color: Shade.box,
                      child: SizedBox.square(dimension: arrow),
                    ),
                  ),
                ),
              ),
              AnimatedAlign(
                alignment: Alignment(2 * share - 1, 1),
                heightFactor: 1,
                duration: slide,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: Shade.box, borderRadius: BorderRadius.all(Radius.circular(11))),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text.rich(
                        TextSpan(
                          text: _names[_last],
                          style: const TextStyle(color: Shade.gold, fontWeight: FontWeight.w600),
                          children: [
                            TextSpan(
                              text: over || _last < now
                                  ? ', done'
                                  : _last == now
                                  ? ', now'
                                  : ', to come',
                              style: const TextStyle(color: Shade.cream, fontWeight: FontWeight.w400),
                            ),
                          ],
                        ),
                        style: const TextStyle(fontSize: 14, height: 1.3),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A cup in a list: what it is, and below that how far it is, over the whole width.
class CupRow extends StatelessWidget {
  const CupRow(this.title, this.status, {super.key, required this.about, this.part, this.lead, this.teams, required this.onTap});
  final String title, status, about;

  /// Which part of something larger the cup is, on a line of its own.
  final String? part;
  final Widget? lead;
  final ({int taken, int places})? teams;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final beside = MediaQuery.sizeOf(context).width >= 2 * _widest, over = status == 'finished';
    final cup = Row(
      spacing: 12,
      children: [
        ?lead,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: bold.copyWith(fontSize: 16)),
              if (part case final part?) Text(part, style: sandText),
              if (about.isNotEmpty) Text(about, style: sandText),
            ],
          ),
        ),
        if (over)
          Text('Finished', style: sandText)
        else if (beside)
          SizedBox(
            width: _widest,
            child: CupWay(status, teams: teams),
          ),
        Icon(Icons.chevron_right, color: Shade.onSand),
      ],
    );
    return SandLine(
      onTap: onTap,
      last: LastRow.of(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: over || beside
            ? cup
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  cup,
                  CupWay(status, teams: teams, aside: !largeText(context)),
                ],
              ),
      ),
    );
  }
}

class _Way extends CustomPainter {
  _Way(this.now, {required this.over, required this.night, required this.ink, required this.soft, required this.told, required this.grown});
  final int now;
  final bool over, night;
  final Color ink, soft;
  final int? told;
  final double grown;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _wide);
    for (var i = 0; i < _names.length - 1; i++) {
      final a = _spot(i), b = _spot(i + 1);
      final from = a.dx + (i == now ? 23 : 11), to = b.dx - (i + 1 == now ? 23 : 11);
      final way = Path()
        ..moveTo(from, a.dy)
        ..cubicTo(from + 7, a.dy, to - 7, b.dy, to, b.dy);
      final dots = Paint()..color = i >= now ? soft : ink;
      for (final m in way.computeMetrics()) {
        for (var at = 0.0; at < m.length; at += 6) {
          canvas.drawCircle(m.getTangentForOffset(at)!.position, 1.3, dots);
        }
      }
    }
    for (var i = 0; i < _names.length; i++) {
      final at = _spot(i);
      if (i != now) canvas.drawCircle(at, 6, i < now ? (Paint()..color = ink) : _line(soft, 2));
      if (i == now && over && told != i) {
        canvas.drawCircle(at, 18, _line(soft, 2));
        _draw(canvas, at, i, 1, soft);
      } else if (i == now || i == told) {
        final size = i == now ? 1.0 : 0.32 + 0.56 * grown;
        canvas.drawCircle(at, 19 * size, Paint()..color = night ? Shade.gold : Shade.pick);
        _draw(canvas, at, i, size, night || Shade.night ? Shade.dark : Shade.gold);
      }
    }
  }

  static void _draw(Canvas canvas, Offset at, int station, double size, Color colour) => canvas
    ..save()
    ..translate(at.dx, at.dy)
    ..scale(1.083 * size)
    ..translate(-12, -12)
    ..drawPath(_drawings[station], _line(colour, 1.8))
    ..restore();

  @override
  bool shouldRepaint(_Way old) =>
      old.now != now || old.over != over || old.night != night || old.ink != ink || old.told != told || old.grown != grown;
}

Paint _line(Color colour, double wide) => Paint()
  ..color = colour
  ..style = PaintingStyle.stroke
  ..strokeWidth = wide
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// A shirt for a place in the cup: filled when it is taken.
class _Place extends CustomPainter {
  _Place(this.taken, this.free);
  final Color? taken;
  final Color free;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    if (taken case final colour?) canvas.drawPath(_drawings[0], Paint()..color = colour);
    canvas.drawPath(_drawings[0], _line(taken ?? free, 1.6));
  }

  @override
  bool shouldRepaint(_Place old) => old.taken != taken || old.free != free;
}

/// Lines from point to point, each given as x, y, x, y.
Path _lines(List<List<double>> all) {
  final path = Path();
  for (final line in all) {
    path.addPolygon([for (var i = 0; i < line.length; i += 2) Offset(line[i], line[i + 1])], false);
  }
  return path;
}

/// The stations' drawings in a box of 24, those of the web's ui/Steps.tsx: shirt, hammer, swap, pen, ball and trophy.
final _drawings = [
  Path()
    ..addPolygon(const [
      Offset(8, 4),
      Offset(3.5, 6.5),
      Offset(5.5, 10.5),
      Offset(8, 9.5),
      Offset(8, 20),
      Offset(16, 20),
      Offset(16, 9.5),
      Offset(18.5, 10.5),
      Offset(20.5, 6.5),
      Offset(16, 4),
    ], false)
    ..cubicTo(14.5, 6, 9.5, 6, 8, 4)
    ..close(),
  _lines(const [
    [9.2, 11.2, 12.8, 14.8],
    [12.5, 4.5, 19.5, 11.5],
    [14.2, 6.2, 9.2, 11.2],
    [17.8, 9.8, 12.8, 14.8],
    [10.8, 13.2, 4.5, 19.5],
    [13.5, 20, 20, 20],
  ]),
  _lines(const [
    [4, 8.5, 18, 8.5],
    [14.5, 5, 18, 8.5, 14.5, 12],
    [20, 15.5, 6, 15.5],
    [9.5, 12, 6, 15.5, 9.5, 19],
  ]),
  _lines(const [
    [5, 19, 6, 15, 16, 5, 19, 8, 9, 18, 5, 19],
    [13.5, 7.5, 16.5, 10.5],
  ]),
  Path()
    ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 7.5))
    ..moveTo(10, 4.8)
    ..cubicTo(12.3, 9.3, 12.3, 14.7, 10, 19.2)
    ..moveTo(14, 4.8)
    ..cubicTo(11.7, 9.3, 11.7, 14.7, 14, 19.2),
  _lines(const [
      [12, 14, 12, 18],
      [8.5, 19.5, 15.5, 19.5],
    ])
    ..moveTo(8, 4.5)
    ..lineTo(16, 4.5)
    ..lineTo(16, 10)
    ..arcToPoint(const Offset(8, 10), radius: const Radius.circular(4))
    ..close()
    ..moveTo(8, 6)
    ..lineTo(4.5, 6)
    ..cubicTo(4.5, 9, 6, 10.5, 8.2, 10.7)
    ..moveTo(16, 6)
    ..lineTo(19.5, 6)
    ..cubicTo(19.5, 9, 18, 10.5, 15.8, 10.7),
];
