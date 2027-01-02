/// What the pages that are places of the map share: the sky, the calm sea and the sand, the page around a scene, and the
/// rows, cards and buttons that stand on each ground. Scenes are measured in units of which a phone is 390 wide.
library;

import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'controls.dart';
import 'frame.dart';
import 'inbox.dart';
import 'map.dart' show largeText;
import 'motion.dart';
import 'sections.dart';
import 'stumps.dart';
import 'theme.dart';
import 'widgets.dart' show EmptyList, Loading, LoadingScene, Nothing;

export 'map.dart' show largeText;
export 'theme.dart' show Shade;

/// Under the names of sections, on the sky and on sand.
BoxDecoration get nameGround => BoxDecoration(color: Shade.line, borderRadius: BorderRadius.all(Radius.circular(14)));

/// Running text on sand, and on the sea or a dark card. On the sky it is dark. On sand its strokes are a little thicker:
/// thinner ones are drawn paler than their colour.
TextStyle get sandText => TextStyle(fontSize: 14, height: 1.45, color: Shade.onSand, fontWeight: FontWeight.w500);
const seaText = TextStyle(fontSize: 14, height: 1.45, color: Shade.onSea);

// ---------- The two grounds ----------

/// The button beside the main one. On sand it only looks different while it cannot be used.
ButtonStyle get second => _button(Shade.dark2, Shade.cream, Shade.dark2.withValues(alpha: 0.6), Shade.onSea);
ButtonStyle get secondOnSand => _button(Shade.dark2, Shade.cream, Shade.ink.withValues(alpha: 0.16), Shade.onSand);

ButtonStyle _button(Color ground, Color ink, Color off, Color offInk) => FilledButton.styleFrom(
  backgroundColor: ground,
  foregroundColor: ink,
  disabledBackgroundColor: off,
  disabledForegroundColor: offInk,
  padding: const EdgeInsets.symmetric(horizontal: 14),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
  textStyle: theme.filledButtonTheme.style!.textStyle!.resolve({})!.copyWith(fontSize: 15),
).merge(theme.filledButtonTheme.style);

ThemeData _look(bool sand, Color ground, Color ink, Color soft, ButtonStyle main, Color menu) {
  final brightness = sand && !Shade.night ? Brightness.light : Brightness.dark;
  final on = main.backgroundColor!.resolve({})!, text = main.foregroundColor!.resolve({})!;
  final look = theme.copyWith(
    brightness: brightness,
    scaffoldBackgroundColor: ground,
    colorScheme: theme.colorScheme.copyWith(
      brightness: brightness,
      primary: on,
      onPrimary: text,
      surface: ground,
      onSurface: ink,
      onSurfaceVariant: soft,
      error: sand ? Shade.wrong : null,
      outlineVariant: Shade.line,
    ),
    textTheme: theme.textTheme.apply(bodyColor: ink, displayColor: ink),
    iconTheme: IconThemeData(color: ink),
    highlightColor: ink.withValues(alpha: 0.08),
    filledButtonTheme: FilledButtonThemeData(style: main),
    expansionTileTheme: ExpansionTileThemeData(textColor: ink, collapsedTextColor: ink),
    inputDecorationTheme: theme.inputDecorationTheme.copyWith(
      hintStyle: TextStyle(color: soft, fontWeight: FontWeight.w400),
    ),
    tabBarTheme: theme.tabBarTheme.copyWith(indicator: Pill(on, 11, const EdgeInsets.all(3)), labelColor: text, unselectedLabelColor: ink),
    extensions: [Around(second: sand ? secondOnSand : second, menu: menu, sand: sand)],
  );
  return dressed(look, on: on, onInk: text, ink: ink, menu: menu);
}

final _looks = <(bool, bool), ThemeData>{};
ThemeData get _sand => _looks[(Shade.night, true)] ??= _look(
  true,
  Shade.sand,
  Shade.ink,
  Shade.onSand,
  _button(Shade.pick, Shade.pickInk, Shade.ink.withValues(alpha: 0.16), Shade.onSand),
  Shade.field,
);
ThemeData get _sea => _looks[(Shade.night, false)] ??= _look(
  false,
  Shade.box,
  Shade.cream,
  Shade.onSea,
  _button(Shade.accent, Shade.dark, Shade.dark2.withValues(alpha: 0.6), Shade.onSea),
  Shade.dark2,
);

