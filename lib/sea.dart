/// The sea of the map: the water with its brush lines, the swell that lifts the islands, and the surf at the foot of the
/// mountain. Two shaders draw the water, and without them it is a plain [Sea] that lies still.
library;

import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'breakers.dart';
import 'map.dart';
import 'motion.dart';
import 'theme.dart';
import 'session.dart';

/// Where the parts of the map lie on the page, in pixels: where the sea begins, how wide the map is and in how many columns
/// its islands stand, the words on the water, and the middle of the two rows of islands and of the island of your friends.
typedef Places = ({double shore, double wide, int columns, Rect title, double upper, double lower, double friends, Rect words});

/// The seconds the water has moved.
final tide = ValueNotifier<double>(0);

double _long(double x, double y, double t) => 2 * pi * (x / 230 + y / 420 - t / 5.2);
double _short(double x, double y, double t) => 2 * pi * (x / 120 - y / 210 - t / 3.4);

/// How high the water stands at a place of the sea, in units, and how it leans there. A long swell with a short one across it.
double swell(double x, double y, double t) => 2.6 * sin(_long(x, y, t)) + 1.1 * sin(_short(x, y, t));
double lean(double x, double y, double t) => cos(_long(x, y, t)) + 0.6 * cos(_short(x, y, t));

/// The sea in motion, with [child] in it. It rests while nobody sees it, and lies still for who turned it off in the settings.
class Waves extends StatefulWidget {
  const Waves(this.at, {super.key, this.rise, this.heard = true, required this.child});

  /// Called when the page is laid out, with the box of this widget.
  final Places Function(RenderBox sea) at;

  /// The [opening], in which the sea flows in from below.
  final Animation<double>? rise;

  /// Off for a small picture of it.
  final bool heard;
  final Widget child;

  @override
  State<Waves> createState() => _WavesState();
}

class _WavesState extends State<Waves> with SingleTickerProviderStateMixin {
  final _water = Water();
  late final _ticker = createTicker(_move);
  late final _life = AppLifecycleListener(
    onShow: () {
      _water.renew();
      _sound();
    },
    onHide: () => _session.soundSea(this, false),
  );
  late Session _session;
  Duration _last = Duration.zero, _shown = Duration.zero;

  @override
  void initState() {
    super.initState();
    _life;
  }

  /// It is heard while it moves, but not in the [opening], which has a sound of its own.
  void _sound() {
    if (!widget.heard) return;
    final seen = TickerMode.valuesOf(context).enabled;
    _session.soundSea(this, _ticker.isActive && seen && widget.rise == null && _session.hears(.waves));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Told of a change of the setting.
    MediaQuery.disableAnimationsOf(context);
    _session = SessionScope.of(context);
    _run(Water.ready && !Motion.still && _session.settings['sea']!);
    _sound();
  }

  void _run(bool moves) {
    if (moves == _ticker.isActive) return;
    _last = _shown = Duration.zero;
    moves ? _ticker.start().ignore() : _ticker.stop();
  }

  void _move(Duration at) {
    // After a rest it goes on from where it was.
    tide.value += min(0.05, (at - _last).inMicroseconds / 1e6);
    _last = at;
    // The water itself needs no more than about 60 pictures a second.
    if (at - _shown < const Duration(microseconds: 10500)) return;
    _shown = at;
    _water.beat();
  }

  @override
  void dispose() {
    _session.soundSea(this, false);
    _life.dispose();
    _ticker.dispose();
    _water.dispose();
    super.dispose();
  }

  Places _places() => widget.at(context.findRenderObject()! as RenderBox);

  @override
  Widget build(BuildContext context) {
    final rise = widget.rise, k = unit(context);
    return Stack(
      children: [
        if (rise != null || !Water.ready)
          const Positioned.fill(
            child: RepaintBoundary(child: CustomPaint(painter: Sea())),
          ),
        if (rise != null)
          Positioned.fill(
            child: RepaintBoundary(child: CustomPaint(painter: Dry(rise))),
          ),
        if (Water.ready)
          Positioned.fill(
            child: Come(
              rise,
              1.6,
              2,
              child: RepaintBoundary(child: CustomPaint(painter: _Open(_water, k, _places))),
            ),
          ),
        widget.child,
        if (Water.ready)
          Positioned.fill(
            child: IgnorePointer(
              child: Come(
                rise,
                1.6,
                2,
                child: RepaintBoundary(child: CustomPaint(painter: _Surf(_water, k, _places))),
              ),
            ),
          ),
      ],
    );
  }
}

/// Something that floats at a place of the sea, in units. It fills the box it is given.
class Afloat extends StatelessWidget {
  const Afloat(this.x, this.y, {super.key, this.heavy = 1, required this.child});
  final double x, y, heavy;
  final Widget child;

  @override
  Widget build(BuildContext context) => Flow(
    clipBehavior: Clip.none,
    delegate: _Lift(x, y, heavy, unit(context), TickerMode.valuesOf(context).enabled ? tide : null),
    children: [child],
  );
}

