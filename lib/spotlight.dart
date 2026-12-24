/// Looking at one way to play: the camera moves to it over the map, everything around it goes dark, and it comes alive once.
/// Only transforms and one small picture of the dark change while it moves; the map itself is not built again.
library;

import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'map.dart';
import 'motion.dart';
import 'widgets.dart';
import 'world.dart';

enum Mode { glory, immortal, friendly }

/// A way to play, or with a number one region of Immortal.
typedef Spot = (Mode mode, int? region);

class Spotlight extends StatefulWidget {
  const Spotlight({super.key, this.foot = 0, this.sample, this.onDark, required this.child});

  /// How much of the page is covered from below while something is looked at.
  final double foot;

  /// The shirt that climbs the mountain. Without one the look is short and nothing comes alive, because a page follows.
  final Worn? sample;

  /// A tap beside everything that can be looked at.
  final VoidCallback? onDark;
  final WorldMap child;

  static SpotlightState? of(BuildContext context) => context.getInheritedWidgetOfExactType<_Scope>()?.state;

  @override
  State<Spotlight> createState() => SpotlightState();
}

class _Scope extends InheritedWidget {
  const _Scope(this.state, {required super.child});
  final SpotlightState state;

  @override
  bool updateShouldNotify(_Scope old) => false;
}

class _Pulse extends ChangeNotifier {
  void beat() => notifyListeners();
}

/// Something that is looked at, or was a moment ago.
class _Beam {
  _Beam(this.spot, this.dark, this.scrolled, this.live);
  final Spot spot;

  /// The dark around it, a quarter as large as the page and as high again above and below it.
  final ui.Image dark;

  /// How far the map was scrolled when [dark] was drawn.
  final double scrolled;

  /// Runs once, while it comes alive.
  final AnimationController live;
  double weight = 0, before = 0;

  void dispose() {
    dark.dispose();
    live.dispose();
  }
}

class SpotlightState extends State<Spotlight> with TickerProviderStateMixin {
  static const _most = 1.6, _dark = 0.72, _fine = 4.0;

  late final _move = AnimationController(vsync: this)..addListener(_step);
  final _pulse = _Pulse(), scroll = ScrollController();
  final _beams = <_Beam>[], _marks = <Spot, GlobalKey>{}, _map = GlobalKey();
  Curve _curve = Curves.linear;
  ({double zoom, Offset shift}) _now = (zoom: 1, shift: Offset.zero),
      _from = (zoom: 1, shift: Offset.zero),
      _to = (zoom: 1, shift: Offset.zero);
  Spot? _at;
  (Size, double)? _drawnFor;

  bool get _brief => widget.sample == null;

  /// What [spot] is on the map. The words of Glory and of Friendly have the number 0.
  GlobalKey mark(Mode mode, [int? part]) => _marks.putIfAbsent((mode, part), GlobalKey.new);