/// Dark words and buttons, for the sky and the sand.
class OnSand extends StatelessWidget {
  const OnSand({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => _Ground(_sand, child);
}

/// Cream words and golden buttons, for the sea and dark cards.
class OnSea extends StatelessWidget {
  const OnSea({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => _Ground(_sea, child);
}

class _Ground extends StatelessWidget {
  const _Ground(this.look, this.child);
  final ThemeData look;
  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: look,
    child: DefaultTextStyle.merge(
      style: TextStyle(color: look.colorScheme.onSurface),
      child: child,
    ),
  );
}

// ---------- The page ----------

/// A page whose scene runs on behind its bar. Its body gets the height of the bar as padding at the top, and that of the
/// [bar] at the bottom.
class ScenePage extends StatelessWidget {
  const ScenePage({
    super.key,
    required String this.title,
    this.about,
    this.sign,
    this.actions = const [InboxButton()],
    this.bar,
    this.foot = const _Sand(),
    this.evening,
    required Widget this.body,
  }) : parts = const {},
       signs = null,
       first = 0;

  /// With sections under their names. Without a [title] it is the name of the one shown.
  const ScenePage.parts(this.parts, {super.key, this.title, this.actions = const [InboxButton()], this.first = 0, this.signs})
    : about = null,
      sign = null,
      bar = null,
      foot = null,
      evening = null,
      body = null;

  final String? title, about;

  /// Before [about].
  final Widget? sign;
  final List<Widget> actions;

  /// How far the sky behind the bar is that of an evening, from 0 to 1: the words are cream there.
  final Animation<double>? evening;

  /// Floats over the foot of the page, like a [NightBar].
  final Widget? bar, body;

  /// The ground below the [bar], as in [Floating].
  final Widget? foot;
  final Map<String, Widget> parts;
  final int first;

  /// A drawing above the name of each of the [parts].
  final List<Widget>? signs;

  @override
  Widget build(BuildContext context) {
    final page = OnSand(
      child: Floating(
        bar: bar,
        foot: foot,
        top: _Bar(title, about, sign, actions, [...parts.keys], evening, signs),
        child: body ?? SideBySide([...parts.values]),
      ),
    );
    return body != null ? page : DefaultTabController(length: parts.length, initialIndex: first, child: page);
  }
}

class _Sand extends StatelessWidget {
  const _Sand();

  @override
  Widget build(BuildContext context) => ColoredBox(color: Shade.sand);
}

/// Something that floats over the foot of what scrolls behind it, which gets its height as padding at the bottom.
class Floating extends StatelessWidget {
  const Floating({super.key, required this.bar, this.foot, this.top, required this.child});
  final Widget? bar;

  /// Covers the page behind and below the [bar], so that nothing of it shows there.
  final Widget? foot;
  final PreferredSizeWidget? top;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBody: true,
    extendBodyBehindAppBar: true,
    backgroundColor: top == null ? Colors.transparent : null,
    appBar: top,
    body: child,
    bottomNavigationBar: bar == null
        ? null
        : Stack(
            children: [
              if (foot != null) Positioned.fill(child: foot!),
              SafeArea(top: false, minimum: const EdgeInsets.fromLTRB(12, 0, 12, 16), child: bar!),
            ],
          ),
  );
}

class _Bar extends StatelessWidget implements PreferredSizeWidget {
  const _Bar(this.title, this.about, this.sign, this.actions, this.names, this.evening, this.signs);
  final List<Widget>? signs;
  final String? title, about;
  final Widget? sign;
  final List<Widget> actions;
  final List<String> names;
  final Animation<double>? evening;

  static const _high = 64.0, _tabs = 56.0;

  @override
  Size get preferredSize => Size.fromHeight(_high + (names.isEmpty ? 0 : _tabs));

  @override
  Widget build(BuildContext context) {
    final frame = Frame.around(context), back = Frame.of(context) == null && Navigator.canPop(context);
    final top = MediaQuery.paddingOf(context).top;
    var actions = this.actions;
    if (back && frame != null) {
      // Three leave no room for the title, and the menu has the inbox too.
      if (actions.length > 1) actions = [...actions.where((a) => a is! InboxButton)];
      actions = [...actions, const MenuButton()];
    }
    final tabs = names.isEmpty ? null : DefaultTabController.of(context);
    frame?.named(context, () => [?title, if (tabs != null) names[tabs.index]].join(', '));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _high + top,
          child: Stack(
            children: [
              Top(
                '',
                clear: true,
                actions: [
                  for (final (i, action) in actions.indexed)
                    Padding(
                      padding: EdgeInsets.only(left: i == 0 ? 0 : 8),
                      child: action,
                    ),
                ],
              ),
              Positioned(
                left: frame != null || back ? 72 : 16,
                right: 16 + 56.0 * actions.length,
                top: top,
                height: _high,
                child: evening == null
                    ? _title(context, Shade.ink)
                    : AnimatedBuilder(
                        animation: evening!,
                        builder: (context, _) => _title(context, Color.lerp(Shade.ink, Shade.cream, evening!.value)!),
                      ),
              ),
              if (back)
                Positioned(
                  left: 12,
                  top: top + 8,
                  child: IconButton(
                    style: IconButton.styleFrom(backgroundColor: Shade.box, foregroundColor: Shade.cream, fixedSize: const Size.square(48)),
                    tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.chevron_left_rounded, size: 34),
                  ),
                ),
            ],
          ),
        ),
        if (names.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            // The bar adds two for its marker.
            child: NameBar(names, signs: signs, height: 46, ground: nameGround),
          ),
      ],
    );
  }

  Widget _title(BuildContext context, Color ink) {
    // Long text shrinks to fit, down to its [least] size; only then is the end cut.
    Widget line(String text, TextStyle style, double least) => LayoutBuilder(
      builder: (context, box) => FittedBox(
        fit: BoxFit.scaleDown,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: box.maxWidth * max(1, MediaQuery.textScalerOf(context).scale(style.fontSize!) / least)),
          child: Text(text, style: style),
        ),
      ),
    );
    Widget name(String text) => line(text, big(26, color: ink), 16);
    final tabs = title == null ? DefaultTabController.of(context) : null;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Semantics(
        header: true,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: tabs == null ? name(title!) : ListenableBuilder(listenable: tabs, builder: (_, _) => name(names[tabs.index])),
            ),
            if (about case final about?)
              Row(
                spacing: 7,
                children: [
                  ?sign,
                  Flexible(child: line(about, TextStyle(fontSize: 13, height: 1.3, color: ink), sign == null ? 13 : 11)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// How near the page that a tab controller shows is to the one at [place], from 0 to 1.
class Near extends Animatable<double> {
  const Near(this.place);
  final int place;

  @override
  double transform(double t) => (1 - (t - place).abs()).clamp(0, 1);
}

// ---------- Land and sea ----------

/// The sky down to its [horizon], in pixels, or to the foot of the page, and below that the calm sea. With [far] the hills
/// on the other side and the sun behind them stand on the horizon.
class Sky extends CustomPainter {
  const Sky(this.horizon, {this.far = false, this.sea = true});
  final double horizon;

  /// Without the [sea] the pale end of the sky goes on below the horizon.
  final bool far, sea;

  static final _hills = Path()
    ..moveTo(-4, 0)
    ..quadraticBezierTo(40, -20, 74, -12)
    ..quadraticBezierTo(108, -4, 150, -16)
    ..quadraticBezierTo(192, -28, 214, -6)
    ..quadraticBezierTo(236, 16, 268, -26)
    ..quadraticBezierTo(300, -68, 330, -12)
    ..quadraticBezierTo(360, 44, 394, -22)
    ..lineTo(394, 10)
    ..lineTo(-4, 10)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final sky = Shade.sky;
    final horizon = min(this.horizon, size.height);
    canvas.drawRect(
      Rect.fromLTRB(0, 0, size.width, horizon),
      Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, horizon), sky, const [0, 0.72, 1]),
    );
    if (far) {
      final wide = size.width / 390;
      canvas
        ..save()
        ..clipRect(Rect.fromLTRB(0, 0, size.width, horizon))
        ..translate(0, horizon)
        ..drawCircle(Offset(322 * wide, -12), 22, Paint()..color = Shade.sun)
        ..scale(wide, 1)
        ..drawPath(_hills, Paint()..color = Shade.hills)
        ..restore();
    }
    if (horizon >= size.height) return;
    if (!this.sea) {
      canvas.drawRect(Rect.fromLTRB(0, horizon, size.width, size.height), Paint()..color = sky.last);
      return;
    }
    final sea = Shade.seas;
    canvas.drawRect(
      Rect.fromLTRB(0, horizon, size.width, size.height),
      Paint()..shader = ui.Gradient.linear(Offset(0, horizon), Offset(0, size.height), sea, const [0, 0.35, 1]),
    );
  }

  @override
  bool shouldRepaint(Sky old) => old.horizon != horizon || old.far != far || old.sea != sea;
}

