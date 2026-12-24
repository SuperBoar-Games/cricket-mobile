/// The frame of the app: the menu that slides in from the left under the finger, and the pages it leads to.
library;

import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'cups.dart';
import 'friendly.dart';
import 'front.dart';
import 'guide.dart';
import 'gullyverse.dart';
import 'inbox.dart';
import 'match.dart';
import 'menu.dart';
import 'mine.dart';
import 'motion.dart';
import 'pages.dart';
import 'session.dart';
import 'statistics.dart';
import 'stumps.dart';
import 'theme.dart';
import 'widgets.dart';

enum Place {
  home('Home', FrontPage()),
  gullyverse('Gullyverse', GullyversePage()),
  friendly('Friendly', FriendlyPage()),
  quick('Quick match', QuickPage()),
  matches('Matches', MatchesPage()),
  statistics('Statistics and records', StatisticsPage()),
  guide('How to play', GuidePage()),
  bug('Report a bug', BugPage());

  const Place(this.label, this.page);
  final String label;
  final Widget page;
}

/// Opens a match, a friendly one or one of a cup.
void openMatch(BuildContext context, int match) => open<void>(context, MatchPage(match)).ignore();

class Frame extends StatefulWidget {
  const Frame({super.key});

  static FrameState? of(BuildContext context) => context.findAncestorStateOfType<FrameState>();

  @override
  State<Frame> createState() => FrameState();
}

class FrameState extends State<Frame> with TickerProviderStateMixin {
  /// How far the menu is out, from 0 to 1.
  late final menu = AnimationController(vsync: this)..addListener(_follow);
  late final mine = Mine(context.session);
  final _visits = {Place.home: 0};
  var _place = Place.home;
  bool _out = false, _top = true;

  /// Where the menu came to rest last, or is on its way to.
  bool _open = false;

  /// The menu is out all the way, and what is left of the page beside it rests.
  final _full = ValueNotifier(false);

  /// How far the page in front has grown over the one [_below] it.
  late final _grown = AnimationController.unbounded(vsync: this, value: 1)..addStatusListener(_settle);
  Place? _below;
  (RRect, Color)? _from;

  /// The part of the Gullyverse asked for last, and how often one was.
  ({int part, int times}) chosen = (part: 0, times: 0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final top = ModalRoute.isCurrentOf(context) ?? true;
    // Whatever lay on top may have changed something: a bid, a match, a cup that is no more.
    if (top && !_top) _visits.update(_place, (n) => n + 1);
    _top = top;
  }

  @override
  void dispose() {
    menu.dispose();
    _full.dispose();
    _grown.dispose();
    mine.dispose();
    super.dispose();
  }

  void _follow() {
    _full.value = menu.value == 1;
    if (menu.value > 0 != _out) setState(() => _out = !_out);
  }

  void _settle(AnimationStatus status) {
    if (status.isCompleted && _below != null && mounted) setState(() => _below = _from = null);
  }

  /// What a page calls itself while it is in front: its title, and the part of it that is shown.
  final _names = <Place, String Function()>{};

  /// The page that led to the one for bugs, for the report.
  ({Place place, String name}) came = (place: Place.home, name: Place.home.label);

  void named(BuildContext page, String Function() name) {
    final place = page.getInheritedWidgetOfExactType<Visit>()?.place;
    if (place != null) _names[place] = name;
  }

  /// With [from] the page grows out of that place on the home page. It is there, and loads, from the start.
  void go(Place place, {(RRect, Color)? from}) {
    if (place == Place.bug && _place != place) came = (place: _place, name: _names[_place]?.call() ?? _place.label);
    final grows = from != null && place.index > _place.index && !Motion.still;
    setState(() {
      _below = grows ? _place : null;
      _from = grows ? from : null;
      _place = place;
      _visits.update(place, (n) => n + 1, ifAbsent: () => 0);
    });
    if (grows) {
      _grown
        ..value = 0
        ..spring(1, Motion.page);
    }
    _slide(false);
  }

  /// Opens the Gullyverse at Glory, 0, or Immortal, 1.
  void verse(int part, {(RRect, Color)? from}) {
    chosen = (part: part, times: chosen.times + 1);
    go(Place.gullyverse, from: from);
  }

  void toggle() => _slide(menu.value < 0.5);
  void close() => _slide(false);

