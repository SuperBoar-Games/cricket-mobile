/// The whole map in one page: the mountain of Glory, the islands of Immortal and the island of your friends. The home page
/// fills it with what is yours; the first open lets it build itself.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'map.dart';
import 'sea.dart';
import 'spotlight.dart';
import 'theme.dart';
import 'widgets.dart';

typedef Worn = (String jersey, String emblem);
typedef Isle = ({String id, String name, bool won, bool now, bool fresh});

/// The regions as they are before the server has been asked.
final untouched = <Isle>[
  for (final id in ['suryagarh', 'haritpur', 'rudrakot', 'mayavan', 'neelapur', 'veerabad', 'himadri', 'agnipath'])
    (id: id, name: '${id[0].toUpperCase()}${id.substring(1)}', won: false, now: false, fresh: false),
];

/// The island of your friends with up to three shirts on it.
class FriendlyIsland extends StatelessWidget {
  const FriendlyIsland(this.teams, {super.key, this.rise});
  final List<Worn> teams;
  final Animation<double>? rise;

  // In units.
  static const wide = 200.0, high = 120.0;

  @override
  Widget build(BuildContext context) {
    final k = unit(context);
    return SizedBox(
      width: wide * k,
      height: high * k,
      child: Come(
        rise,
        2,
        2.4,
        grows: true,
        child: Afloat(
          100,
          330,
          heavy: 1.25,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: -10 * k,
                top: 4 * k,
                child: Image.asset('assets/map/friendly.webp', width: 220 * k, height: 120 * k),
              ),
              for (final i in const [0, 2, 1])
                if (i < teams.length)
                  Positioned(
                    // One alone stands in the middle.
                    left: (i == 1 || teams.length == 1 ? 72 : 28 + 47.0 * i) * k,
                    top: (i == 1 ? 4 : 10) * k,
                    child: Come(
                      rise,
                      2.15 + 0.07 * i,
                      2.5 + 0.07 * i,
                      grows: true,
                      child: Stir(
                        Mode.friendly,
                        i,
                        teams.length,
                        by: 14 * k,
                        child: Shirt(teams[i].$1, teams[i].$2, size: (i == 1 ? 66 : 59) * k),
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

/// The shirts on that island while none of your own cups has any.
const sampleTeams = <Worn>[('mantas', 'Tiger'), ('chariots', 'Sun'), ('nomads', 'Dunes')];

/// How Glory stands, with the division on a line of its own.
String twoLines(String glory) => switch (glory.split(', ')) {
  [final division, final how] => '$division\n${how[0].toUpperCase()}${how.substring(1)}',
  _ => glory,
};

/// Its padding at the top is the height of the buttons over it, status bar included, as a scaffold gives it to its body.
class WorldMap extends StatefulWidget {
  const WorldMap({
    super.key,
    required this.title,
    required this.glory,
    this.divisions = 10,
    this.division,
    this.from,
    this.worn,
    required this.immortal,
    required this.regions,
    required this.friendly,
    this.teams = const [],
    this.notice,
    required this.onGlory,
    required this.onImmortal,
    required this.onRegion,
    required this.onFriendly,
    this.rise,
  });

  final String title;

  /// How each way to play stands, in a few words.
  final String glory, immortal, friendly;
  final int divisions;

  /// Yours, and the one from which your shirt climbs there.
  final int? division, from;
  final Worn? worn;
  final List<Isle> regions;

  /// Up to three; yours stands in the middle.
  final List<Worn> teams;

  /// What went wrong while loading.
  final String? notice;
  final VoidCallback onGlory, onImmortal, onFriendly;
  final void Function(int region) onRegion;

  /// The [opening], when the map builds itself.
  final Animation<double>? rise;

  /// The smallest mountain, on which the ten steps still lie apart, and the smallest sea, whose regions are still easy to
  /// hit: 48 pixels high with their names, which stay as large as ever. Below [good] neither is as fine to look at.
  static const least = (land: 0.46, sea: 0.4), good = (land: 0.6, sea: 0.65);

  @override
  State<WorldMap> createState() => _WorldMapState();
}

/// What the [Places] are read from.
enum _Part { glory, title, upper, lower, isle, words }

class _WorldMapState extends State<WorldMap> {
  final _parts = {for (final p in _Part.values) p: GlobalKey()};

  /// For the [Spotlight] to find it.
  static Key? _mark(BuildContext context, Mode mode, [int? part]) => Spotlight.of(context)?.mark(mode, part);

  // In units: around the title of Immortal, above the island of your friends, and that island.
  static const _over = 2.0, _under = 12.0, _gap = 8.0, _isle = FriendlyIsland.high;

  // In pixels: the title of Immortal, below everything, and around the notice.
  static const _title = 36.0, _end = 8.0, _round = EdgeInsets.fromLTRB(16, 4, 16, 8);

  /// The largest scales of the mountain and of the sea at which everything lies between the buttons and the bar. The mountain
  /// gives way first. While there is enough of it, room is kept for the panel of the first open even without it, so that the
  /// map has one size there and at home. With large text, or on a very low screen, the map is as wide as the page and scrolls.
  ({double land, double sea}) _scales(BuildContext context, double wide, double high) {
    final widest = wide / 390, whole = (land: widest, sea: widest);
    if (largeText(context)) return whole;
    final text = MediaQuery.textScalerOf(context), padding = MediaQuery.paddingOf(context), view = View.of(context);
    var note = 0.0;
    if (widget.notice case final notice?) {
      final words = TextPainter(
        text: TextSpan(text: notice, style: DefaultTextStyle.of(context).style.merge(Notice.style)),
        textScaler: text,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: wide - _round.horizontal - Notice.inside.horizontal);
      note = words.height + _round.vertical + Notice.inside.vertical;
      words.dispose();
    }
    final panel = max(view.viewPadding.bottom / view.devicePixelRatio, 12) + 84 + text.scale(65);
    const least = WorldMap.least, good = WorldMap.good;
    final all = high - _fixed(context) - 1, own = all - padding.bottom - note, kept = min(own, all - panel);
    final room = kept < good.land * mountain + good.sea * _sea ? own : kept;
    double left(double sea) => (room - sea * _sea) / mountain;
    final land = max(left(widest), min(good.land, left(good.sea))).clamp(least.land, widest);
    final sea = min((room - land * mountain) / _sea, widest);
    return sea < least.sea ? whole : (land: land, sea: sea);
  }

  /// How high the sea is without what is left over, in units, and the rest of the map that does not grow, in pixels.
  static const _sea = _over + _under + 2 * isle + _gap + _isle;
  static double _fixed(BuildContext context) {
    final text = MediaQuery.textScalerOf(context);
    return MediaQuery.paddingOf(context).top - 6 + text.scale(_title) + 2 * text.scale(sign) + _end;
  }

  /// Read from the page as it lies there, so that the water fits whatever a notice or large text does to it.
  Places _places(RenderBox sea, double k, double wide, bool large) {
    Rect? at(_Part part) {
      final box = _parts[part]!.currentContext?.findRenderObject() as RenderBox?;
      return box == null ? null : box.localToGlobal(Offset.zero, ancestor: sea) & box.size;
    }

    final side = (sea.size.width - wide) / 2, title = at(_Part.title)!, isle = at(_Part.isle)!, friends = isle.top + 68 * k;
    final upper = (at(_Part.upper)?.top ?? title.bottom + _under * k) + 40 * k, lower = at(_Part.lower)?.top;
    return (
      shore: at(_Part.glory)!.bottom,
      wide: wide,
      columns: large ? 2 : 4,
      title: large ? title : Rect.fromLTRB(side + 10 * k, title.center.dy - 14 * k, side + 282 * k, title.center.dy + 14 * k),
      upper: upper,
      lower: lower == null ? upper : lower + 40 * k,
      friends: friends,
      words: large ? at(_Part.words)! : Rect.fromLTRB(side + 205 * k, friends - 24 * k, side + 372 * k, friends + 26 * k),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final WorldMap(:notice, :rise) = widget;
      final wide = min(box.maxWidth, 390 * 1.5), large = largeText(context);
      final (:land, sea: k) = _scales(context, wide, box.maxHeight);
      // At home the parts move apart to fill the page.
      final spare = box.maxHeight - _fixed(context) - MediaQuery.paddingOf(context).bottom - land * mountain - k * _sea - 2;
      final rest = large || rise != null || notice != null ? 0.0 : max(0.0, spare);
      return Units(
        k,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
          child: SingleChildScrollView(
            controller: Spotlight.of(context)?.scroll,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Waves(
                (sea) => _places(sea, k, wide, large),
                rise: rise,
                child: Column(
                  children: [
                    _glory(context, land, wide),
                    SizedBox(height: rest * 0.10),
                    SizedBox(
                      width: wide,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (notice != null) Padding(padding: _round, child: Notice(notice, warn: true)),
                          _immortal(context, k, rest * 0.16),
                          SizedBox(height: _gap * k + rest * 0.30),
                          _friendly(context, k, wide),
                        ],
                      ),
                    ),
                    SizedBox(height: _end + MediaQuery.paddingOf(context).bottom),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _glory(BuildContext context, double k, double wide) {
    final WorldMap(:glory, :divisions, :division, :from, :worn, :rise) = widget;
    final large = largeText(context), top = MediaQuery.paddingOf(context).top, side = (wide - 390 * k) / 2;
    final words = Come(
      rise,
      1.8,
      2.2,
      child: Column(
        key: _mark(context, Mode.glory, 0),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Glory', style: big(32, color: Shade.dark)),
          // Beside the mountain the division has a line of its own.
          for (final (i, line) in (large ? glory : twoLines(glory)).split('\n').indexed)
            Text(line, style: (i == 0 ? bold : const TextStyle()).copyWith(color: Shade.dark, height: 1.35)),
        ],
      ),
    );
    return Stack(
      key: _parts[_Part.glory],
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(painter: Land(k, divisions, division, rise: rise)),
          ),
        ),
        Tap(
          label: 'Glory. $glory',
          onTap: widget.onGlory,
          child: Column(
            children: [
              Container(
                height: top - 6,
                padding: EdgeInsets.fromLTRB(68, top - 56, 68, 0),
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width - 136),
                    child: Aside(
                      child: Text(
                        widget.title,
                        textAlign: TextAlign.center,
                        style: big(25, color: Shade.dark, height: 1),
                      ),
                    ),
                  ),
                ),
              ),
              if (large)
                SizedBox(
                  width: wide,
                  child: Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 16), child: words),
                ),
              SizedBox(
                key: _mark(context, Mode.glory),
                width: 390 * k,
                height: mountain * k,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (!large) Positioned(left: 16 - side, top: 6 * k, width: 142 * k + side - 16, child: words),
                    if ((worn, division) case ((final jersey, final emblem)?, final division?))
                      Positioned.fill(
                        child: Climber(
                          jersey,
                          emblem,
                          scale: k,
                          step: divisions - division,
                          count: divisions,
                          from: from == null || from > divisions ? null : divisions - from,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The rows of islands are [apart].
  Widget _immortal(BuildContext context, double k, double apart) {
    final WorldMap(:immortal, :regions, :rise) = widget;
    final large = largeText(context), columns = large ? 2 : 4;
    final words = [
      Text('Immortal', style: big(32, color: Tone.onNight)),
      Text(immortal, style: bold.copyWith(fontSize: 15, color: Tone.onNight)),
    ];
    return Column(
      key: _mark(context, Mode.immortal),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Tap(
          label: 'Immortal. $immortal',
          onTap: widget.onImmortal,
          child: Come(
            rise,
            1.9,
            2.3,
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, _over * k, 16, _under * k),
              child: large
                  ? Wrap(key: _parts[_Part.title], spacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: words)
                  : SizedBox(
                      key: _parts[_Part.title],
                      height: MediaQuery.textScalerOf(context).scale(_title),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(spacing: 10, children: words),
                      ),
                    ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 15 * k),
          child: Column(
            spacing: apart,
            children: [
              for (var i = 0; i < regions.length; i += columns)
                Row(
                  key: i == 0
                      ? _parts[_Part.upper]
                      : i == 4
                      ? _parts[_Part.lower]
                      : null,
                  children: [
                    for (var j = i; j < i + columns; j++) Expanded(child: j < regions.length ? _island(context, k, j) : const SizedBox()),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _island(BuildContext context, double k, int i) {
    final WorldMap(:regions, :rise, :onRegion) = widget;
    final r = regions[i], at = 1.5 + 0.06 * i;
    return Come(
      rise,
      at,
      at + 0.4,
      grows: true,
      child: Stir(
        Mode.immortal,
        i,
        regions.length,
        key: _mark(context, Mode.immortal, i),
        by: 9 * k,
        child: SizedBox(
          height: isle * k + MediaQuery.textScalerOf(context).scale(sign),
          child: Afloat(
            45.0 + 97 * (i % 4),
            80.0 + 110 * (i ~/ 4),
            child: Island(r.id, r.name, won: r.won, now: r.now, fresh: r.fresh, up: i.isOdd, onTap: () => onRegion(i)),
          ),
        ),
      ),
    );
  }

  Widget _friendly(BuildContext context, double k, double wide) {
    final WorldMap(:friendly, :teams, :rise) = widget;
    final island = KeyedSubtree(
      key: _parts[_Part.isle],
      child: FriendlyIsland(teams, key: _mark(context, Mode.friendly), rise: rise),
    );
    final words = Come(
      rise,
      2.2,
      2.6,
      child: Column(
        key: _mark(context, Mode.friendly, 0),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Friendly', style: big(32, color: Tone.onNight)),
          Text(friendly, style: bold.copyWith(fontSize: 15, color: Tone.onNight, height: 1.35)),
        ],
      ),
    );
    return Tap(
      label: 'Friendly. $friendly',
      onTap: widget.onFriendly,
      child: largeText(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(key: _parts[_Part.words], padding: const EdgeInsets.symmetric(horizontal: 16), child: words),
                island,
              ],
            )
          : SizedBox(
              height: _isle * k,
              child: Row(
                children: [
                  island,
                  // How a cup stands can take more lines than the island is high.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: wide - FriendlyIsland.wide * k - 12,
                      child: Align(alignment: Alignment.centerLeft, heightFactor: 1, child: words),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
