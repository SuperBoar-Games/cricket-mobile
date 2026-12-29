/// What the first open is made of besides the map: the night it begins in, and the panel over it.
library;

import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import 'map.dart';
import 'motion.dart';
import 'scene.dart' show OnSea;
import 'session.dart';
import 'stumps.dart';
import 'theme.dart';

/// How long the ball takes to bowl the stumps of the start screen.
const bowling = Duration(milliseconds: 950);

/// The page behind is built in the first moments, which would make the ball jump. The stumps just stand until then.
const settling = Duration(milliseconds: 150);

/// The ball that bowls the stumps, for a page that begins with it.
mixin Bowls<T extends StatefulWidget> on State<T>, TickerProviderStateMixin<T> {
  late final AnimationController bowl, _stand;

  @override
  void initState() {
    super.initState();
    bowl = AnimationController(vsync: this, duration: bowling);
    _stand = AnimationController(vsync: this, duration: settling);
  }

  /// Goes on with [then] unless [bowl] was set to its end meanwhile.
  void bowlThen(VoidCallback then) {
    // Not before the first picture is there, or the start of it would be lost.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        await _stand.forward().orCancel;
        if (!bowl.isDismissed || !mounted) return;
        context.session.play('open');
        await bowl.forward().orCancel;
      } on TickerCanceled {
        return;
      }
      if (mounted) then();
    });
  }

  @override
  void dispose() {
    _stand.dispose();
    bowl.dispose();
    super.dispose();
  }
}

/// The standing stumps of the start screen, exactly where Android and the iPhone show them. [bowl] sends the ball in, which
/// makes them the mark. With [shut] the dark around it draws together to the top left: to the round button there, the menu of
/// the home page, or, without a [menu], to the mark alone.
class Night extends CustomPainter {
  Night(this.bowl, this.shut, this.top, {this.menu = true}) : super(repaint: Listenable.merge([bowl, shut]));
  final Animation<double> bowl, shut;
  final bool menu;

  /// Height of the status bar.
  final double top;

  /// The mark of drawable/mark.xml and of the iPhone's LaunchImage, in the middle of the screen.
  static const _scale = 2.4;

  @override
  void paint(Canvas canvas, Size size) {
    final t = shut.value, middle = size.center(Offset.zero);
    final button = Rect.fromLTWH(12, top + 8, 48, 48), small = menu ? 0.56 : 48 / 64;
    final hole = RRect.lerp(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.zero),
      // Half a pixel inside the mark, or the dark would show as a rim around it
      menu
          ? RRect.fromRectAndRadius(button, const Radius.circular(24))
          : RRect.fromRectAndRadius(button.deflate(0.5), const Radius.circular(11.5)),
      t,
    )!;
    canvas
      ..clipRRect(hole)
      ..drawPaint(Paint()..color = Color.lerp(Tone.bg, menu ? edition.ground : Shade.dark, t)!);
    final said = Curves.easeOutCubic.transform(((bowl.value - hit) / 0.35).clamp(0, 1)), seen = said * max(0, 1 - 2 * t);
    if (seen > 0.01) {
      final name = TextPainter(
        text: TextSpan(
          text: appName,
          style: big(34, color: Tone.onNight.withValues(alpha: seen)),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      name
        ..paint(canvas, middle + Offset(-name.width / 2, 92 + 10 * (1 - said)))
        ..dispose();
    }
    final at = Offset.lerp(middle, button.center, t)!;
    canvas
      ..translate(at.dx, at.dy)
      ..scale(lerpDouble(_scale, small, t)!)
      ..translate(-32, -32);
    drawMark(canvas, bowl.value);
  }

  @override
  bool shouldRepaint(Night old) => old.top != top || old.bowl != bowl || old.shut != shut;
}

/// The opening of the app for somebody who is signed in: the stumps are bowled, and the home page, which lies and loads
/// behind, is [seen] from then on. A tap ends it.
class Bowled extends StatefulWidget {
  const Bowled({super.key, required this.seen, required this.done});
  final VoidCallback seen, done;

  @override
  State<Bowled> createState() => _BowledState();
}

class _BowledState extends State<Bowled> with TickerProviderStateMixin, Bowls {
  late final _shut = AnimationController(vsync: this, duration: const Duration(milliseconds: 750));
  late final _hole = _shut.drive(CurveTween(curve: const Interval(0.05, 0.85, curve: Curves.easeInOutCubic)));
  late final _fade = _shut.drive(Tween(begin: 1.0, end: 0.0).chain(CurveTween(curve: const Interval(0.82, 1))));

