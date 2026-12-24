/// Parts of one page side by side, under a row with their names: the finger moves them along and can turn round half way.
library;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'frame.dart';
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

/// The names. Without a [controller] it moves the [Sections] around it.
class NameBar extends StatelessWidget {
  const NameBar(
    this.names, {
    super.key,
    this.controller,
    this.ground = const BoxDecoration(color: Shade.dark2, borderRadius: _round),
    this.height = 48,
  });
  final List<String> names;
  final TabController? controller;
  final BoxDecoration ground;
  final double height;

  static const _round = BorderRadius.all(Radius.circular(10));

  @override
  Widget build(BuildContext context) {
    // Few names stay in sight whole: their letters grow only as far as all of them fit.
    final most = 46 / names.fold(0, (n, name) => n + name.length + 3), scroll = most < 1;
    final scaler = scroll ? null : MediaQuery.textScalerOf(context).clamp(maxScaleFactor: most);
    return DecoratedBox(
      decoration: ground,
      child: TabBar(
        controller: controller,
        isScrollable: scroll,
        tabAlignment: scroll ? TabAlignment.start : null,
        labelPadding: EdgeInsets.symmetric(horizontal: scroll ? 14 : 4),
        tabs: [
          for (final name in names)
            Tab(
              height: height,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(name, maxLines: 1, textScaler: scaler),
              ),
            ),
        ],
      ),
    );
  }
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
