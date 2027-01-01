/// Parts of one page side by side, under a row with their names: the finger moves them along and can turn round half way.
library;

import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'frame.dart';
import 'scene.dart' show Shade, largeText, nameGround;
import 'theme.dart';

class Sections extends StatelessWidget {
  const Sections(this.parts, {super.key, this.first = 0});
  final Map<String, Widget> parts;

  /// The one to begin with.
  final int first;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: parts.length,
    initialIndex: first,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: NameBar(parts.keys.toList())),
        Expanded(child: SideBySide([...parts.values])),
      ],
    ),
  );
}

/// The parts themselves, moved by the [DefaultTabController] around them.
class SideBySide extends StatelessWidget {
  const SideBySide(this.parts, {super.key});
  final List<Widget> parts;

  @override
  Widget build(BuildContext context) {
    final frame = Frame.of(context);
    return TabBarView(children: [for (final (i, part) in parts.indexed) i == 0 && frame != null ? _First(frame, Kept(part)) : Kept(part)]);
  }
}

/// Stays as it is while another part is shown, with what was typed, chosen or sorted in it.
class Kept extends StatefulWidget {
  const Kept(this.child, {super.key});
  final Widget child;

  @override
  State<Kept> createState() => _KeptState();
}

class _KeptState extends State<Kept> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// How [names] in one row share its [room], with [beside] free on both sides of each: every name as wide as the others, or
/// wider where it needs that. All letters have one size, less than wanted if they must. Before they get smaller than without
/// large text, or than [least] of that, a row that [moves] rather gets wider than its room. When all are [alike] no name is
/// wider than another.
({List<double> widths, TextScaler scaler}) shareRow(
  BuildContext context,
  List<String> names,
  TextStyle style,
  double room, {
  double beside = 8,
  double least = 1,
  bool moves = true,
  bool alike = false,
}) {
  final size = style.fontSize!, wanted = MediaQuery.textScalerOf(context).scale(size) / size;
  final whole = DefaultTextStyle.of(context).style.merge(style), scaler = TextScaler.linear(wanted);
  final lengths = [
    for (final name in names)
      TextPainter.computeWidth(
        text: TextSpan(text: name, style: whole),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      ),
  ];
  double sum(Iterable<double> all) => all.fold(0, (a, b) => a + b);
  // A row that is wider by a rounding error could be moved.
  final space = room - 0.01, most = alike ? lengths.reduce(max) * names.length : sum(lengths);
  final fit = min(wanted, wanted * (space - 2 * beside * names.length) / most);
  if (moves && fit < min(least, wanted)) return (widths: [for (final l in lengths) l + 28], scaler: scaler);
  final needs = [for (final l in lengths) l * fit / wanted + 2 * beside];
  var even = space / names.length;
  for (final _ in names) {
    final long = needs.where((n) => n > even);
    if (long.length < names.length) even = (space - sum(long)) / (names.length - long.length);
  }
  return (widths: [for (final n in needs) max(n, even)], scaler: TextScaler.linear(fit));
}

/// The names. Without a [controller] it moves the [Sections] around it.
class NameBar extends StatelessWidget {
  const NameBar(this.names, {super.key, this.figures, this.signs, this.controller, this.ground, this.height = 48});
  final List<String> names;

  /// One large above each name.
  final List<String>? figures;

  /// A drawing above each name instead. Large text has no room for it.
  final List<Widget>? signs;
  final TabController? controller;
  final BoxDecoration? ground;
  final double height;

  static const _small = 12.5;
  static const _round = BorderRadius.all(Radius.circular(10)), _marker = 2.0, _figure = (20.0, 1.1), _below = (13.0, 1.2);

