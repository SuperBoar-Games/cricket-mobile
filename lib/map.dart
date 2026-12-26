/// What the map of the home page is made of: the mountain of Glory and the islands of Immortal, with what moves on them. All
/// of it is measured in units of which a phone is 390 wide; [unit] says how many pixels one has.
library;

import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'legacy.dart';
import 'motion.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

abstract final class Chart {
  static const sand = Shade.gold, foam = Color(0xfff9e7bd);
}

/// What lies over the map: the bar of the home page and the panel of the first open.
const card = BoxDecoration(
  color: Shade.dark,
  borderRadius: BorderRadius.all(Radius.circular(18)),
  boxShadow: [BoxShadow(color: Color(0x66000000), offset: Offset(0, 6), blurRadius: 16)],
);

/// How long the map takes to build itself on the first open.
const opening = Duration(milliseconds: 2700);

/// How far that part of the [opening] is that runs from the second [from] to the second [to]. Without one it is over.
double span(Animation<double>? rise, double from, double to, [Curve curve = Curves.easeOutCubic]) =>
    rise == null ? 1 : curve.transform(((rise.value * opening.inMilliseconds / 1000 - from) / (to - from)).clamp(0, 1));

/// Something on the map that comes in the [opening]: it grows out of the sea, or else fades in.
class Come extends StatelessWidget {
  const Come(this.rise, this.from, this.to, {super.key, this.grows = false, required this.child});
  final Animation<double>? rise;
  final double from, to;
  final bool grows;
  final Widget child;

  @override
  Widget build(BuildContext context) => rise == null
      ? child
      : AnimatedBuilder(
          animation: rise!,
          child: child,
          builder: (_, child) => grows
              ? Transform.scale(scale: span(rise, from, to, Curves.easeOutBack), alignment: const Alignment(0, 0.3), child: child)
              : Opacity(opacity: span(rise, from, to), child: child),
        );
}

double unit(BuildContext context) => context.dependOnInheritedWidgetOfExactType<Units>()!.scale;

/// The one [scale] of everything on the sea of a map, which the map works out from the room it has. The mountain has its own.
class Units extends InheritedWidget {
  const Units(this.scale, {super.key, required super.child});
  final double scale;

  @override
  bool updateShouldNotify(Units old) => old.scale != scale;
}

/// Words this large get rows of their own beside the pictures.
bool largeText(BuildContext context) => MediaQuery.textScalerOf(context).scale(10) > 13;

// ---------- Glory ----------

/// From the foot to the top, with the sea at 344.
const _way = [
  Offset(66, 322), Offset(104, 300), Offset(150, 304), Offset(196, 286), Offset(154, 262), //
  Offset(204, 240), Offset(176, 214), Offset(216, 190), Offset(190, 162), Offset(207, 118),
];
const _shore = 344.0, _peak = 92.0;

/// How high the mountain is, from the sea to its top.
const mountain = _shore - _peak;

/// [step] of [count], also between two of them.
Offset _on(double step, int count) {
  final at = (step * (_way.length - 1) / max(1, count - 1)).clamp(0, _way.length - 1).toDouble(), i = min(at.floor(), _way.length - 2);
  return Offset.lerp(_way[i], _way[i + 1], at - i)!;
}

/// Where the shirt stands at [step] of [count], in a box as high as the [mountain]: above the step, and at the summit beside
/// it, because the title of the page is above.
Rect shirtAt(double step, int count, double scale) {
  final at = _on(step, count), size = 54 * scale, wide = size * 272 / 310, aside = (step - count + 2).clamp(0.0, 1.0);
  return Rect.fromLTWH((at.dx + 38 * aside) * scale - wide / 2, (at.dy - _peak - 12 + 36 * aside) * scale - size, wide, size);
}

/// The mountain stands on the lower edge, and the sky fills what is above it.
class Land extends CustomPainter {
  const Land(this.scale, this.divisions, this.division, [this.rise]) : super(repaint: rise);
  final double scale;
  final int divisions;
  final Animation<double>? rise;

  /// Yours, or none.
  final int? division;

  static Path _shape(String points, [List<double>? foot]) {
    final all = [for (final p in points.split(' ')) double.parse(p)];
    final path = Path()..moveTo(all[0], all[1]);
    for (var i = 2; i < all.length; i += 2) {
      path.lineTo(all[i], all[i + 1]);
    }
    if (foot case [final a, final b, final c, final d, final e, final f, final g, final h]) {
      path
        ..quadraticBezierTo(a, b, c, d)
        ..quadraticBezierTo(e, f, g, h);
    }
    return path..close();
  }

  static final _hills = _shape('-8 326 60 214 112 262 172 178 230 240 300 190 420 322 400 336', [300, 348, 195, 338, 90, 328, -10, 332]);
  static final _rock = _shape('20 336 96 232 128 252 206 92 262 176 286 160 384 334', [290, 350, 195, 340, 100, 330, 20, 336]);
  static final _shade = _shape('206 92 262 176 286 160 384 334 310 345 236 343 214 250 232 200');
  static final _snow = _shape('206 92 238 140 222 150 212 136 200 152 188 134 184 137');