/// The far shore in a strip above the sand: the sun, the hills, and at its foot a little sea.
class FarShore extends CustomPainter {
  const FarShore(this.sun, this.radius);

  /// The middle of the sun, in units across and pixels down.
  final Offset sun;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final wide = size.width / 390, horizon = size.height - 20;
    canvas
      ..drawCircle(Offset(sun.dx * wide, sun.dy), radius, Paint()..color = Shade.sun)
      ..save()
      ..clipRect(Rect.fromLTRB(0, 0, size.width, horizon))
      ..translate(0, horizon)
      ..scale(wide, 1)
      ..drawPath(Sky._hills, Paint()..color = Shade.hills)
      ..restore()
      ..drawRect(Rect.fromLTRB(0, horizon, size.width, size.height + 4), Paint()..color = Shade.seas.first);
  }

  @override
  bool shouldRepaint(FarShore old) => old.sun != sun || old.radius != radius;
}

/// The colours of an evening sky, from behind the bar down to the horizon.
const evening = [Color(0xff573049), Color(0xff8a3d52), Color(0xffd9693f), Color(0xfff9c77e)];

/// One colour, which begins [over] pixels above its box, so that no line shows where what lies above it ends.
class _Plain extends CustomPainter {
  const _Plain(this.color, {this.over = 0});
  final Color color;
  final double over;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(Rect.fromLTRB(0, -over, size.width, size.height), Paint()..color = color);

  @override
  bool shouldRepaint(_Plain old) => old.color != color;
}

/// Nothing but sky behind [child].
class OpenSky extends StatelessWidget {
  const OpenSky({super.key, this.high = double.infinity, required this.child});

  /// How far below the bar it is at its palest.
  final double high;
  final Widget child;

  @override
  Widget build(BuildContext context) => _Behind((bar) => Sky(bar + high, sea: false), child: child);
}

/// The sea up to the horizon just below the bar. [child] fills the water, and what scrolls in it goes over the horizon.
class OpenSea extends StatelessWidget {
  const OpenSea({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => _Behind((bar) => Sky(bar + 24, far: true), below: 24, child: OnSea(child: child));
}

/// Paints the whole page and keeps [child] below its bar.
class _Behind extends StatelessWidget {
  const _Behind(this.sky, {this.below = 0, required this.child});
  final CustomPainter Function(double bar) sky;
  final double below;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bar = MediaQuery.paddingOf(context).top;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(child: CustomPaint(painter: sky(bar))),
        Padding(
          padding: EdgeInsets.only(top: bar + below),
          child: MediaQuery.removePadding(context: context, removeTop: true, child: child),
        ),
      ],
    );
  }
}

/// A page that scrolls from the sky down to the shore: a [scene] under the open sky, cards on the [sea] at its foot, and
/// the rest on the [sand], which goes on to the end of the page.
class Coast extends StatelessWidget {
  const Coast(
    this.name, {
    super.key,
    required this.refresh,
    required this.scene,
    this.afloat = false,
    this.late = false,
    this.high = double.infinity,
    this.sea = const [],
    this.sand = const [],
    this.rest = const [],
  });

  /// Keeps the place it was scrolled to.
  final String name;

  /// Without it the page cannot be pulled down.
  final Future<void> Function()? refresh;

  /// Is told how much of the page is in sight, below the bar and above what floats at the foot.
  final Widget Function(BuildContext context, Size room) scene;

  /// The [scene] lies on the [OpenSea] instead of under the sky.
  final bool afloat;

  /// The [scene] brings its own [evening] sky, which begins behind the bar.
  final bool late;

  /// Where the sky is at its palest: at the horizon of the [scene].
  final double high;
  final List<Widget> sea, sand;

  /// Goes on after the [sand] of a long page, and is built as it comes into view. A [Nothing] or a [Loading] at the end takes
  /// the room that is left.
  final List<Widget> rest;

  @override
  Widget build(BuildContext context) {
    final nothing = switch (this.rest.isEmpty ? this.sand.lastOrNull : this.rest.last) {
      final Widget last when last is Nothing || last is Loading => last,
      _ => null,
    };
    final sand = nothing != null && this.rest.isEmpty ? this.sand.sublist(0, this.sand.length - 1) : this.sand;
    final rest = nothing != null && this.rest.isNotEmpty ? this.rest.sublist(0, this.rest.length - 1) : this.rest;
    final view = LayoutBuilder(
      builder: (context, box) {
        final foot = MediaQuery.paddingOf(context).bottom;
        final scroll = CustomScrollView(
          key: PageStorageKey(name),
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  scene(context, Size(box.maxWidth, box.maxHeight - foot)),
                  if (sea.isNotEmpty)
                    Shore(
                      color: Shade.sea,
                      line: 2.6,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(12, 12, 12, this.sand.isEmpty ? 12 + foot : 28),
                        child: OnSea(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: sea),
                        ),
                      ),
                    ),
                  if (this.sand.isNotEmpty)
                    OnSand(
                      child: Shore(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(16, 8, 16, rest.isEmpty && nothing == null ? 24 + foot : 0),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: sand),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (rest.isNotEmpty)
              DecoratedSliver(
                decoration: BoxDecoration(color: Shade.sand),
                sliver: SliverPadding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, nothing == null ? 24 + foot : 0),
                  sliver: SliverList.builder(
                    itemCount: rest.length,
                    itemBuilder: (_, i) => OnSand(child: rest[i]),
                  ),
                ),
              ),
            if (this.sand.isNotEmpty || sea.isNotEmpty || nothing != null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: CustomPaint(
                  painter: _Plain(this.sand.isEmpty && nothing == null ? Shade.sea : Shade.sand, over: 1),
                  child: nothing == null
                      ? null
                      : Padding(
                          padding: EdgeInsets.fromLTRB(16, nothing is Loading ? 0 : 12, 16, 16 + foot),
                          child: OnSand(child: nothing),
                        ),
                ),
              ),
          ],
        );
        return refresh == null ? scroll : Pull(refresh!, child: scroll);
      },
    );
    if (late) return _Behind((_) => _Plain(evening.first), child: view);
    return afloat ? OpenSea(child: view) : OpenSky(high: high, child: view);
  }
}