  /// Where [spot] is on the map, or on the screen.
  Rect? place(Spot spot, {bool onScreen = false}) {
    final box = _marks[spot]?.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return MatrixUtils.transformRect(box.getTransformTo(onScreen ? null : _map.currentContext!.findRenderObject()), Offset.zero & box.size);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final now = (MediaQuery.sizeOf(context), MediaQuery.textScalerOf(context).scale(10));
    if (_drawnFor != null && _drawnFor != now && _beams.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final at = _at;
        _clear();
        at == null ? home() : look(at);
      });
    }
    _drawnFor = now;
  }

  void _clear() {
    for (final b in _beams) {
      b.dispose();
    }
    _beams.clear();
    _at = null;
  }

  @override
  void dispose() {
    _clear();
    _move.dispose();
    _pulse.dispose();
    scroll.dispose();
    super.dispose();
  }

  // ---------- The camera ----------

  void look(Spot spot) {
    final target = _frame(spot);
    if (spot == _at || target == null) return;
    final page = context.size!, padding = MediaQuery.paddingOf(context);
    if (!_beams.any((b) => b.spot == spot)) {
      final live = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
      _beams.add(_Beam(spot, _drawDark(spot, page), scroll.offset, live..addListener(_pulse.beat)));
      if (!_brief) Motion.still ? live.value = 1 : live.forward().ignore();
    }
    _at = spot;
    final free = Rect.fromLTRB(0, padding.top - 8, page.width, max(padding.top + 80, page.height - widget.foot));
    // With large text the map is longer than the page.
    var rect = target;
    if (!_brief && scroll.position.maxScrollExtent > 0) {
      final up = target.height > free.height ? target.top - free.top : target.center.dy - free.center.dy;
      final to = (scroll.offset + up).clamp(0.0, scroll.position.maxScrollExtent);
      rect = target.translate(0, scroll.offset - to);
      _scrollTo(to);
    }
    if (Motion.still) return _start(1, Offset.zero);
    var zoom = min(free.width / rect.width, free.height / rect.height).clamp(1.0, _most);
    if (_brief) zoom = (1 + zoom) / 2;
    double kept(double shift, double long) => shift.clamp(long * (1 - zoom), 0);
    final shift = free.center - rect.center * zoom;
    _start(zoom, Offset(kept(shift.dx, page.width), kept(shift.dy, page.height)));
  }

  /// Back to the whole map, from wherever the camera is.
  void home({bool top = false}) {
    if (top && scroll.hasClients && scroll.offset > 0) _scrollTo(0);
    if (_at == null) return;
    _at = null;
    _start(1, Offset.zero);
  }

  Duration get _time => Duration(milliseconds: _brief ? 250 : 700);

  void _scrollTo(double to) =>
      Motion.still ? scroll.jumpTo(to) : scroll.animateTo(to, duration: _time, curve: Curves.easeInOutCubic).ignore();

  void _start(double zoom, Offset shift) {
    // One that is moving already does not stop to start again.
    _curve = _move.isAnimating || _brief ? Curves.easeOutCubic : Curves.easeInOutCubic;
    _from = _now;
    _to = (zoom: zoom, shift: shift);
    for (final b in _beams) {
      b.before = b.weight;
    }
    _move.duration = _time;
    Motion.still ? _finish() : _move.forward(from: 0).ignore();
  }

  void _finish() {
    _move.value = 0;
    _move.value = 1;
  }

  void _step() {
    final t = _curve.transform(_move.value);
    _now = (zoom: ui.lerpDouble(_from.zoom, _to.zoom, t)!, shift: Offset.lerp(_from.shift, _to.shift, t)!);
    for (final b in _beams) {
      b.weight = ui.lerpDouble(b.before, b.spot == _at ? 1 : 0, t)!;
    }
    if (_move.value == 1) {
      _beams.removeWhere((b) {
        if (b.weight == 0) b.dispose();
        return b.weight == 0;
      });
    }
    _pulse.beat();
  }

  /// What has to be seen of [spot].
  Rect? _frame(Spot spot) {
    final rect = place(spot);
    if (rect == null) return null;
    final words = place((spot.$1, 0)) ?? rect;
    return switch (spot) {
      // The slope behind may leave the page, the way up may not.
      (Mode.glory, _) => Rect.fromLTRB(words.left - 8, min(words.top, rect.top), rect.left + rect.width * 330 / 390, rect.bottom),
      (Mode.immortal, null) => Rect.fromLTRB(rect.left + 8, rect.top, rect.right - 8, rect.bottom),
      (Mode.immortal, _) => rect,
      (Mode.friendly, _) => rect.expandToInclude(words).inflate(4),
    };
  }

  // ---------- The dark ----------

  /// Dusk over all but the place of [spot]: the mountain with its sky, the sea with the regions, or the sea with the island
  /// of your friends. It ends where one place meets the next, so that nothing is cut out. One region stands in a pool of
  /// light. Drawn once for each look, and small.
  ui.Image _drawDark(Spot spot, Size page) {
    final rect = place(spot)!, land = place((Mode.glory, null))!, all = Rect.fromLTRB(0, -page.height, page.width, 2 * page.height);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(1 / _fine)
      ..translate(0, page.height)
      ..drawRect(
        all,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, land.top + land.height * 0.55),
            Offset(0, land.bottom),
            const [Color(0xff2b1030), Color(0xff06202f)],
          ),
      );
    final light = Paint()..blendMode = BlendMode.dstOut;
    if (spot.$2 != null) {
      final wide = rect.width * 1.5;
      light.shader = ui.Gradient.radial(rect.center, wide, _fall, [for (final t in _soft) 0.3 + 0.7 * t]);
      canvas.drawCircle(rect.center, wide, light);
    } else {
      final (top, bottom) = switch (spot.$1) {
        Mode.glory => (all.top, rect.bottom - 4),
        Mode.immortal => (rect.top, rect.bottom),
        Mode.friendly => (min(rect.top, place((Mode.friendly, 0))!.top), all.bottom),
      };
      final soft = page.height * 0.2;
      double at(double y) => ((y - all.top) / all.height).clamp(0, 1);
      light.shader = ui.Gradient.linear(
        all.topLeft,
        all.bottomLeft,
        [..._fall.reversed, ..._fall],
        [for (final t in _soft.reversed) at(top - soft * t), for (final t in _soft) at(bottom + soft * t)],
      );
      canvas.drawRect(all, light);
    }
    final picture = recorder.endRecording();
    final dark = picture.toImageSync((page.width / _fine).ceil(), (3 * page.height / _fine).ceil());
    picture.dispose();
    return dark;
  }

  /// How light falls off: slowly at both ends, so that no edge is seen.
  static final _soft = [for (var i = 0; i <= 8; i++) i / 8];
  static final _fall = [for (final t in _soft) Color.fromRGBO(0, 0, 0, 1 - t * t * (3 - 2 * t))];

  static Rect _whole(ui.Image i) => Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble());

  // ---------- Coming alive ----------

  /// How high number [i] of [count] is lifted, from 0 to 1. They go one after the other, a single region alone.
  double lift(Mode mode, int i, int count) {
    var high = 0.0;
    for (final _Beam(:spot, :live, :weight) in _beams) {
      if (spot.$1 != mode || spot.$2 != null && spot.$2 != i) continue;
      final from = spot.$2 == null ? 0.15 + 0.45 * i / count : 0.3;
      high += weight * sin(pi * ((live.value - from) / 0.4).clamp(0, 1));
    }
    return high;
  }

  /// The mountain's own part, over the dark: the shirt reaches above the top.
  Widget _climb(Worn sample) => AnimatedBuilder(
    animation: Listenable.merge([_pulse, scroll]),
    child: Shirt(sample.$1, sample.$2, size: 54),
    builder: (_, shirt) {
      final beam = _beams.where((b) => b.spot.$1 == Mode.glory).firstOrNull, on = beam == null ? null : place(beam.spot);
      if (beam == null || on == null) return const SizedBox();
      final k = on.height / mountain, t = ((beam.live.value - 0.1) / 0.9).clamp(0.0, 1.0), step = 9 * Curves.easeInOutSine.transform(t);
      final at = shirtAt(step, 10, k).shift(on.topLeft - Offset(0, 7 * k * sin(pi * (step % 1)).abs()));
      return Stack(
        children: [
          Positioned.fromRect(
            rect: on,
            child: CustomPaint(painter: Lights(k, step, beam.weight)),
          ),
          // Large words stand where it would arrive.
          if (!largeText(context))
            Positioned(
              left: at.left,
              top: at.top,
              child: Opacity(
                opacity: beam.weight,
                child: Transform.scale(scale: k, alignment: Alignment.topLeft, child: shirt),
              ),
            ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) => _Scope(
    this,
    child: AnimatedBuilder(
      animation: _pulse,
      builder: (_, page) => Transform(
        transform: Matrix4.translationValues(_now.shift.dx, _now.shift.dy, 0)..scaleByDouble(_now.zoom, _now.zoom, 1, 1),
        child: page,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: () => _at == null ? null : widget.onDark?.call(),
            child: RepaintBoundary(key: _map, child: widget.child),
          ),
          IgnorePointer(
            child: RepaintBoundary(child: CustomPaint(painter: _DarkPainter(this))),
          ),
          if (widget.sample case final sample?)
            IgnorePointer(
              child: ExcludeSemantics(child: RepaintBoundary(child: _climb(sample))),
            ),
        ],
      ),
    ),
  );
}

class _DarkPainter extends CustomPainter {
  _DarkPainter(this.of) : super(repaint: Listenable.merge([of._pulse, of.scroll]));
  final SpotlightState of;

  @override
  void paint(Canvas canvas, Size size) {
    // From one to the next both are drawn, each as strong as it takes for what is dark in both to stay as dark as it was.
    var sum = 0.0;
    for (final b in of._beams) {
      final before = 1 - SpotlightState._dark * sum;
      sum += b.weight;
      final alpha = 1 - (1 - SpotlightState._dark * sum) / before;
      if (alpha <= 0) continue;
      canvas.drawImageRect(
        b.dark,
        SpotlightState._whole(b.dark),
        Rect.fromLTWH(0, -size.height + b.scrolled - of.scroll.offset, size.width, 3 * size.height),
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, alpha.clamp(0, 1))
          ..filterQuality = FilterQuality.low,
      );
    }
  }

  @override
  bool shouldRepaint(_DarkPainter old) => old.of != of;
}

/// One of the parts of a [mode] that rise one after the other when it is looked at.
class Stir extends StatelessWidget {
  const Stir(this.mode, this.index, this.count, {super.key, required this.by, required this.child});
  final Mode mode;
  final int index, count;

  /// How high, in pixels.
  final double by;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final spot = Spotlight.of(context);
    if (spot == null || spot._brief) return child;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: spot._pulse,
        child: child,
        builder: (_, child) => Transform.translate(offset: Offset(0, -by * spot.lift(mode, index, count)), child: child),
      ),
    );
  }
}

/// Gives way while the mountain is looked at: the shirt climbs to where this stands.
class Aside extends StatelessWidget {
  const Aside({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final spot = Spotlight.of(context);
    if (spot == null || spot._brief) return child;
    return AnimatedBuilder(
      animation: spot._pulse,
      child: child,
      builder: (_, child) => Opacity(
        opacity: 1 - (spot._beams.where((b) => b.spot.$1 == Mode.glory).firstOrNull?.weight ?? 0).clamp(0, 1),
        child: child,
      ),
    );
  }
}