  /// How high it is with figures, which need more in large text.
  static double highWithFigures(BuildContext context) {
    final text = MediaQuery.textScalerOf(context);
    return max(54, (text.scale(_figure.$1) * _figure.$2 + text.scale(_below.$1) * _below.$2).ceilToDouble() + 6);
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ground ?? BoxDecoration(color: Shade.dark2, borderRadius: _round),
    // Where a page asks for its height beforehand, a LayoutBuilder alone cannot tell it.
    child: SizedBox(
      height: height + _marker,
      child: LayoutBuilder(
        builder: (context, box) {
          // Six stand closer together. In large text they move all the same.
          final close = names.length > 5 && !largeText(context);
          final signs = largeText(context) ? null : this.signs, style = Theme.of(context).tabBarTheme.labelStyle!;
          final (:widths, :scaler) = shareRow(
            context,
            names,
            signs == null ? style : style.copyWith(fontSize: _small),
            box.maxWidth,
            beside: close ? 4 : 8,
            least: close ? 0.85 : 1,
          );
          return TabBar(
            controller: controller,
            indicatorWeight: _marker,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelPadding: EdgeInsets.zero,
            tabs: [
              for (final (i, name) in names.indexed)
                Tab(
                  height: height,
                  child: SizedBox(
                    width: widths[i],
                    child: switch (figures) {
                      null when signs != null => SignedName(signs[i], name, scaler),
                      null => Text(name, maxLines: 1, softWrap: false, textAlign: TextAlign.center, textScaler: scaler),
                      final figures => Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // In the colour of the name, which changes with the choice.
                          Builder(
                            builder: (context) => Text(
                              figures[i],
                              textScaler: scaler,
                              style: big(_figure.$1, height: _figure.$2, color: DefaultTextStyle.of(context).style.color),
                            ),
                          ),
                          Text(
                            name,
                            softWrap: false,
                            textScaler: scaler,
                            style: TextStyle(fontSize: _below.$1, height: _below.$2),
                          ),
                        ],
                      ),
                    },
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

/// A name below its drawing, both in the colour that the choice gives them.
class SignedName extends StatelessWidget {
  const SignedName(this.sign, this.name, this.scaler, {super.key, this.color});
  final Widget sign;
  final String name;
  final TextScaler scaler;
  final Color? color;

  @override
  Widget build(BuildContext context) => Builder(
    builder: (context) => Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconTheme.merge(
          data: IconThemeData(size: 20, color: color ?? DefaultTextStyle.of(context).style.color),
          child: ExcludeSemantics(child: SizedBox.square(dimension: 20, child: sign)),
        ),
        Text(
          name,
          maxLines: 1,
          softWrap: false,
          textAlign: TextAlign.center,
          textScaler: scaler,
          style: TextStyle(fontSize: NameBar._small, height: 1.2, fontWeight: FontWeight.w600, color: color),
        ),
      ],
    ),
  );
}

/// A few short names to choose from, with the look of the [NameBar]. When [several] can be chosen, each stands by itself.
class Segments extends StatelessWidget {
  const Segments(this.names, this.chosen, this.tap, {super.key, this.several = false, this.signs});
  final List<String> names;
  final Set<int> chosen;
  final void Function(int i)? tap;
  final bool several;

  /// A drawing above each name. Large text has no room for it.
  final List<Widget>? signs;

  static const _height = 48.0;

  /// Between two that are chosen each by itself. Half of it is also before the first and after the last.
  static const gap = 4.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), tabs = theme.tabBarTheme;
    final style = tabs.labelStyle!, pill = tabs.indicator! as Pill;
    final field = theme.inputDecorationTheme, ground = field.fillColor ?? nameGround.color!;
    final edge = Border.fromBorderSide(field.enabledBorder?.borderSide ?? BorderSide.none);
    // Where a page asks for its height beforehand, a LayoutBuilder alone cannot tell it.
    return SizedBox(
      height: _height,
      child: LayoutBuilder(
        builder: (context, box) {
          // Seven days are wide enough for a thumb only when none takes from another.
          final beside = several ? 7.0 : 8.0;
          final (:widths, :scaler) = shareRow(context, names, style, box.maxWidth, beside: beside, alike: several);
          final before = widths.take(max(0, chosen.firstOrNull ?? 0)).fold(0.0, (a, b) => a + b);
          return Material(
            type: MaterialType.transparency,
            child: DecoratedBox(
              decoration: several
                  ? const BoxDecoration()
                  : BoxDecoration(color: ground, border: edge, borderRadius: nameGround.borderRadius),
              child: _Along(
                min(before, max(0, widths.fold(0.0, (a, b) => a + b) - box.maxWidth)),
                Row(
                  children: [
                    for (final (i, name) in names.indexed)
                      if (chosen.contains(i) case final on)
                        SizedBox(
                          width: widths[i],
                          child: Semantics(
                            button: true,
                            selected: on,
                            enabled: tap != null,
                            inMutuallyExclusiveGroup: !several,
                            child: InkWell(
                              onTap: tap == null ? null : () => tap!(i),
                              borderRadius: BorderRadius.circular(pill.radius),
                              child: Container(
                                height: _height,
                                // The gaps can be touched too: seven days leave little room for each.
                                margin: several ? const EdgeInsets.symmetric(horizontal: gap / 2) : null,
                                alignment: Alignment.center,
                                decoration: several
                                    ? BoxDecoration(
                                        color: on ? pill.color : ground,
                                        border: on ? null : edge,
                                        borderRadius: BorderRadius.circular(pill.radius),
                                      )
                                    : on
                                    ? pill
                                    : null,
                                child: switch (signs) {
                                  final signs? when !largeText(context) => SignedName(
                                    signs[i],
                                    name,
                                    scaler,
                                    color: on ? tabs.labelColor : tabs.unselectedLabelColor,
                                  ),
                                  _ => Text(
                                    name,
                                    maxLines: 1,
                                    softWrap: false,
                                    textScaler: scaler,
                                    style: style.copyWith(color: on ? tabs.labelColor : tabs.unselectedLabelColor),
                                  ),
                                },
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A row that may be wider than its room, and begins moved on by [from].
class _Along extends StatefulWidget {
  const _Along(this.from, this.row);
  final double from;
  final Widget row;

  @override
  State<_Along> createState() => _AlongState();
}

class _AlongState extends State<_Along> {
  late final _at = ScrollController(initialScrollOffset: widget.from);

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(controller: _at, scrollDirection: Axis.horizontal, child: widget.row);
}

/// The part on the left has none before it: moving it to the right opens the menu, as on every other page.
class _First extends StatelessWidget {
  const _First(this.frame, this.child);
  final FrameState frame;
  final Widget child;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    gestures: {
      _Rightwards: GestureRecognizerFactoryWithHandlers<_Rightwards>(
        _Rightwards.new,
        (r) => r
          ..onStart = ((_) => frame.menu.stop())
          ..onUpdate = ((d) => frame.drag(d.primaryDelta!))
          ..onEnd = ((d) => frame.letGo(d.primaryVelocity!)),
      ),
    },
    child: child,
  );
}

class _Rightwards extends HorizontalDragGestureRecognizer {
  @override
  bool hasSufficientGlobalDistanceToAccept(PointerDeviceKind pointerDeviceKind, double? deviceTouchSlop) =>
      globalDistanceMoved > computeHitSlop(pointerDeviceKind, gestureSettings);
}