  @override
  void initState() {
    super.initState();
    bowlThen(() {
      widget.seen();
      _shut.forward().then((_) => mounted ? widget.done() : null).ignore();
    });
  }

  @override
  void dispose() {
    _shut.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    onTapDown: (_) => widget.done(),
    child: FadeTransition(
      opacity: _fade,
      child: RepaintBoundary(
        child: CustomPaint(painter: Night(bowl, _hole, MediaQuery.viewPaddingOf(context).top), size: Size.infinite),
      ),
    ),
  );
}

// ---------- The panel ----------

final soft = small.copyWith(fontSize: 15, color: Shade.onSea);

class PanelTitle extends StatelessWidget {
  const PanelTitle(this.text, {super.key, this.back});
  final String text;
  final VoidCallback? back;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (back != null)
        IconButton(
          tooltip: 'Back',
          onPressed: back,
          icon: const Icon(Icons.arrow_back, color: Tone.onNight),
        ),
      Expanded(
        child: Semantics(
          header: true,
          // Large as it is, it must leave room for what it stands over.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.5,
            child: Text(text, style: big(24, color: Tone.onNight, height: 1.15)),
          ),
        ),
      ),
    ],
  );
}

/// Text that gives way to other text: the old goes, the new comes, and the height follows.
class Turning extends StatelessWidget {
  const Turning(this.child, {super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (Motion.still) return child;
    const time = Duration(milliseconds: 400);
    return AnimatedSize(
      duration: time,
      curve: Curves.easeInOutCubic,
      alignment: Alignment.topLeft,
      child: AnimatedSwitcher(
        duration: time,
        switchInCurve: const Interval(0.45, 1),
        switchOutCurve: const Interval(0.6, 1),
        layoutBuilder: (now, before) => Stack(
          children: [
            for (final old in eachOnce(before.where((old) => old.key != now?.key)))
              Positioned(
                key: old.key,
                left: 0,
                right: 0,
                top: 0,
                child: ExcludeSemantics(child: old),
              ),
            ?now,
          ],
        ),
        child: child,
      ),
    );
  }
}

/// Buttons side by side, or one below the other when the text is large.
class Choices extends StatelessWidget {
  const Choices(this.buttons, {super.key});
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => largeText(context)
      ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [for (final b in buttons) Give(b)])
      : Row(spacing: 8, children: [for (final b in buttons) Expanded(child: Give(b))]);
}

/// Lies at the foot of the page and stays above the keyboard. Its parts scroll; [foot] does not, unless the text is so large
/// that it would leave them no room. While somebody types it always stays in sight.
class PanelCard extends StatelessWidget {
  const PanelCard({super.key, required this.children, required this.foot, this.rise});
  final List<Widget> children;
  final Widget foot;
  final Animation<double>? rise;

  @override
  Widget build(BuildContext context) {
    final keys = MediaQuery.viewInsetsOf(context).bottom, edge = MediaQuery.viewPaddingOf(context);
    final large = keys == 0 && largeText(context);
    final below = max(keys + 8, max(edge.bottom, 12.0)), most = MediaQuery.sizeOf(context).height - below - edge.top - 8;
    final panel = Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, below),
      child: Center(
        heightFactor: 1,
        child: Container(
          constraints: BoxConstraints(maxWidth: 560, maxHeight: most),
          decoration: card,
          clipBehavior: Clip.antiAlias,
          child: Material(
            type: MaterialType.transparency,
            child: OnSea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(16, 16, 16, large ? 16 : 0),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [...children, if (large) foot]),
                    ),
                  ),
                  if (!large) Padding(padding: const EdgeInsets.all(14), child: foot),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    // It comes up from the edge, in the opening and when it changes.
    if (rise case final rise?) {
      return AnimatedBuilder(
        animation: rise,
        child: panel,
        builder: (_, child) => Transform.translate(offset: Offset(0, 420 * (1 - span(rise, 2.2, 2.7))), child: child),
      );
    }
    return TweenAnimationBuilder(
      tween: Tween(begin: Motion.still ? 0.0 : 1.0, end: 0.0),
      duration: Motion.long,
      curve: Curves.easeOutCubic,
      child: panel,
      builder: (_, far, child) => Transform.translate(offset: Offset(0, 48 * far), child: child),
    );
  }
}