/// Sand that stays where it is below a strip of sky, for what scrolls by itself. What floats at the foot covers its end.
class Beach extends StatelessWidget {
  const Beach({super.key, this.refresh, this.color, this.above, this.afloat = false, required this.child});

  /// Without it the page cannot be pulled down.
  final Future<void> Function()? refresh;
  final Color? color;

  /// Stands in the sky.
  final Widget? above;

  /// Below the [OpenSea] instead of the sky.
  final bool afloat;

  /// A [Loading] with a scene gets the room for it above the sand, so that the sand stays where it is when the scene comes.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final body = Padding(padding: const EdgeInsets.only(top: 6), child: child);
    final ground = Shore(
      color: color,
      child: color == null ? OnSand(child: body) : OnSea(child: body),
    );
    final (high, drawn) = switch (child) {
      Loading(:final scene, :final drawn) when scene > 0 => (scene, drawn),
      _ => (18.0, null),
    };
    final page = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?above,
        SizedBox(
          height: high,
          child: high < LoadingScene.least ? null : LoadingScene(high, drawn: drawn, afloat: afloat),
        ),
        Expanded(child: refresh == null ? ground : Pull(refresh!, child: ground)),
      ],
    );
    return afloat ? OpenSea(child: page) : OpenSky(high: high > 18 ? high - 20 : double.infinity, child: page);
  }
}

/// A [Beach] with [rows] that are built as they come into view. A [Nothing] at their end takes the room that is left.
class SandList extends StatelessWidget {
  const SandList(this.name, this.rows, {super.key, this.refresh, this.gap = 0});

  /// Keeps the place it was scrolled to.
  final Object name;
  final List<Widget> rows;
  final Future<void> Function()? refresh;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final padding = EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom);
    return Beach(
      refresh: refresh,
      child: switch (rows.lastOrNull) {
        final Nothing nothing => EmptyList(nothing, rows: rows.sublist(0, rows.length - 1), padding: padding, gap: gap),
        _ => ListView.separated(
          key: PageStorageKey(name),
          padding: padding,
          itemCount: rows.length,
          itemBuilder: (_, i) => rows[i],
          separatorBuilder: (_, _) => SizedBox(height: gap),
        ),
      },
    );
  }
}

/// Something to fill in or to decide: the [foot] with its button stays in sight below what scrolls, and above the keyboard.
class Footed extends StatelessWidget {
  const Footed({super.key, required this.foot, required this.child});
  final Widget foot, child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: MediaQuery.removePadding(context: context, removeBottom: true, child: child),
      ),
      // At the place of a bar that floats.
      ColoredBox(
        color: Shade.sand,
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, 0, 12, max(16, MediaQuery.paddingOf(context).bottom)),
          child: Night(floats: true, padding: const EdgeInsets.all(12), child: foot),
        ),
      ),
    ],
  );
}

/// The scene of a short page on a [Coast]: the far shore, [high] pixels of it, with [child] in front. It gives its room to
/// the lines to fill in when the keyboard leaves little.
Widget Function(BuildContext context, Size room) bay(double high, Widget child, {Offset sun = const Offset(300, 34)}) =>
    (_, room) => room.height < high + 210
    ? const SizedBox(height: 18)
    : SizedBox(
        height: high,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: FarShore(sun, 24),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: child),
          ),
        ),
      );

/// The stumps with the ball beside them, to be seen on [ground], or with [down] just bowled by it as in the mark.
class Wicket extends CustomPainter {
  const Wicket(this.ground, {this.down = false, this.sky = false});
  final Color ground;
  final bool down, sky;

  /// The box of that height in whose middle it stands.
  Size box(double high) => Size(high * (down ? 1.24 : 0.86), high);

  @override
  void paint(Canvas canvas, Size size) {
    if (down) return drawBroken(canvas..scale(size.width / 64), ground, sky: sky);
    canvas
      ..translate(-size.height * 0.65, -size.height * 0.45)
      ..scale(size.height / 40);
    drawBowled(canvas, ground: ground, ball: const Offset(56, 49));
  }

  @override
  bool shouldRepaint(Wicket old) => old.ground != ground || old.down != down || old.sky != sky;
}

/// A [Wicket] in the sand of a [bay].
class Guard extends StatelessWidget {
  const Guard({super.key, this.down = false});
  final bool down;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomLeft,
    child: CustomPaint(
      size: down ? const Size(128, 104) : const Size(112, 84),
      painter: Wicket(Shade.night ? Shade.sand : Shade.gold, down: down, sky: true),
    ),
  );
}

/// Sand for a part of a page that has names or a score between it and the sky: what lies behind the page shows above the
/// shoreline.
class Strand extends StatelessWidget {
  const Strand({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => OnSand(
    child: Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Shore(
        child: Padding(padding: const EdgeInsets.only(top: 6), child: child),
      ),
    ),
  );
}

/// Ground whose upper edge is a shoreline, a few pixels over what lies above it.
class Shore extends StatelessWidget {
  const Shore({super.key, this.color, this.line = 4, required this.child});
  final Color? color;
  final double line;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _Shoreline(color ?? Shade.sand, line), child: child);
}

class _Shoreline extends CustomPainter {
  const _Shoreline(this.color, this.line);
  final Color color;
  final double line;

  @override
  void paint(Canvas canvas, Size size) {
    final wide = size.width + 8;
    Path edge() => Path()
      ..moveTo(-4, 0)
      ..relativeQuadraticBezierTo(wide / 4, -14, wide / 2, -2)
      ..relativeQuadraticBezierTo(wide / 4, 12, wide / 2, -4);
    canvas
      // Lower than its box, so that no line shows where the next ground begins.
      ..drawPath(
        edge()
          ..lineTo(wide, size.height + 1)
          ..lineTo(-4, size.height + 1)
          ..close(),
        Paint()..color = color,
      )
      ..drawPath(
        edge(),
        Paint()
          ..color = Shade.foam
          ..style = PaintingStyle.stroke
          ..strokeWidth = line,
      );
  }

  @override
  bool shouldRepaint(_Shoreline old) => old.color != color || old.line != line;
}

/// A small island of sand in the sea, as wide as its box, for something that stands on it.
class SandIsle extends CustomPainter {
  const SandIsle();