/// Moves what was drawn before: nothing is built, laid out or drawn again for it.
class _Lift extends FlowDelegate {
  const _Lift(this.x, this.y, this.heavy, this.scale, this.on) : super(repaint: on);
  final double x, y, heavy, scale;
  final Listenable? on;

  @override
  void paintChildren(FlowPaintingContext context) {
    final t = tide.value, tilt = lean(x, y, t) / heavy, half = context.size.center(Offset.zero);
    context.paintChild(
      0,
      transform: Matrix4.translationValues(half.dx + 0.7 * scale * tilt, half.dy + swell(x, y, t) * scale / heavy, 0)
        ..rotateZ(0.016 * tilt)
        ..translateByDouble(-half.dx, -half.dy, 0, 1),
    );
  }

  @override
  bool shouldRepaint(_Lift old) => old.x != x || old.y != y || old.heavy != heavy || old.scale != scale || old.on != on;
}

/// The pictures of the water of one page. Whoever paints first after a [beat] makes the new one, and the others use it too.
class Water extends ChangeNotifier {
  static ui.FragmentProgram? _flowing, _swaying;

  static bool get ready => _flowing != null && _swaying != null;

  /// Where a shader cannot be had the sea stays plain.
  static Future<void> load() async {
    try {
      _flowing = await ui.FragmentProgram.fromAsset('shaders/flow.frag');
      _swaying = await ui.FragmentProgram.fromAsset('shaders/sea.frag');
    } on Object catch (e) {
      debugPrint('The sea stays plain: $e');
    }
  }

  late final _flow = _flowing!.fragmentShader(), _sway = _swaying!.fragmentShader();
  late final _paint = Paint()..shader = _sway;

  /// The water is painted for the day.
  static Paint get _soft => Paint()
    ..filterQuality = FilterQuality.low
    ..colorFilter = Shade.night ? const ColorFilter.mode(Color(0xff8494a4), BlendMode.modulate) : null;

  /// The brush lines, which are painted once for a page, that page, and the last picture of the water.
  ui.Image? _lines, _last;
  (Size, double, Places?)? _page;
  double? _time;

  /// How far down the page the picture begins, a little above the shore because the surf runs up there.
  double _top = 0;

  /// Pixels of the brush lines and of the moving water for each of the page. The water is soft, so that nobody sees them.
  static const _sharp = 2.4, _fine = 1.8;

  void beat() => notifyListeners();

  /// Android may have thrown the pictures away while the app was not seen.
  void renew() {
    _clear();
    notifyListeners();
  }

  void _clear() {
    _lines?.dispose();
    _last?.dispose();
    _lines = _last = null;
    _page = null;
  }

  @override
  void dispose() {
    _clear();
    if (ready) {
      _flow.dispose();
      _sway.dispose();
    }
    super.dispose();
  }

  /// Paints the water of a page of that [size] down to [end], or to its lower edge.
  void paint(Canvas canvas, Size size, double scale, Places? at, {double? end}) {
    final page = (size, scale, at);
    if (page != _page) {
      _clear();
      _page = page;
      _draw(size, scale, at);
    }
    if (_last == null || _time != tide.value) _shoot(size, scale, at?.shore ?? 0);
    final last = _last!, to = min(size.height, end ?? size.height), high = last.height * (to - _top) / (size.height - _top);
    canvas.drawImageRect(last, Rect.fromLTWH(0, 0, last.width * 1.0, high), Rect.fromLTRB(0, _top, size.width, to), _soft);
  }

  void _draw(Size size, double scale, Places? at) {
    final shore = at?.shore ?? 0;
    double row(double? y) => y == null ? -500 : (y - shore) / scale;
    List<double> words(Rect? r) => r == null ? const [0, -500, 0, -500] : [r.left / scale, row(r.top), r.right / scale, row(r.bottom)];
    final values = [
      size.width / scale,
      (size.height - shore) / scale,
      scale * _sharp,
      (at?.wide ?? size.width) / scale,
      (at?.columns ?? 4) * 1.0,
      row(at?.upper),
      row(at?.lower),
      row(at?.friends),
      ...words(at?.title),
      ...words(at?.words),
    ];
    for (final (i, value) in values.indexed) {
      _flow.setFloat(i, value);
    }
    final lines = _lines = _shot(Paint()..shader = _flow, size.width * _sharp, (size.height - shore) * _sharp);
    _top = max(0.0, shore - 30 * scale);
    _sway
      ..setFloat(0, size.width / scale)
      ..setFloat(1, (size.height - shore) / scale)
      ..setFloat(2, (shore - _top) * _fine)
      ..setFloat(3, scale * _fine)
      ..setImageSampler(0, lines, filterQuality: FilterQuality.low);
  }

  void _shoot(Size size, double scale, double shore) {
    _last?.dispose();
    _sway.setFloat(4, _time = tide.value);
    _last = _shot(_paint, size.width * _fine, (size.height - _top) * _fine);
  }

