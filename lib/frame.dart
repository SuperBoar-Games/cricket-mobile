/// The frame of the app: the menu that slides in from the left under the finger, and the pages it leads to.
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'account.dart';
import 'auction_follow.dart';
import 'cup.dart';
import 'cups.dart';
import 'friendly.dart';
import 'front.dart';
import 'guide.dart';
import 'gullyverse.dart';
import 'inbox.dart';
import 'match.dart';
import 'match_bar.dart';
import 'menu.dart';
import 'mine.dart';
import 'motion.dart';
import 'pages.dart';
import 'people.dart';
import 'session.dart';
import 'settings.dart';
import 'statistics.dart';
import 'stumps.dart';
import 'theme.dart';
import 'trail.dart';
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
  const Frame({super.key, this.first});

  /// Lies on the home page from the start.
  final Widget? first;

  /// For a page that the menu leads to. The pages on top of it have only the frame [around] them.
  static FrameState? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<Visit>() == null ? null : context.findAncestorStateOfType<FrameState>();

  static FrameState? around(BuildContext context) => context.findAncestorStateOfType<FrameState>();

  @override
  State<Frame> createState() => FrameState();
}

/// The routes inside the frame, the lowest first.
class _Routes extends NavigatorObserver {
  _Routes(this.turned);
  final VoidCallback turned;
  final all = <Route<dynamic>>[];

  /// Those that lie on the places of the menu.
  Iterable<Route<dynamic>> get over => all.skip(1);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    all.add(route);
    if (route.settings.arguments case final MatchPage page) trail.note('opened match ${page.match}');
    turned();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    all.remove(route);
    turned();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    all.remove(route);
    turned();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    all[all.indexOf(oldRoute!)] = newRoute!;
    turned();
  }
}

class FrameState extends State<Frame> with TickerProviderStateMixin {
  /// How far the menu is out, from 0 to 1.
  late final menu = AnimationController(vsync: this)..addListener(_follow);
  late final mine = Mine(context.session);
  final _visits = {Place.home: 0};
  var _place = Place.home;
  bool _out = false;

  final _way = GlobalKey<NavigatorState>();
  late final _routes = _Routes(_turned);

  /// The match that was opened last, until the bar that leads back to it is closed.
  MatchPage? _match;

  /// The one that the bar leads back to: not while its page is there, and not on the home page, which tells of it itself.
  final _left = ValueNotifier<MatchPage?>(null);

  /// This manager's followed auctions and the subset without an open cup page.
  final _followed = <CupLink>[];
  final _away = ValueNotifier<List<CupLink>>(const []);

  void follow(CupLink link) {
    if (_followed.any((l) => l.id == link.id)) return;
    _followed.add(link);
    _turned();
  }

  void unfollow(CupLink link) {
    if (!_followed.any((l) => l.id == link.id)) return;
    _followed.removeWhere((l) => l.id == link.id);
    _turned();
  }

  void _turned() {
    final open = _routes.all.map((r) => r.settings.arguments).whereType<MatchPage>().lastOrNull;
    // Someone with a watch link has no frame of their own to come back from.
    if (open != null) _match = open.link == null && open.code == null ? open : null;
    // The routes also change while the pages are built.
    scheduleMicrotask(() {
      if (!mounted) return;
      final cups = {
        for (final r in _routes.all)
          if (r.settings.arguments case final CupPage page) page.link.id,
      };
      final away = [
        for (final l in _followed)
          if (!cups.contains(l.id)) l,
      ];
      if (!listEquals(away, _away.value)) _away.value = away;
      _left.value = open != null || _place == Place.home && _routes.over.isEmpty ? null : _match;
    });
  }

  final _shirts = MaterialApp.createMaterialHeroController();
  late final _observers = [_routes, _shirts];

  /// Whether a page lies on the places.
  bool _deep = false;

  /// Goes up when the places change, which a route does not build again by itself.
  final _moved = ValueNotifier(0);

  Route<dynamic>? _over(Set<Type> pages) => _routes.over.where((r) => pages.contains(r.settings.arguments.runtimeType)).lastOrNull;

  /// The page of the menu that is no [Place] and lies on top of one, or null.
  Type? get beside => _over(const {InboxPage, AccountPage, SettingsPage, PeoplePage})?.settings.arguments.runtimeType;

  /// Whether a page inside answers the back gesture: not while the menu is out or a dialog lies over all of it.
  bool get answers => !_out && (ModalRoute.of(context)?.isCurrent ?? true);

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
  void dispose() {
    menu.dispose();
    _shirts.dispose();
    _moved.dispose();
    _left.dispose();
    _away.dispose();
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
    if (status.isCompleted && _below != null && mounted) _move(() => _below = _from = null);
  }

  void _move(VoidCallback change) {
    setState(change);
    _moved.value++;
    _turned();
  }

  /// What a page calls itself while it is in front: its title, and the part of it that is shown.
  final _names = <Place, String Function()>{};
  final _titles = Expando<String Function()>();

  /// The page that led to the one for bugs, for the report.
  ({Place place, String name}) came = (place: Place.home, name: Place.home.label);

  void named(BuildContext page, String Function() name) {
    final place = page.getInheritedWidgetOfExactType<Visit>()?.place;
    if (place != null) {
      _names[place] = name;
    } else if (ModalRoute.of(page) case final route?) {
      if (_titles[route] == null) scheduleMicrotask(() => trail.note('opened ${name()}'));
      _titles[route] = name;
    }
  }

  /// Takes away the pages on top of [route], or of the places.
  void _clear([Route<dynamic>? route]) {
    for (final r in [..._routes.over].reversed) {
      if (r == route) return;
      _way.currentState!.removeRoute(r);
    }
  }