  /// How high it is for its width.
  static const ratio = 74 / 150;

  static Path _shape(List<double> p) {
    final path = Path()..moveTo(p[0], p[1]);
    for (var i = 2; i < p.length; i += 4) {
      path.quadraticBezierTo(p[i], p[i + 1], p[i + 2], p[i + 3]);
    }
    return path..close();
  }

  static final _edge = _shape(const [
    -74,
    4,
    -78,
    -16,
    -48,
    -22,
    -8,
    -34,
    36,
    -26,
    76,
    -18,
    74,
    2,
    72,
    22,
    30,
    26,
    -14,
    34,
    -50,
    24,
    -72,
    18,
    -74,
    4,
  ]);
  static final _top = _shape(const [
    -66,
    3,
    -68,
    -13,
    -44,
    -18,
    -8,
    -29,
    33,
    -21,
    68,
    -14,
    66,
    2,
    64,
    17,
    28,
    20,
    -14,
    28,
    -47,
    19,
    -64,
    14,
    -66,
    3,
  ]);

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..scale(size.width / 150)
    ..translate(75, 32)
    ..drawPath(_edge.shift(const Offset(0, 9)), Paint()..color = const Color(0x8c0b3148))
    ..drawPath(_edge, Paint()..color = const Color(0xfff6dfa6))
    ..drawPath(_top, Paint()..color = const Color(0xffe8a83a));

  @override
  bool shouldRepaint(SandIsle old) => false;
}

/// Points along [path] for [Dots], without the first [from] and the last [to] units of it.
List<Offset> dotsOn(Path path, {double gap = 10, double from = 0, double to = 0}) => [
  for (final part in path.computeMetrics())
    for (var at = from; at <= part.length - to; at += gap) part.getTangentForOffset(at)!.position,
];

/// A dotted way. With [grown] only so much of it is there yet.
class Dots extends CustomPainter {
  const Dots(this.points, this.scale, {this.size = 3, this.color = Shade.gold, this.grown}) : super(repaint: grown);
  final List<Offset> points;
  final double scale, size;
  final Color color;
  final Animation<double>? grown;

  @override
  void paint(Canvas canvas, Size box) {
    final far = grown?.value ?? 1;
    canvas
      ..scale(scale)
      ..drawPoints(
        ui.PointMode.points,
        far == 1 ? points : points.sublist(0, (points.length * far).round().clamp(0, points.length)),
        Paint()
          ..color = color
          ..strokeWidth = size
          ..strokeCap = StrokeCap.round,
      );
  }

  @override
  bool shouldRepaint(Dots old) =>
      old.points != points || old.scale != scale || old.size != size || old.color != color || old.grown != grown;
}

/// Goes from 0 to 1 the first time that something called [name] is seen, once its [picture] is there, and is 1 from then on.
class Once extends StatefulWidget {
  const Once(
    this.name, {
    super.key,
    this.duration = const Duration(milliseconds: 1100),
    this.curve = Curves.easeInOutSine,
    this.picture,
    this.onStart,
    required this.builder,
  });
  final String name;
  final Duration duration;
  final Curve curve;
  final String? picture;
  final VoidCallback? onStart;
  final Widget Function(BuildContext context, Animation<double> at) builder;

  static final _seen = <String>{};

  @override
  State<Once> createState() => _OnceState();
}

class _OnceState extends State<Once> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(vsync: this, value: 1);
  late final _at = CurvedAnimation(parent: _time, curve: widget.curve);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(Once old) {
    super.didUpdateWidget(old);
    if (old.name != widget.name) _begin();
  }

  void _begin() {
    if (!Once._seen.add(widget.name) || Motion.still) return;
    _time.value = 0;
    final picture = widget.picture;
    (picture == null ? Future.value() : precacheImage(AssetImage(picture), context)).then((_) {
      if (!mounted) return;
      widget.onStart?.call();
      _time.animateTo(1, duration: widget.duration).ignore();
    }).ignore();
  }

  @override
  void dispose() {
    _at.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _at);
}

// ---------- On the sand ----------

/// The name of a group of rows.
class SandHead extends StatelessWidget {
  const SandHead(this.title, {super.key, this.aside});
  final String title;
  final Widget? aside;

  @override
  Widget build(BuildContext context) {
    final name = Semantics(
      header: true,
      child: Text(title, style: big(23, color: Shade.ink)),
    );
    final side = aside == null ? null : DefaultTextStyle.merge(style: sandText, child: aside!);
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: largeText(context)
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [name, ?side])
          : Row(
              spacing: 12,
              children: [
                Expanded(child: name),
                ?side,
              ],
            ),
    );
  }
}

/// A row with a thin line below it. Your [own] is dark, and [lead] and [end] take the colour of the words.
class SandRow extends StatelessWidget {
  const SandRow(
    this.title, {
    super.key,
    this.about,
    this.more,
    this.lead,
    this.end,
    this.onTap,
    this.arrow = true,
    this.own = false,
    this.last = false,
  });
  final String title;
  final String? about;

  /// Under [about].
  final Widget? more;
  final Widget? lead, end;
  final VoidCallback? onTap;

  /// Shows that [onTap] leads somewhere. Without it the numbers at the [end] keep their columns.
  final bool arrow, own, last;

  @override
  Widget build(BuildContext context) {
    final ink = own ? Shade.cream : Shade.ink, soft = own ? Shade.onSea : Shade.onSand;
    return SandLine(
      onTap: onTap,
      own: own,
      last: last,
      child: Row(
        spacing: 12,
        children: [
          ?lead,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: bold.copyWith(fontSize: 16, color: ink)),
                if (about != null) Text(about!, style: sandText.copyWith(color: soft)),
                ?more,
              ],
            ),
          ),
          ?end,
          if (onTap != null && arrow) Icon(Icons.chevron_right, color: soft),
        ],
      ),
    );
  }
}

// ---------- Rows with figures ----------

/// The names of columns of figures, and how wide they are.
typedef Columns = List<(String, double)>;

/// From here on the words are so large that figures have a line of their own.
bool _figuresBelow(BuildContext context) => MediaQuery.textScalerOf(context).scale(10) > 12;

/// Names and figures have the same line, so where there are too many of them they get smaller alike.
Widget _atRight(Widget cells) => FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: cells);

/// How large figures and their names get at most.
TextScaler _cellScaler(BuildContext context) => MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35);

double _wideOf(BuildContext context, Columns columns) => columns.fold(0.0, (n, c) => n + c.$2) * _cellScaler(context).scale(1);