  @override
  void paint(Canvas canvas, Size size) {
    final side = (size.width / scale - 390) / 2, top = _shore - size.height / scale;
    canvas
      ..scale(scale)
      ..translate(side, -top);
    final sky = Path()
      ..moveTo(-side, top)
      ..lineTo(390 + side, top)
      ..lineTo(390 + side, 322)
      ..lineTo(390, 322)
      ..quadraticBezierTo(300, 344, 195, 332)
      ..quadraticBezierTo(90, 320, 0, 326)
      ..lineTo(-side, 326)
      ..close();
    const colours = [...sunset, dawn];
    final up = span(rise, 0.65, 1.3), hills = span(rise, 0.6, 1.1), lit = span(rise, 1.2, 1.8, Curves.linear);
    canvas
      ..drawPath(sky, Paint()..shader = ui.Gradient.linear(Offset(0, top), const Offset(0, _shore), colours, const [0, 0.55, 1]))
      ..save()
      ..clipRect(Rect.fromLTRB(-side, top, 390 + side, _shore + 4))
      ..drawCircle(Offset(304, 136 + 240 * (1 - span(rise, 0.55, 1.25))), 36, Paint()..color = const Color(0xfffff1c9))
      ..drawPath(_hills.shift(Offset(0, 160 * (1 - hills))), Paint()..color = const Color(0x8cc4683f))
      ..translate(0, 260 * (1 - up))
      ..drawPath(_rock, Paint()..color = const Color(0xff7a3a55))
      ..drawPath(_shade, Paint()..color = const Color(0xff54284a))
      ..drawPath(_snow, Paint()..color = const Color(0xfffff4e0))
      ..restore();
    final foam = Paint()..color = Chart.foam;
    for (var i = 1; i <= (_way.length - 1) * lit; i++) {
      final a = _way[i - 1], b = _way[i], long = (b - a).distance;
      for (var far = 0.0; far < long; far += 8) {
        canvas.drawCircle(Offset.lerp(a, b, far / long)!, 1.5, foam);
      }
    }
    // On a small map the numbers stay 9 pixels high.
    final own = division == null ? -1 : divisions - division!, dot = max(1.0, 0.86 / scale);
    for (var i = 0; i < divisions * lit; i++) {
      if (lit < 1 && divisions * lit - i < 2) {
        canvas.drawCircle(_on(i.toDouble(), divisions), 9 * dot, Paint()..color = Chart.sand);
        continue;
      }
      _disc(canvas, _on(i.toDouble(), divisions), divisions - i, (i == own ? 10 : 8) * dot, dot, i <= own);
    }
  }

  static void _disc(Canvas canvas, Offset at, int division, double r, double dot, bool lit, [double alpha = 1]) {
    canvas
      ..drawCircle(at, r + 1, Paint()..color = Chart.foam.withValues(alpha: alpha))
      ..drawCircle(at, r - 1, Paint()..color = (lit ? Chart.sand : Shade.dark).withValues(alpha: alpha));
    final number = TextPainter(
      text: TextSpan(
        text: '$division',
        style: big(10.5 * dot, color: (lit ? Shade.dark : Chart.foam).withValues(alpha: alpha)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    number
      ..paint(canvas, at - Offset(number.width / 2, number.height / 2))
      ..dispose();
  }

  /// The front mountain, in a box as high as the [mountain].
  static Path outline(double scale) =>
      _rock.transform((Matrix4.diagonal3Values(scale, scale, 1)..translateByDouble(0, -_peak, 0, 1)).storage);

  @override
  bool shouldRepaint(Land old) => old.scale != scale || old.divisions != divisions || old.division != division || old.rise != rise;
}

/// The divisions that light up behind a shirt on its way up, in a box as high as the [mountain].
class Lights extends CustomPainter {
  const Lights(this.scale, this.step, this.alpha);
  final double scale, step, alpha;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(scale)
      ..translate(0, -_peak);
    final dot = max(1.0, 0.86 / scale);
    for (var i = 0; i < 10; i++) {
      final lit = (step - i + 0.5).clamp(0.0, 1.0);
      if (lit > 0) Land._disc(canvas, _on(i.toDouble(), 10), 10 - i, (8 + 3 * sin(pi * lit)) * dot, dot, true, alpha);
    }
  }

  @override
  bool shouldRepaint(Lights old) => old.scale != scale || old.step != step || old.alpha != alpha;
}

/// The sky from its top down, and at the horizon.
const sunset = [Color(0xfff08a4e), Color(0xfff9c77e)], dawn = Color(0xfff7dca4);

/// Your shirt over its division, in a box as high as the [mountain]. It climbs there from [from], and later from wherever
/// it was.
class Climber extends StatefulWidget {
  const Climber(this.jersey, this.emblem, {super.key, required this.scale, required this.step, required this.count, this.from});
  final String jersey, emblem;
  final double scale;
  final int step, count;
  final int? from;

  @override
  State<Climber> createState() => _ClimberState();
}

class _ClimberState extends State<Climber> with SingleTickerProviderStateMixin {
  late final _at = AnimationController.unbounded(vsync: this, value: (widget.from ?? widget.step).toDouble());

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_at.value != widget.step && !_at.isAnimating) {
      // Without its picture it would climb unseen.
      precacheImage(AssetImage('assets/shirts/${widget.jersey}.webp'), context).then((_) => _go()).ignore();
    }
  }