  /// Opens [page] on what is there, as a link does.
  void lay(Widget page) {
    _way.currentState!.push(Turn<void>.of(page)).ignore();
    if (_open) close();
  }

  /// Opens a page of the menu that is no [Place], in the place of all that lies on the one below.
  void show(Widget page) {
    final there = _over({page.runtimeType});
    _clear(there);
    if (there == null) _way.currentState!.push(Turn<void>.of(page, still: true)).ignore();
    // For the mark in the menu.
    setState(() {});
    close();
  }

  /// With [from] the page grows out of that place on the home page. It is there, and loads, from the start.
  void go(Place place, {(RRect, Color)? from}) {
    if (place == Place.bug && (_place != place || _deep)) {
      final route = _routes.over.lastOrNull;
      came = (place: _place, name: (route == null ? _names[_place] : _titles[route])?.call() ?? _place.label);
    }
    trail
      ..reporting = place == Place.bug
      ..note('opened ${place.label}');
    _clear();
    final grows = from != null && place.index > _place.index && !Motion.still;
    _move(() {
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
    // The keyboard would stay before the menu.
    if (out) FocusManager.instance.primaryFocus?.unfocus();
    // It says how things stand, also over a page that does not.
    if (out && mine.due) mine.load().ignore();
    if (out) context.session.learn().ignore();
    _open = out;
    menu.spring(out ? 1 : 0, Motion.page, velocity);
  }

  /// The phone asks who answers its back gesture. The pages inside know nothing of the menu and of the way back to the home page.
  bool _hear(NavigationNotification told) {
    final deep = _way.currentState!.canPop();
    if (deep != _deep) setState(() => _deep = deep);
    if (told.canHandlePop || !_out && _place == Place.home) return false;
    const NavigationNotification(canHandlePop: true).dispatch(context);
    return true;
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
      canPop: !_out && !_deep && _place == Place.home,
      onPopInvokedWithResult: (done, _) {
        if (done) return;
        _out
            ? _slide(false)
            : _deep
            ? _way.currentState!.maybePop().ignore()
            : go(Place.home);
      },
      child: RawGestureDetector(
        gestures: {
          // From anywhere on the page, because Android keeps the edge itself for going back. On top of the places a drag belongs
          // to the page, and only takes the menu back.
          _Sideways: GestureRecognizerFactoryWithHandlers<_Sideways>(
            () => _Sideways(() => _out || !_deep),
            (r) => r
              ..onStart = ((_) => menu.stop())
              ..onUpdate = ((d) => drag(d.primaryDelta!))
              ..onEnd = ((d) => letGo(d.primaryVelocity!)),
          ),
        },
        child: ColoredBox(
          color: Shade.dark,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: width,
                child: Offstage(
                  offstage: !_out,
                  child: ExcludeFocus(excluding: !_out, child: Menu(this, beside == null ? _place : null)),
                ),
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
                      child: ExcludeFocus(
                        excluding: _out,
                        child: RepaintBoundary(
                          child: ValueListenableBuilder(
                            valueListenable: _full,
                            builder: (_, full, pages) => TickerMode(enabled: !full, child: pages!),
                            child: NotificationListener<NavigationNotification>(
                              onNotification: _hear,
                              child: ValueListenableBuilder(
                                valueListenable: _left,
                                child: Navigator(
                                  key: _way,
                                  observers: _observers,
                                  onGenerateInitialRoutes: (_, _) => [
                                    Turn<void>((_) => _Places(this)),
                                    if (widget.first case final first?) Turn<void>.of(first),
                                  ],
                                  onGenerateRoute: (_) => null,
                                ),
                                builder: (_, left, pages) => MatchBar(
                                  left?.match,
                                  pages: ValueListenableBuilder(
                                    valueListenable: _away,
                                    child: pages,
                                    builder: (_, away, pages) => FollowedAuctions(
                                      away,
                                      pages: pages!,
                                      within: () => _way.currentContext,
                                      back: (link) => lay(CupPage(link)),
                                      close: unfollow,
                                    ),
                                  ),
                                  back: () => lay(left!),
                                  close: () {
                                    _match = null;
                                    _turned();
                                  },
                                ),
                              ),
                            ),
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

class _Sideways extends HorizontalDragGestureRecognizer {
  _Sideways(this.may);
  final bool Function() may;

  @override
  bool isPointerAllowed(PointerEvent event) => may() && super.isPointerAllowed(event);
}

/// The pages that the menu leads to, the ones that were seen, with the one in front.
class _Places extends StatefulWidget {
  const _Places(this.frame);
  final FrameState frame;

  @override
  State<_Places> createState() => _PlacesState();
}

class _PlacesState extends State<_Places> {
  bool _top = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final top = ModalRoute.isCurrentOf(context) ?? true, frame = widget.frame;
    // Whatever lay on top may have changed something: a bid, a match, a cup that is no more.
    if (top && !_top) frame._visits.update(frame._place, (n) => n + 1);
    _top = top;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.frame._moved,
    builder: (context, _) {
      final FrameState(:_place, :_below, :_from, :_grown, :_visits) = widget.frame;
      return Stack(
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
      );
    },
  );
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
    leading: Frame.of(context) == null ? null : const Center(child: MenuButton()),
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
class MenuButton extends StatelessWidget {
  const MenuButton({super.key});

  @override
  Widget build(BuildContext context) {
    final frame = Frame.around(context)!;
    return IconButton(
      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(backgroundColor: edition.ground).copyWith(
        backgroundBuilder: (_, _, child) => CustomPaint(painter: const MenuGround(), child: child),
      ),
      tooltip: 'Open the menu',
      onPressed: frame.toggle,
      icon: RepaintBoundary(
        child: CustomPaint(size: const Size.square(28), painter: MenuStumps(frame.menu)),
      ),
    );
  }
}