/// Figures in their [columns], right-aligned. An empty one leaves its place free.
class Cells extends StatelessWidget {
  const Cells(this.cells, this.columns, this.style, {super.key, this.spoken = true});

  /// The names themselves, to stand over the figures. A screen reader hears each with its figure instead.
  Cells.names(this.columns, {super.key, Color? color})
    : cells = [for (final (name, _) in columns) name],
      style = ((_) => sandText.copyWith(fontSize: 13, color: color ?? Shade.onSand)),
      spoken = false;

  final List<String> cells;
  final Columns columns;
  final TextStyle Function(int column) style;
  final bool spoken;

  @override
  Widget build(BuildContext context) {
    final scaler = _cellScaler(context);
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, text) in [for (final c in cells) c.startsWith('-') ? '−${c.substring(1)}' : c].indexed)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: SizedBox(
              width: (columns[i].$2 - 6) * scaler.scale(1),
              child: text.isEmpty
                  ? null
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(text, textScaler: scaler, semanticsLabel: '${columns[i].$1} $text', style: style(i)),
                    ),
            ),
          ),
      ],
    );
    return spoken ? row : ExcludeSemantics(child: row);
  }
}

/// A list with figures: its name and the names of its columns on the sand, and its [rows] in a light card below. This, or
/// [PinnedLists] for many rows, is every such list of the app.
class FigureTable extends StatelessWidget {
  const FigureTable(this.title, this.columns, this.rows, {super.key, this.count, this.after = 0, this.size = 23, this.above = 20});
  final String title;
  final Columns columns;
  final List<Widget> rows;
  final int? count;
  final double after, size, above;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FigureHead(title, columns, count: count, after: after, size: size, above: above),
      RowCard(rows),
    ],
  );
}

/// The card of such a list. Its last row has no line.
class RowCard extends StatelessWidget {
  const RowCard(this.rows, {super.key});
  final List<Widget> rows;

  static const inside = EdgeInsets.symmetric(horizontal: SandCard.margin, vertical: 4);

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: SandCard.ground,
    child: Padding(
      padding: inside,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, row) in rows.indexed) LastRow(i == rows.length - 1, key: row.key is LocalKey ? row.key : null, child: row),
        ],
      ),
    ),
  );
}

/// Tells a row whether it is the last one in its card.
class LastRow extends InheritedWidget {
  const LastRow(this.last, {super.key, required super.child});
  final bool last;

  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<LastRow>()?.last ?? false;

  @override
  bool updateShouldNotify(LastRow old) => last != old.last;
}

/// The name of a list with figures, how many rows it has, and the names of its columns. [after] is the room of the buttons at the
/// end of its rows, and [inset] the margin of the card they stand in.
class FigureHead extends StatelessWidget {
  const FigureHead(
    this.title,
    this.columns, {
    super.key,
    this.count,
    this.after = 0,
    this.size = 23,
    this.above = 20,
    this.inset = SandCard.margin,
  });
  final String title;
  final Columns columns;
  final int? count;
  final double after, size, above, inset;

  @override
  Widget build(BuildContext context) {
    final after = this.after + inset;
    final names = Padding(
      padding: EdgeInsets.only(right: after),
      child: Cells.names(columns),
    );
    final name = Semantics(
      header: true,
      child: Text.rich(
        TextSpan(
          text: title,
          children: [if (count != null) TextSpan(text: '  $count', style: sandText.copyWith(fontSize: 15))],
        ),
        style: big(size, color: Shade.ink),
      ),
    );
    final below = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [name, _atRight(names)]);
    // About as wide as the title is in this font.
    final wide = MediaQuery.textScalerOf(context).scale(title.length * size * 0.58) + _wideOf(context, columns) + after;
    return Padding(
      padding: EdgeInsets.only(top: above, bottom: 4),
      child: title.isEmpty
          ? _atRight(names)
          : _figuresBelow(context)
          ? below
          : LayoutBuilder(
              builder: (_, box) => wide > box.maxWidth
                  ? below
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(child: name),
                        names,
                      ],
                    ),
            ),
    );
  }
}

/// A row of such a list. The name has the whole line, and the figures stand below it beside [about], or in the same line when
/// there is nothing to say about it. Every row of a list has the same buttons [after] what can be tapped, or room for them.
class FigureRow extends StatelessWidget {
  const FigureRow(
    this.title,
    this.columns,
    this.cells, {
    super.key,
    this.main,
    this.lead,
    this.mark,
    this.beside,
    this.tags = const [],
    this.about,
    this.aboutLabel,
    this.lines = 1,
    this.more,
    this.strip,
    this.after = const [],
    this.onTap,
    this.own = false,
    this.last = false,
  });
  final String title;
  final Columns columns;
  final List<String> cells;

  /// The column that counts most, or null when all count the same.
  final int? main;

  /// Stands before the words. [mark] is right behind the name, [beside] at the end of its line, and [more] under all of it.
  final Widget? lead, mark, beside, more;

  /// Below the whole row, [after] too.
  final Widget? strip;

  /// Before [about].
  final List<Widget> tags;
  final String? about, aboutLabel;
  final int lines;
  final List<Widget> after;
  final VoidCallback? onTap;
  final bool own, last;