  void _slide(bool out, [double velocity = 0]) {
    if (out && menu.value < 1) context.session.buzz(HapticFeedback.selectionClick);
    if (out != _open) context.session.play(out ? 'menuOpen' : 'menuClose');
    _open = out;
    menu.spring(out ? 1 : 0, Motion.page, velocity);
  }

  double get _width => min(318.0, MediaQuery.sizeOf(context).width * 0.84);

  void drag(double by) => menu.value += by / _width;

  void letGo(double pixels) {
    final speed = pixels / _width;
    _slide(speed.abs() > 1 ? speed > 0 : menu.value > 0.5, speed);
  }

  @override
  Widget build(BuildContext context) {
    final width = _width;
    return PopScope(
      canPop: !_out && _place == Place.home,
      onPopInvokedWithResult: (done, _) {
        if (done) return;
        _out ? _slide(false) : go(Place.home);
      },
      child: GestureDetector(
        // From anywhere on the page, because Android keeps the edge itself for going back.
        onHorizontalDragStart: (_) => menu.stop(),
        onHorizontalDragUpdate: (d) => drag(d.primaryDelta!),
        onHorizontalDragEnd: (d) => letGo(d.primaryVelocity!),
        child: ColoredBox(
          color: Shade.dark,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: width,
                child: Offstage(offstage: !_out, child: Menu(this, _place)),
              ),
              AnimatedBuilder(
                animation: menu,
                builder: (_, child) => Transform.translate(
                  offset: Offset(width * menu.value, 0),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24 * menu.value),
                    clipBehavior: menu.value > 0 ? Clip.antiAlias : Clip.none,
                    child: child,
                  ),
                ),
                child: Stack(
                  children: [
                    ExcludeSemantics(
                      excluding: _out,
                      child: RepaintBoundary(
                        child: ValueListenableBuilder(
                          valueListenable: _full,
                          builder: (_, full, pages) => TickerMode(enabled: !full, child: pages!),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              for (final p in Place.values)
                                if (_visits[p] case final visit?)
                                  Offstage(
                                    key: ValueKey(p),
                                    offstage: p != _place && p != _below,
                                    child: TickerMode(
                                      enabled: p == _place || p == _below,
                                      child: ExcludeSemantics(
                                        excluding: p != _place,
                                        child: Grow(_grown, p == _place ? _from : null, child: Visit(p, visit, child: p.page)),
                                      ),
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_out)
                      Positioned.fill(
                        child: Semantics(
                          button: true,
                          label: 'Close the menu',
                          child: GestureDetector(
                            onTap: () => _slide(false),
                            child: AnimatedBuilder(
                              animation: menu,
                              builder: (_, _) => ColoredBox(color: Shade.dark.withValues(alpha: 0.4 * menu.value)),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Goes up each time a page of the menu is in front again, which then asks the server for what is new.
class Visit extends InheritedWidget {
  const Visit(this.place, this.number, {super.key, required super.child});
  final Place place;
  final int number;

  static int of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<Visit>()?.number ?? 0;

  @override
  bool updateShouldNotify(Visit old) => old.number != number;
}

/// The space around the list of a page the menu leads to, which runs on under the bar of the system.
EdgeInsets listed(BuildContext context) => EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.viewPaddingOf(context).bottom);

/// The bar of a page the menu leads to.
class Top extends StatelessWidget implements PreferredSizeWidget {
  const Top(this.title, {super.key, this.actions = const [InboxButton()], this.clear = false});
  final String title;
  final List<Widget> actions;

  /// Only its buttons, over a page that runs on under it.
  final bool clear;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) => AppBar(
    toolbarHeight: 64,
    backgroundColor: clear ? Colors.transparent : null,
    automaticallyImplyLeading: false,
    leadingWidth: 72,
    leading: Frame.of(context) == null ? null : const Center(child: _Stumps()),
    titleSpacing: 0,
    title: MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Text(title, style: big(24, color: Shade.cream)),
    ),
    actionsPadding: const EdgeInsets.only(right: 12),
    actions: actions,
  );
}

/// The game's own menu button: three stumps under their bails, which fly off as the menu opens.
class _Stumps extends StatelessWidget {
  const _Stumps();

  @override
  Widget build(BuildContext context) {
    final frame = Frame.of(context)!;
    return IconButton(
      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(backgroundColor: Shade.dark),
      tooltip: 'Open the menu',
      onPressed: frame.toggle,
      icon: RepaintBoundary(
        child: CustomPaint(size: const Size.square(28), painter: MenuStumps(frame.menu)),
      ),
    );
  }
}