  @override
  void didUpdateWidget(Climber old) {
    super.didUpdateWidget(old);
    if (old.step != widget.step) _go();
  }

  void _go() {
    if (!mounted) return;
    final goal = widget.step.toDouble(), far = (goal - _at.value).abs();
    if (Motion.still) {
      _at.value = goal;
    } else {
      if (goal > _at.value && !_at.isAnimating) {
        final session = context.session, division = widget.count - widget.step;
        _at.whenMoving(() => session.playOnce('up', 'division $division'));
      }
      _at
          .animateTo(
            goal,
            duration: Duration(milliseconds: 500 + 400 * far.round()),
            curve: Curves.easeInOutSine,
          )
          .ignore();
    }
  }

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.scale;
    return AnimatedBuilder(
      animation: _at,
      child: Shirt(widget.jersey, widget.emblem, size: 54 * k),
      builder: (_, shirt) => Transform.translate(
        offset: shirtAt(_at.value, widget.count, k).topLeft - Offset(0, 7 * k * sin(pi * (_at.value % 1)).abs()),
        child: Align(alignment: Alignment.topLeft, child: shirt),
      ),
    );
  }
}

// ---------- Immortal ----------

/// How high an island is without its name, and the name.
const isle = 82.0, sign = 20.0;

/// A region, in a box as high as [isle] and [sign]. With [fresh] its crown has been won since the map was last seen, and
/// drops onto it.
class Island extends StatelessWidget {
  const Island(
    this.id,
    this.name, {
    super.key,
    required this.won,
    required this.now,
    required this.fresh,
    required this.up,
    required this.onTap,
  });
  final String id, name;
  final bool won, now, fresh;

  /// A little higher than its neighbours.
  final bool up;
  final VoidCallback onTap;

  static Widget picture(String id, double scale) =>
      Image.asset('assets/map/$id.webp', width: 120 * scale, height: 112 * scale, errorBuilder: (_, _, _) => const SizedBox());

  @override
  Widget build(BuildContext context) {
    final k = unit(context), high = MediaQuery.textScalerOf(context).scale(sign);
    return Tap(
      label: [name, if (won) 'crown won', if (now) 'campaign on now'].join(', '),
      onTap: onTap,
      child: Transform.translate(
        offset: Offset(0, up ? -10 * k : 0),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            Positioned(top: -6 * k, child: picture(id, k)),
            Positioned(
              top: 79 * k,
              left: 1,
              right: 1,
              child: Center(
                child: FittedBox(fit: BoxFit.scaleDown, child: _Sign(name, Shade.dark, Tone.onNight, 12, high)),
              ),
            ),
            Positioned(
              top: -4 * k,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (won) _Won(fresh, size: 40 * k),
                  if (now) _Sign('On now', Chart.sand, Shade.dark, 13, high + 4),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Sign extends StatelessWidget {
  const _Sign(this.text, this.color, this.ink, this.size, this.height);
  final String text;
  final Color color, ink;
  final double size, height;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    padding: const EdgeInsets.symmetric(horizontal: 9),
    alignment: Alignment.center,
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(height / 2)),
    child: Text(
      text,
      maxLines: 1,
      style: TextStyle(fontSize: size, fontWeight: FontWeight.w600, color: ink, height: 1.2),
    ),
  );
}

class _Won extends StatefulWidget {
  const _Won(this.fresh, {required this.size});
  final bool fresh;
  final double size;

  @override
  State<_Won> createState() => _WonState();
}

class _WonState extends State<_Won> with SingleTickerProviderStateMixin {
  /// How far above the island it still is, as a part of the way.
  late final _up = AnimationController.unbounded(vsync: this, value: widget.fresh && !Motion.still ? 1 : 0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_up.value != 0 && !_up.isAnimating) {
      precacheImage(const AssetImage(Crown.gold), context).then((_) => _fall()).ignore();
    }
  }

  void _fall() {
    if (!mounted || _up.isAnimating) return;
    final session = context.session;
    _up
      ..whenMoving(() => session.play('crown'))
      ..spring(0, Motion.drop);
  }

  @override
  void dispose() {
    _up.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _up,
    builder: (_, crown) => Transform.translate(offset: Offset(0, -14 * widget.size * _up.value), child: crown),
    child: Container(
      width: widget.size,
      height: widget.size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(color: Shade.dark, shape: BoxShape.circle),
      child: Crown(true, size: widget.size * 0.82),
    ),
  );
}

/// Something on the map to tap. It gives way like every button, but has no surface that could light up.
class Tap extends StatelessWidget {
  const Tap({super.key, required this.label, required this.onTap, required this.child});
  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    onTap: onTap,
    excludeSemantics: true,
    child: Give(GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: child)),
  );
}