  /// What most names need, the few words under them, a name in one line with its figures, and what stands before all of it.
  static const _nameRoom = 128.0, _aboutRoom = 96.0, _shortest = 72.0, _leadRoom = 52.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final room = box.maxWidth - after.length * 48 - (lead == null ? 0 : _leadRoom) - _wideOf(context, columns);
      // With too many figures for the words beside them, they have a line of their own. All rows of a list do the same.
      final needed = about == '' && tags.isEmpty
          ? 0
          : about == null && tags.isEmpty
          ? _shortest
          : _aboutRoom;
      return _row(context, _figuresBelow(context) || room < needed);
    },
  );

  Widget _row(BuildContext context, bool under) {
    final last = this.last || LastRow.of(context);
    final ink = own ? Shade.cream : Shade.ink, soft = own ? Shade.onSea : Shade.onSand;
    final below = _figuresBelow(context), alone = about == null && tags.isEmpty;
    // Larger than this a long word breaks in the middle.
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.75);
    final figures = Cells(
      cells,
      columns,
      (i) => main == null || i == main
          ? big(20, color: ink)
          : TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: soft, fontFeatures: const [FontFeature.tabularFigures()]),
    );
    Widget name({bool figured = false}) => Row(
      spacing: 8,
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              text: title,
              children: [
                if (mark != null && !below) ...[
                  const TextSpan(text: ' '),
                  WidgetSpan(alignment: PlaceholderAlignment.middle, child: mark!),
                ],
              ],
            ),
            semanticsLabel: below && about == '' && aboutLabel != null ? '$title, $aboutLabel' : null,
            textScaler: scaler,
            style: bold.copyWith(fontSize: 16, color: ink),
          ),
        ),
        if (!below) ?beside,
        if (figured) figures,
      ],
    );
    Widget said({bool figured = false}) => Row(
      spacing: figured && tags.isEmpty && about == '' ? 0 : 6,
      children: [
        if (tags.isNotEmpty)
          Flexible(
            flex: about == null || about!.isEmpty ? 1 : 0,
            fit: FlexFit.tight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(spacing: 4, children: tags),
            ),
          ),
        if (tags.isEmpty || (about?.isNotEmpty ?? false))
          Expanded(
            child: Text(
              about ?? '',
              semanticsLabel: aboutLabel,
              style: sandText.copyWith(fontSize: 13, height: 1.25, color: soft),
            ),
          ),
        if (figured) figures,
      ],
    );
    Widget words(List<Widget> lines) =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, spacing: 1, children: [...lines, ?more]);
    final whole = Row(
      spacing: 12,
      children: [
        ?lead,
        Expanded(
          child: below
              ? words([
                  name(),
                  if (!alone || mark != null || beside != null)
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (about?.isEmpty ?? true) ?mark,
                        ?beside,
                        ...tags,
                        if (about?.isNotEmpty ?? false)
                          Text.rich(
                            TextSpan(
                              children: [
                                if (mark != null) ...[
                                  WidgetSpan(alignment: PlaceholderAlignment.middle, child: mark!),
                                  const TextSpan(text: ' '),
                                ],
                                TextSpan(text: about),
                              ],
                            ),
                            semanticsLabel: aboutLabel,
                            textScaler: scaler,
                            style: sandText.copyWith(fontSize: 13, height: 1.25, color: soft),
                          ),
                      ],
                    ),
                ])
              : LayoutBuilder(
                  builder: (_, box) {
                    final room = box.maxWidth - _wideOf(context, columns);
                    // Many figures would leave no room for a name.
                    if (under) return words([name(), if (tags.isNotEmpty || (about?.isNotEmpty ?? false)) said()]);
                    if (room < _nameRoom) return words([name(figured: alone), if (!alone) said(figured: true)]);
                    return Row(
                      children: [
                        Expanded(child: words([name(), if (!alone) said()])),
                        figures,
                      ],
                    );
                  },
                ),
        ),
      ],
    );
    final row = SandLine(
      onTap: onTap,
      own: own,
      last: true,
      child: under
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [whole, _atRight(figures)])
          : whole,
    );
    return CustomPaint(
      foregroundPainter: own || last ? null : const SandRule(),
      child: strip == null
          ? _beside(row)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                _beside(row),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap,
                  child: Padding(padding: const EdgeInsets.only(bottom: 12), child: strip),
                ),
              ],
            ),
    );
  }

  Widget _beside(Widget row) => after.isEmpty
      ? row
      : Row(
          children: [
            Expanded(child: row),
            ...after,
          ],
        );
}

/// Lists under each other, each in its card, with a head that stays at the top while the rows pass below it.
class PinnedLists extends StatelessWidget {
  const PinnedLists(this.lists, {super.key, this.above, this.bottom = 24});
  final List<(Widget head, int count, Widget Function(int i) row)> lists;
  final Widget? above;
  final double bottom;

  static const _side = EdgeInsets.symmetric(horizontal: 16);

  @override
  Widget build(BuildContext context) => CustomScrollView(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    slivers: [
      if (above != null)
        SliverPadding(
          padding: _side,
          sliver: SliverToBoxAdapter(child: above),
        ),
      for (final (head, count, row) in lists)
        SliverMainAxisGroup(
          slivers: [
            PinnedHeaderSliver(
              child: ColoredBox(
                color: Shade.sand,
                child: Padding(padding: _side, child: head),
              ),
            ),
            if (count > 0)
              SliverPadding(
                padding: _side,
                sliver: DecoratedSliver(
                  decoration: SandCard.ground,
                  sliver: SliverPadding(
                    padding: RowCard.inside,
                    sliver: SliverList.builder(
                      itemCount: count,
                      itemBuilder: (_, i) => LastRow(i == count - 1, child: row(i)),
                    ),
                  ),
                ),
              ),
          ],
        ),
      SliverToBoxAdapter(child: SizedBox(height: bottom)),
    ],
  );
}

/// A row that turns something on and off.
class SandSwitch extends StatelessWidget {
  const SandSwitch(this.title, this.on, this.change, {super.key, this.about, this.last = false});
  final String title;
  final String? about;
  final bool on, last;

  /// Without it the row is grey and only shows how it stands.
  final void Function(bool on)? change;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    onTap: change == null ? null : () => change!(!on),
    child: Opacity(
      opacity: change == null ? 0.45 : 1,
      child: SandRow(
        title,
        about: about,
        end: Switch(value: on, onChanged: change),
        last: last,
      ),
    ),
  );
}

/// The dark round ground of a small picture on the sand, golden for something that was [won].
class Disc extends StatelessWidget {
  const Disc(this.child, {super.key, this.won = false});
  final Widget child;
  final bool won;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: won ? Shade.gold : Shade.box, shape: BoxShape.circle),
    child: SizedBox.square(
      dimension: 36,
      child: Center(
        child: IconTheme.merge(
          data: IconThemeData(size: 22, color: won ? Shade.dark : Shade.cream),
          child: child,
        ),
      ),
    ),
  );
}

/// A row that opens what there is to say about its [title].
class SandMore extends StatefulWidget {
  const SandMore(
    this.title,
    this.children, {
    super.key,
    this.about,
    this.name,
    this.lead,
    this.end,
    this.last = false,
    this.controller,
    this.onExpansionChanged,
  });
  final String title;
  final String? about;

  /// Tells it from others with the same [title].
  final Object? name;
  final List<Widget> children;
  final Widget? lead;

  /// Beside the arrow, and used without opening the row.
  final Widget? end;
  final bool last;
  final ExpansibleController? controller;
  final ValueChanged<bool>? onExpansionChanged;

