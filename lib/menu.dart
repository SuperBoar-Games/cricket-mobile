/// The menu that lies under the pages: your franchise in the evening sky, the three ways to play as pictures of the map, and
/// every other place as a tile.
library;

import 'package:material_ui/material_ui.dart';

import 'account.dart';
import 'frame.dart';
import 'inbox.dart';
import 'look.dart';
import 'map.dart';
import 'motion.dart';
import 'people.dart';
import 'sea.dart';
import 'scoreboard.dart';
import 'session.dart';
import 'settings.dart';
import 'stumps.dart';
import 'theme.dart';
import 'ways.dart';
import 'widgets.dart';
import 'world.dart';

class Menu extends StatelessWidget {
  const Menu(this.frame, this.place, {super.key});
  final FrameState frame;

  /// The one in front, or null when that is a page beside the places.
  final Place? place;

  static const _tiles = [
    (Place.home, Icons.home, 'Home'),
    null, // The inbox, which is no place of the menu.
    (Place.quick, Icons.bolt, 'Quick match'),
    (Place.matches, Icons.calendar_today, 'Matches'),
    (Place.statistics, Icons.bar_chart, 'Statistics and records'),
    (Place.guide, Icons.menu_book, 'How to play'),
  ];

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: Shade.night ? const [Color(0xff0e3a4d), Color(0xff071c2c)] : const [Color(0xff14657f), Color(0xff0b3550)],
      ),
    ),
    child: Material(
      type: MaterialType.transparency,
      child: LayoutBuilder(
        builder: (context, box) => ListenableBuilder(listenable: frame.mine, builder: (context, _) => _page(context, box.biggest)),
      ),
    ),
  );

  Widget _page(BuildContext context, Size size) {
    final administrator = SessionScope.of(context).user?.administrator ?? false;
    // Its row is one more than others have.
    final edge = MediaQuery.viewPaddingOf(context), free = size.height - edge.vertical - (administrator ? 60 : 0), roomy = free >= 654;
    // On a lower screen everything moves closer together, and the cards take what is left.
    final gap = roomy ? 10.0 : 8.0, tall = roomy ? 52.0 : 48.0, card = roomy ? 88.0 : ((free - 348) / 3).clamp(64.0, 88.0);
    final wide = size.width - 28, single = MediaQuery.textScalerOf(context).scale(14) > 15.5;
    final ways = waysOf(context, frame.mine), verse = place == Place.gullyverse;
    final world = frame.mine.world, division = frame.mine.career?.franchise?.division;
    final cards = [
      _Way(
        'Glory',
        twoLines(ways.glory),
        menu: frame.menu,
        least: card,
        wide: wide,
        label: 'Glory. ${ways.glory}',
        here: verse && frame.chosen.part == 0,
        onTap: () => frame.verse(0),
        surface: sunset.last,
        picture: Positioned(
          right: -24,
          top: 0,
          width: 390 * 0.66,
          height: (mountain + 12) * 0.66,
          child: CustomPaint(painter: Land(0.66, world?.divisions.length ?? 10, division)),
        ),
      ),
      _Way(
        'Immortal',
        ways.immortal,
        menu: frame.menu,
        least: card,
        wide: wide,
        label: 'Immortal. ${ways.immortal}',
        here: verse && frame.chosen.part == 1,
        onTap: () => frame.verse(1),
        picture: Positioned.fill(
          child: Stack(
            children: [
              for (final (i, r) in untouched.skip(1).take(3).indexed)
                Positioned(right: 156 - 80.0 * i, top: i.isOdd ? 6 : 0, child: Island.picture(r.id, 0.72)),
            ],
          ),
        ),
      ),
      _Way(
        'Friendly',
        ways.friendly,
        menu: frame.menu,
        least: card,
        wide: wide,
        label: 'Friendly. ${ways.friendly}',
        here: place == Place.friendly,
        onTap: () => frame.go(Place.friendly),
        picture: Positioned(
          right: 8,
          top: 0,
          bottom: 0,
          child: Center(child: Units(0.66, child: FriendlyIsland(ways.teams))),
        ),
      ),
    ];
    final tiles = [
      for (final tile in _tiles)
        if (tile case (final p, final icon, final name))
          _Tile(icon, name, p.label, () => frame.go(p), here: p == place, tall: tall)
        else
          ListenableBuilder(
            listenable: Listenable.merge([context.session.link.unread, frame.mine]),
            builder: (context, _) {
              final n = context.session.link.unread.value, live = frame.mine.live;
              return _Tile(
                Icons.mail,
                'Inbox',
                ['Inbox', if (live > 0) '$live live', if (n > 0) '$n unread'].join(', '),
                () => frame.show(const InboxPage()),
                tall: tall,
                here: frame.beside == InboxPage,
                end: n == 0 && live == 0
                    ? null
                    : Row(
                        spacing: 4,
                        children: [
                          if (live > 0) const LiveChip(small: true),
                          if (n > 0) Tag(n > 99 ? '99+' : '$n', color: Tone.dangerFill, ink: Tone.onNight),
                        ],
                      ),
              );
            },
          ),
    ];
    final waiting = waitingIn(context.session.api.held);
    final rows = [
      if (single)
        ...tiles
      else
        for (var i = 0; i < tiles.length; i += 2)
          Row(
            spacing: 8,
            children: [
              Expanded(child: tiles[i]),
              Expanded(child: tiles[i + 1]),
            ],
          ),
      if (administrator)
        _Tile(
          Icons.person_add,
          'Players',
          waiting == 0 ? 'Players' : 'Players, $waiting waiting',
          () => frame.show(const PeoplePage()),
          tall: tall,
          here: frame.beside == PeoplePage,
          end: waiting == 0 ? null : Tag('$waiting', color: Tone.dangerFill, ink: Tone.onNight),
        ),
    ];
    return CustomScrollView(
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _head(context, edge.top),
              CustomPaint(
                painter: const _Corner(),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(14, roomy ? 18 : 10, 14, 0),
                  child: Column(
                    spacing: gap,
                    children: [for (final (i, way) in cards.indexed) _Trail(frame.menu, 24 + 14.0 * i, child: way)],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(14, roomy ? 22 : 14, 14, 8),
                child: Column(spacing: 8, children: [for (final (i, row) in rows.indexed) _Trail(frame.menu, 66 + 9.0 * i, child: row)]),
              ),
              const Spacer(),
              _foot(context),
              SizedBox(height: edge.bottom + (roomy ? 10 : 4)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _head(BuildContext context, double top) {
    final f = frame.mine.career?.franchise;
    final row = Container(
      constraints: BoxConstraints(minHeight: top + 88),
      padding: EdgeInsets.fromLTRB(14, top + 12, 14, 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: sunset),
      ),
      child: Row(
        spacing: 12,
        children: [
          f == null ? const Mark(62) : Shirt(f.jersey, f.emblem, size: 70),
          Expanded(
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The menu is narrower than a page. Keep the full franchise name readable in its original display face.
                  Text(
                    f?.name ?? appName,
                    style: big(24, color: Shade.ink, height: 1.05).copyWith(fontFamily: 'RobotoCondensed'),
                  ),
                  if (f != null) Text('Division ${f.division}', style: bold.copyWith(fontSize: 14, color: Shade.ink, height: 1.3)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return f == null
        ? Semantics(label: appName, excludeSemantics: true, child: row)
        : Tap(label: '${f.name}, division ${f.division}. Your franchise', onTap: () => frame.verse(0), child: row);
  }

  Widget _foot(BuildContext context) {
    final name = SessionScope.of(context).user?.name ?? '', here = frame.beside == AccountPage, ink = here ? Shade.dark : Tone.onNight;
    Widget button(IconData icon, String label, VoidCallback go, {bool here = false}) => IconButton(
      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      style: IconButton.styleFrom(
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: here ? Chart.sand : Colors.transparent,
        foregroundColor: here ? Shade.dark : Tone.onNight,
      ),
      tooltip: label,
      isSelected: here,
      onPressed: go,
      icon: Icon(icon, size: 24),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          Expanded(
            child: Press(
              label: '$name, Account',
              color: here ? Chart.sand : Colors.transparent,
              radius: 12,
              onTap: () => frame.show(const AccountPage()),
              child: ExcludeSemantics(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      const SizedBox(width: 6),
                      Icon(Icons.account_circle, size: 34, color: ink),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name, style: bold.copyWith(fontSize: 15, color: ink, height: 1.3)),
                            Text(
                              'Account',
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.fade,
                              style: small.copyWith(fontSize: 13, color: here ? ink : _pale, height: 1.3),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (edition.tag case final tag?)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Tag(tag, color: edition.ground, ink: Tone.onNight),
            ),
          if (Shade.night)
            button(Icons.light_mode, 'Light look', () => context.session.choose(Look.light))
          else
            button(Icons.dark_mode, 'Dark look', () => context.session.choose(Look.dark)),
          button(Icons.settings, 'Settings', () => frame.show(const SettingsPage()), here: frame.beside == SettingsPage),
          button(Icons.bug_report, Place.bug.label, () => frame.go(Place.bug), here: place == Place.bug),
        ],
      ),
    );
  }
}

const _pale = Color(0xffd5e7ee);

/// Begins [by] pixels to the left, and has caught up when the menu is open.
class _Trail extends StatelessWidget {
  const _Trail(this.menu, this.by, {required this.child});
  final Animation<double> menu;
  final double by;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final still = RepaintBoundary(child: child);
    return Motion.still
        ? still
        : AnimatedBuilder(
            animation: menu,
            child: still,
            builder: (_, child) => Transform.translate(offset: Offset(-by * (1 - menu.value), 0), child: child),
          );
  }
}

/// One of the three ways to play: words on the dark side, and a [picture] in a [Stack] of its own, over [surface] or the sea.
class _Way extends StatelessWidget {
  const _Way(
    this.name,
    this.state, {
    required this.menu,
    required this.least,
    required this.wide,
    required this.label,
    required this.here,
    required this.onTap,
    required this.picture,
    this.surface,
  });
  final String name, state, label;
  final Animation<double> menu;

  /// Its smallest height, and its width.
  final double least, wide;
  final bool here;
  final VoidCallback onTap;
  final Widget picture;
  final Color? surface;

  /// Dark enough for the words up to six tenths, whatever the picture shows there.
  static const _shade = LinearGradient(
    colors: [Color(0xf22f2531), Color(0xf02f2531), Color(0xd12f2531), Color(0x002f2531)],
    stops: [0, 0.36, 0.6, 0.8],
  );

  @override
  Widget build(BuildContext context) {
    final large = largeText(context);
    return Semantics(
      selected: here,
      child: Press(
        label: label,
        radius: 16,
        color: surface ?? Shade.box,
        onTap: onTap,
        child: ExcludeSemantics(
          child: Stack(
            children: [
              if (surface == null)
                const Positioned.fill(
                  child: RepaintBoundary(child: CustomPaint(painter: StillWater(0.9))),
                ),
              // The other way than the card: seen from outside it moves less far.
              Positioned.fill(
                child: _Trail(menu, -18, child: Stack(children: [picture])),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: large ? const BoxDecoration(color: Color(0xd12f2531)) : const BoxDecoration(gradient: _shade),
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: least, minWidth: wide),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(14, 4, large ? 14 : wide * 0.42, 4),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(name, style: big(24, color: Tone.onNight, height: 1.1)),
                      Text(state, style: small.copyWith(fontSize: 13, color: _pale, height: 1.3)),
                    ],
                  ),
                ),
              ),
              if (here)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: Chart.sand, width: 3),
                      borderRadius: BorderRadius.circular(16),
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

/// The sky goes on behind the round corner of the sea.
class _Corner extends CustomPainter {
  const _Corner();

  @override
  void paint(Canvas canvas, Size size) {
    final corner = Rect.fromLTRB(size.width - 28, 0, size.width, 28);
    final sea = RRect.fromRectAndCorners(corner, topRight: const Radius.circular(28));
    canvas.drawDRRect(RRect.fromRectAndRadius(corner, Radius.zero), sea, Paint()..color = sunset.last);
  }

  @override
  bool shouldRepaint(_Corner old) => false;
}

class _Tile extends StatelessWidget {
  const _Tile(this.icon, this.name, this.label, this.onTap, {required this.tall, this.here = false, this.end});
  final IconData icon;

  /// The [label] is the full name of the page, for a screen reader.
  final String name, label;
  final VoidCallback onTap;
  final double tall;
  final bool here;
  final Widget? end;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: here,
    child: Press(
      label: label,
      radius: 12,
      color: here ? Chart.sand : Shade.box,
      onTap: onTap,
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: tall),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Row(
              spacing: 9,
              children: [
                Icon(icon, size: 21, color: here ? Shade.dark : Chart.sand),
                Expanded(
                  child: Text(
                    name,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: here ? Shade.dark : Tone.onNight, height: 1.3),
                  ),
                ),
                ?end,
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