  static ui.Image _shot(Paint paint, double width, double height) {
    final wide = max(1, width.ceil()), high = max(1, height.ceil()), ink = ui.PictureRecorder();
    Canvas(ink).drawRect(Rect.fromLTWH(0, 0, wide * 1.0, high * 1.0), paint);
    final drawn = ink.endRecording(), image = drawn.toImageSync(wide, high);
    drawn.dispose();
    return image;
  }
}

/// The open water with the [Breakers] on it.
class _Open extends CustomPainter {
  _Open(this.water, this.scale, this.places) : super(repaint: water);
  final Water water;
  final double scale;
  final Places Function() places;

  @override
  void paint(Canvas canvas, Size size) {
    final at = places();
    water.paint(canvas, size, scale, at);
    Breakers.paint(canvas, size, scale, at);
  }

  /// The map was built again, so its parts may lie elsewhere.
  @override
  bool shouldRepaint(_Open old) => true;
}

/// The surf that runs up the foot of the mountain and back, over the land.
class _Surf extends CustomPainter {
  _Surf(this.water, this.scale, this.places) : super(repaint: water);
  final Water water;
  final double scale;
  final Places Function() places;

  static const _step = 4.0;
  static final _thin = Paint()..color = const Color(0x59d3f1f2), _foam = Paint()..color = const Color(0xe6fdf6e6);

  /// Round hollows between narrow tops, from 0 to 1.
  static double _crest(double u) {
    final s = sin(pi * u).abs();
    return (1 - s) * (1 - s) * 0.45 + (1 - s) * 0.55;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final at = places(), shore = at.shore, wide = size.width / scale, t = tide.value;
    // It comes in faster than it leaves, not everywhere at once.
    double wash(double x, double late) {
      final u = 2 * pi * (t / 5.2 - x / 520 - late);
      return 3.4 * sin(u + 0.5 * sin(u));
    }

    double edge(double x, double late) =>
        -4 -
        wash(x, late) -
        2.6 * _crest((x - t * 9) / 62) -
        1.4 * sin(2 * pi * ((x + t * 5) / 150)) -
        5 * sin(pi * (x / wide).clamp(0, 1));
    List<Offset> along(double late, double down) => [
      for (var x = -_step; x < wide + 2 * _step; x += _step) Offset(x, edge(x, late) + down),
    ];
    Path line(List<Offset> top, double down, double thick) => Path()
      ..addPolygon([
        ...top,
        for (final p in top.reversed) p + Offset(0, thick * (0.55 + 0.45 * sin(2 * pi * ((p.dx - t * 7) / 88 + down / 9)))),
      ], true);

    final front = along(0, 0), last = front.last.dx;
    canvas
      ..save()
      ..translate(0, shore)
      ..scale(scale)
      ..save()
      ..clipPath(Path()..addPolygon([...front, Offset(last, 7), const Offset(-_step, 7)], true))
      ..scale(1 / scale)
      ..translate(0, -shore);
    water.paint(canvas, size, scale, at, end: shore + 8 * scale);
    canvas
      ..restore()
      ..drawPath(line(along(0.10, 5.5), 5.5, 1.5), _thin)
      ..drawPath(line([for (final p in front) p - const Offset(0, 0.6)], -0.6, 2.7), _foam)
      ..restore();
  }

  @override
  bool shouldRepaint(_Surf old) => true;
}

/// The same water in a small picture, where it lies still.
class StillWater extends CustomPainter {
  const StillWater(this.scale);
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    if (!Water.ready) return const Sea().paint(canvas, size);
    Water()
      ..paint(canvas, size, scale, null)
      ..dispose();
  }

  @override
  bool shouldRepaint(StillWater old) => old.scale != scale;
}

/// The water without the shaders, and below the [Dry] land of the opening.
class Sea extends CustomPainter {
  const Sea();

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..scale(size.width, size.height)
    ..drawRect(
      const Rect.fromLTWH(0, 0, 1, 1),
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(0.5, 0.42),
          0.75,
          Shade.night ? [Shade.seas.first, Shade.seas.last] : const [Color(0xff1d778e), Color(0xff0b3c58)],
        ),
    );

  @override
  bool shouldRepaint(Sea old) => false;
}

/// The dawn over the whole page, until the sea flows in from below.
class Dry extends CustomPainter {
  const Dry(this.rise) : super(repaint: rise);
  final Animation<double> rise;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = size.height * (1 - span(rise, 0.95, 1.7, Curves.easeInOutSine));
    if (edge <= 0) return;
    final wide = size.width / 4,
        shore = Path()
          ..lineTo(size.width, 0)
          ..lineTo(size.width, edge);
    for (var i = 0; i < 4; i++) {
      shore.relativeQuadraticBezierTo(-wide / 2, i.isEven ? 22 : -22, -wide, 0);
    }
    canvas.drawPath(shore..close(), Paint()..color = dawn);
  }

  @override
  bool shouldRepaint(Dry old) => old.rise != rise;
}