  @override
  State<SandMore> createState() => _SandMoreState();
}

class _SandMoreState extends State<SandMore> {
  final _ownFold = ExpansibleController();
  ExpansibleController get _fold => widget.controller ?? _ownFold;

  @override
  void dispose() {
    _ownFold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: widget.last ? null : const SandRule(),
    child: Material(
      type: MaterialType.transparency,
      child: ExpansionTile(
        key: PageStorageKey('more ${widget.name ?? widget.title}'),
        controller: _fold,
        onExpansionChanged: widget.onExpansionChanged,
        shape: const Border(),
        minTileHeight: 48,
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        leading: widget.lead,
        title: Text(widget.title, style: bold.copyWith(fontSize: 16)),
        subtitle: widget.about == null
            ? null
            : Text(widget.about!, style: sandText.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            ListenableBuilder(listenable: _fold, builder: (_, _) => Arrow(_fold.isExpanded)),
            ?widget.end,
          ],
        ),
        children: widget.children,
      ),
    ),
  );
}

/// A light card on the sand for rows that belong together, with a [picture] over its whole width.
class SandCard extends StatelessWidget {
  const SandCard(this.rows, {super.key, this.picture});
  final Widget? picture;
  final List<Widget> rows;

  /// Between the side of any card and its rows, those of [RowCard] too. With more, names in the scorecard break at 360 wide.
  static const margin = 12.0;
  static const _corner = Radius.circular(18);
  static BoxDecoration get ground => BoxDecoration(
    color: Shade.card,
    border: Border.fromBorderSide(BorderSide(color: Shade.line)),
    borderRadius: BorderRadius.all(_corner),
  );

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ground,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (picture != null)
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: _corner),
            child: picture,
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: margin, vertical: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
        ),
      ],
    ),
  );
}

/// A part of a page: its name on the sand, with what there is to say [aside] of it, and its [rows] in a light card below.
class SandPart extends StatelessWidget {
  const SandPart(this.title, this.rows, {super.key, this.aside});
  final String title;
  final List<Widget> rows;
  final Widget? aside;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SandHead(title, aside: aside),
      SandCard(rows),
    ],
  );
}

/// The ground of a [SandRow], for a row that is laid out in another way.
class SandLine extends StatelessWidget {
  const SandLine({super.key, this.onTap, this.own = false, this.fresh = false, this.last = false, required this.child});
  final VoidCallback? onTap;

  /// [fresh] is what has not been seen before, on a light gold ground.
  final bool own, fresh, last;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ink = own ? Shade.cream : Shade.ink;
    final row = CustomPaint(
      painter: own
          ? const _Own()
          : fresh
          ? _Own(Shade.fresh, 2)
          : null,
      foregroundPainter: own || fresh || last ? null : const SandRule(),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: IconTheme.merge(
            data: IconThemeData(color: ink),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: ink),
              child: Align(alignment: Alignment.centerLeft, heightFactor: 1, child: child),
            ),
          ),
        ),
      ),
    );
    if (onTap == null) return MergeSemantics(child: row);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Give(GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: row)),
      ),
    );
  }
}

/// The thin line at the foot of a row.
class SandRule extends CustomPainter {
  const SandRule();

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawRect(Rect.fromLTRB(0, size.height - 1.5, size.width, size.height), Paint()..color = Shade.line);

  @override
  bool shouldRepaint(SandRule old) => false;
}

/// The ground of your own row. It reaches over the margin of the page, so that the words stay in line with the other rows.
class _Own extends CustomPainter {
  const _Own([this._color, this.gap = 0]);
  final Color? _color;
  Color get color => _color ?? Shade.box;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawRRect(RRect.fromLTRBR(-8, gap, size.width + 8, size.height - gap, const Radius.circular(12)), Paint()..color = color);

  @override
  bool shouldRepaint(_Own old) => old.color != color || old.gap != gap;
}

// ---------- Dark cards ----------

/// A card on the sea.
class Night extends StatelessWidget {
  const Night({super.key, this.floats = false, this.padding = const EdgeInsets.all(14), required this.child});
  final bool floats;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => OnSea(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Shade.box,
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        boxShadow: floats ? const [BoxShadow(color: Color(0x66000000), offset: Offset(0, 6), blurRadius: 16)] : null,
      ),
      child: Padding(padding: padding, child: child),
    ),
  );
}

/// The bar at the foot of a page: how something stands, and the [button] that leads there. Without [onTap] it only tells.
class NightBar extends StatelessWidget {
  const NightBar(this.title, this.about, {super.key, this.button, this.onTap});
  final String title, about;
  final String? button;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(title, style: big(20, color: Shade.cream)),
        Text(about, style: seaText),
      ],
    );
    final go = button == null
        ? null
        : Give(
            FilledButton(
              onPressed: onTap,
              child: Text(button!, textAlign: TextAlign.center),
            ),
            on: onTap != null,
          );
    return Night(
      floats: true,
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: largeText(context)
          ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [words, ?go])
          : ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                spacing: 12,
                children: [
                  Expanded(child: words),
                  ?go,
                ],
              ),
            ),
    );
  }
}

/// Buttons side by side, or below each other when the words are large or [under]. [wide] says how much of the row each gets.
class Abreast extends StatelessWidget {
  const Abreast(this.buttons, {super.key, this.wide = const [1, 1, 1], this.under = false});
  final List<Widget> buttons;
  final List<int> wide;
  final bool under;

  @override
  Widget build(BuildContext context) => under || largeText(context)
      ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: buttons)
      : Row(
          spacing: 8,
          children: [for (final (i, b) in buttons.indexed) Expanded(flex: wide[i], child: b)],
        );
}

/// A name on the sea, or with [gold] what goes on there now.
class Sign extends StatelessWidget {
  const Sign(this.text, {super.key, this.gold = false});
  final String text;
  final bool gold;

  static double height(BuildContext context) => MediaQuery.textScalerOf(context).scale(17) + 7;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: gold ? Shade.gold : Shade.box, borderRadius: const BorderRadius.all(Radius.circular(99))),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11),
      child: SizedBox(
        height: height(context),
        child: Align(
          widthFactor: 1,
          child: Text(
            text,
            maxLines: 1,
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: gold ? Shade.dark : Shade.cream, height: 1.2),
          ),
        ),
      ),
    ),
  );
}

/// How many pixels a unit has on a page [wide] pixels across.
double unitOf(double wide, [double most = 1.6]) => min(wide / 390, most);
