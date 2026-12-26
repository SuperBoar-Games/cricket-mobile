/// The Gullyverse: one franchise of your own that climbs the divisions of Glory and takes the crowns of Immortal. Its
/// tournaments are cups and open as such.
library;

import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'cup.dart';
import 'cup_way.dart';
import 'franchise.dart';
import 'frame.dart';
import 'game.dart' show lastName;
import 'legacy.dart';
import 'map.dart' show Tap;
import 'models.dart';
import 'motion.dart';
import 'players.dart';
import 'room.dart';
import 'scene.dart';
import 'scorecard.dart' show Swatch;
import 'sections.dart';
import 'session.dart';
import 'theme.dart';
import 'verse_guide.dart';
import 'widgets.dart';
import 'world.dart' show untouched;

/// What the pages share, and the way to change it: every change answers with the whole career.
typedef Verse = ({
  World world,
  Career career,
  Future<Career> Function(String method, String path, [Json? body]) act,
  void Function(int cup) open,
});

class GullyversePage extends StatefulWidget {
  const GullyversePage({super.key, this.part = 0});

  /// What it begins with where it is opened by itself: 0 Glory, 1 Immortal, 2 Legacy.
  final int part;

  @override
  State<GullyversePage> createState() => _GullyversePageState();
}

class _GullyversePageState extends State<GullyversePage> {
  late final _session = context.session;
  World? _world;
  Career? _career;
  String? _error;
  int _visit = -1, _asked = 0;

  @override
  void initState() {
    super.initState();
    _session.link.addListener(_back);
    _session.api.held.changed.addListener(_load);
  }

  static const _says = 'Opening the Gullyverse';

  /// The lines and buttons of the card below the mountain, at least.
  static const _foot = 162.0;

  @override
  void dispose() {
    _session.link.removeListener(_back);
    _session.api.held.changed.removeListener(_load);
    super.dispose();
  }

  void _back() {
    if (_error != null && !_session.link.offline) _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visit = Visit.of(context);
    if (visit == _visit) return;
    _visit = visit;
    // The home page may have created the franchise.
    if (_career?.franchise == null) {
      final mine = Frame.of(context)?.mine;
      _world ??= mine?.world;
      _career = mine?.career ?? _career;
    }
    _load();
  }

  Future<void> _load() async {
    try {
      await _ask(again: false);
    } on Exception catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _ask({bool again = true}) async {
    final asked = ++_asked;
    final world = _world ?? World(await _session.api.get('/v1/gullyverse/world'));
    final career = Career(await _session.api.get('/v1/gullyverse', again: again));
    if (!mounted || asked != _asked) return;
    setState(() {
      _world = world;
      _career = career;
      _error = null;
    });
  }

  Future<Career> _act(String method, String path, [Json? body]) async {
    final career = Career(await _session.api.call(method, '/v1/gullyverse/$path', body: body));
    _asked++;
    if (mounted) setState(() => _career = career);
    return career;
  }

  void _open(int cup) => open<void>(context, CupPage(CupLink(cup), room: _rooms(cup))).ignore();

  /// The cup as the home page follows it already.
  Room? _rooms(int cup) => Frame.of(context)?.mine.rooms[cup];

  void _edit() => open<void>(context, FranchisePage(_world!, (body) => _act('PUT', 'franchise', body), own: _career!.franchise));

  @override
  Widget build(BuildContext context) {
    final world = _world, career = _career;
    final chosen = Frame.of(context)?.chosen;
    if (world == null || career == null) {
      if (_error case final error?) {
        return ScenePage(
          title: 'Gullyverse',
          body: Beach(child: Blank(error, retry: _load)),
        );
      }
      final large = largeText(context);
      return ScenePage.parts(key: ValueKey(chosen), first: chosen?.part ?? widget.part, {
        // The mountain and the islands need no answer.
        'Glory': Coast(
          'gullyverse Glory',
          refresh: null,
          scene: (_, room) => ExcludeSemantics(
            excluding: !large,
            child: Mountain(
              room,
              0,
              foot: _foot,
              // With large words the mountain fills the page, and what is said stands above it.
              words: large ? Stack(children: [_words('', ''), Late((_, beat) => LoadingWords(_says, beat))]) : const SizedBox(),
            ),
          ),
          sea: [
            SizedBox(height: 120, child: Loading.part(large ? '' : _says, const [Pale.cards])),
          ],
        ),
        'Immortal': _islands(
          const OnSea(
            child: Stack(
              children: [
                Opacity(opacity: 0, child: NightBar('', '')),
                Positioned.fill(child: Loading.part(_says, [Pale.cards])),
              ],
            ),
          ),
          (room) => IgnorePointer(
            child: ExcludeSemantics(child: SeaChart(room, [for (final r in untouched) (id: r.id, name: r.name)], null, (_) {})),
          ),
          const SizedBox(height: 400),
        ),
        'Legacy': const Beach(afloat: true, child: Loading(_says, [Pale.list], scene: 26)),
      });
    }
    if (career.franchise == null) return ScenePage(title: 'Gullyverse', body: Beginning(world, _edit, _ask));
    final verse = (world: world, career: career, act: _act, open: _open);
    // Chosen again, it begins at that part once more.
    return ScenePage.parts(key: ValueKey(chosen), first: chosen?.part ?? widget.part, {
      'Glory': _glory(verse),
      'Immortal': _immortal(verse),
      'Legacy': Coast(
        'gullyverse Legacy',
        refresh: _ask,
        afloat: true,
        scene: (_, _) => const SizedBox(height: 26),
        sand: legacy(context, verse),
      ),
    });
  }

  static Widget _words(String name, String about) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 3,
    children: [
      Text(name, style: big(25, height: 1.02)),
      Text(about, style: const TextStyle(fontSize: 14, height: 1.3)),
    ],
  );

  Widget _glory(Verse v) {
    final w = v.world, c = v.career, f = c.franchise!, may = c.can('edit');
    final last = c.tournaments.where((t) => t.kind == 'division' && t.finishedAt != null).firstOrNull;
    final idle = c.glory == null && c.since == null, champions = c.championsSince != null || c.can('enterChampions');
    return Coast(
      'gullyverse Glory',
      refresh: _ask,
      scene: (_, room) => Mountain(
        room,
        w.divisions.length,
        // The lines and buttons of the cards below.
        foot: c.since != null || idle && c.championsSince != null
            ? 216
            : c.glory?.status == 'finished'
            ? 184
            : _foot,
        franchise: f,
        from: last?.division,
        words: _words(
          f.name,
          f.division == 1
              ? 'The top ${w.up} of ${w.groupSize} qualify for the Champions League'
              : 'The top ${w.up} of ${w.groupSize} go up',
        ),
      ),
      sea: [
        if (c.glory case final now?)
          _Running(now, _open)
        else if (c.since != null)
          _Waiting(v)
        else if (c.championsSince == null)
          _Season(v),
        if (idle && champions) _Champions(v),
      ],
      sand: [
        SandPart(f.title, [
          Text(f.slogan, style: bold.copyWith(fontSize: 16)),
          Text('From ${w.region(f.region)?.name}, season ${f.season}', style: sandText),
          const SizedBox(height: 12),
          Give(
            FilledButton(style: secondOnSand, onPressed: may ? _edit : null, child: const Text('Change the franchise')),
            on: may,
          ),
          if (!may) ...[const SizedBox(height: 6), Text(c.why('edit'), style: sandText)],
        ]),
        if (idle && !champions)
          SandPart('Champions League', aside: Text('${c.champions} registered'), [Text(c.why('enterChampions'), style: sandText)]),
        _Ladder(w, f),
        ModeGuide.glory(w),
      ],
    );
  }

  Widget _immortal(Verse v) => Builder(
    builder: (context) {
      final c = v.career, regions = v.world.regions, crowns = '${c.crowns.length} of ${count(regions.length, 'crown')}';
      void visit(Region? r) => open<int>(context, RegionPage(v, r)).then((cup) => cup == null || !mounted ? null : _open(cup)).ignore();
      final bar = switch (c.immortal) {
        final now? => NightBar(
          now.name,
          [?levels[now.difficulty], crowns].join(', '),
          button: now.status == 'auction' ? 'To the auction' : 'Open',
          onTap: () => _open(now.cup),
        ),
        _ when c.crowns.length == regions.length => NightBar(
          crowns,
          c.wonLast ? 'Every legend beaten' : 'Every region is yours',
          button: 'Immortality',
          onTap: () => visit(null),
        ),
        _ => NightBar(crowns, 'Choose a region'),
      };
      return _islands(
        bar,
        (room) => SeaChart(room, [for (final r in regions) (id: r.id, name: r.name)], c, (i) => visit(i == null ? null : regions[i])),
        ModeGuide.immortal(v.world),
        refresh: _ask,
      );
    },
  );

  static Widget _islands(Widget bar, Widget Function(Size room) chart, Widget sand, {Future<void> Function()? refresh}) => Builder(
    builder: (context) {
      // Large words need the room that a floating bar would take.
      final large = largeText(context);
      return Floating(
        bar: large ? null : bar,
        child: Coast(
          'gullyverse Immortal',
          refresh: refresh,
          afloat: true,
          scene: (_, room) => Column(
            children: [
              if (large) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: bar),
              chart(room),
            ],
          ),
          sand: [sand],
        ),
      );
    },
  );
}

// ---------- Glory ----------

/// What comes next, on the sea at the foot of the mountain.
class _Step extends StatelessWidget {
  const _Step(this.title, this.about, {this.aside, this.way, required this.buttons});
  final String title;
  final String? about, aside;
  final CupWay? way;
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => Night(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            Text(title, style: big(21, color: Shade.cream)),
            if (aside != null) Text(aside!, style: seaText),
          ],
        ),
        if (about != null) ...[const SizedBox(height: 3), Text(about!, style: seaText)],
        if (way != null) ...[const SizedBox(height: 10), way!],
        const SizedBox(height: 12),
        for (final (i, b) in buttons.indexed) ...[if (i > 0) const SizedBox(height: 8), b],
      ],
    ),
  );
}

/// The tournament of the season under way.
class _Running extends StatelessWidget {
  const _Running(this.tournament, this.open);
  final Tournament tournament;
  final void Function(int cup) open;

  @override
  Widget build(BuildContext context) {
    final t = tournament, over = t.status == 'finished';
    return _Step(
      t.name,
      over
          ? 'You are through. The next round waits for the others.'
          : t.played > 0
          ? 'Won ${t.won} of ${count(t.played, 'match', 'matches')}'
          : null,
      aside: over ? 'Next round' : null,
      way: over ? null : CupWay(t.status, night: true),
      buttons: [
        Give(FilledButton(onPressed: () => open(t.cup), child: Text(t.status == 'auction' ? 'To the auction' : 'Open the tournament'))),
      ],
    );
  }
}

/// The next season: who stays, and whether to wait for others.
class _Season extends StatelessWidget {
  const _Season(this.verse);
  final Verse verse;

  @override
  Widget build(BuildContext context) {
    final w = verse.world, f = verse.career.franchise!, squad = f.squad;
    if (squad.isEmpty) {
      return _Step(
        'Season ${f.season} starts with an auction',
        '${shortMoney(w.purse)} for ${w.squadLeast} to ${w.squadMost} players, then ${count(w.divisionMatches, 'match', 'matches')}',
        buttons: [Enter(verse, () => const [])],
      );
    }
    return _Step(
      'Season ${f.season}',
      '${count(squad.length, 'player')} from last season',
      buttons: [Give(FilledButton(onPressed: () => _keep(context, verse), child: const Text('Choose who stays')))],
    );
  }
}

void _keep(BuildContext context, Verse verse) =>
    open<int>(context, KeepPage(verse)).then((cup) => cup == null ? null : verse.open(cup)).ignore();

/// The two ways into a season. [keep] says who stays at the time of the tap; [close] is told the cup when it begins at once.
class Enter extends StatelessWidget {
  const Enter(this.verse, this.keep, {super.key, this.close});
  final Verse verse;
  final List<String> Function() keep;
  final void Function(int? cup)? close;

  Future<void> _enter(BuildContext context, bool fill) async {
    final cup = (await verse.act('POST', 'season', {'keep': keep(), 'fill': fill})).glory?.cup;
    if (!context.mounted) return;
    if (close != null) {
      close!(cup);
    } else if (cup != null) {
      verse.open(cup);
    }
  }

  @override
  Widget build(BuildContext context) => Abreast(
    wide: const [11, 13],
    [Go('Start now', () => _enter(context, true)), Go('Wait for managers', () => _enter(context, false), primary: false)],
  );
}

class _Waiting extends StatelessWidget {
  const _Waiting(this.verse);
  final Verse verse;

  @override
  Widget build(BuildContext context) {
    final c = verse.career, w = verse.world, f = c.franchise!;
    return _Step(
      'Waiting for the draw',
      'Since ${whenMid(context, c.since!)}',
      aside: '${c.waiting} of ${w.groupSize} managers',
      buttons: [
        Go('Start with computer teams', () async {
          final now = await verse.act('POST', 'season', {
            'keep': [
              for (final p in f.squad)
                if (p.kept) p.id,
            ],
            'fill': true,
          });
          if (now.glory case final t?) verse.open(t.cup);
        }),
        Abreast([
          if (f.squad.isNotEmpty)
            Give(FilledButton(style: second, onPressed: () => _keep(context, verse), child: const Text('Change who stays'))),
          Go('Stop waiting', () => verse.act('DELETE', 'season'), primary: false),
        ]),
      ],
    );
  }
}

/// The Champions League for somebody who has qualified.
class _Champions extends StatelessWidget {
  const _Champions(this.verse);
  final Verse verse;

  @override
  Widget build(BuildContext context) {
    final c = verse.career, w = verse.world, in_ = c.championsSince != null;
    return _Step(
      'Champions League',
      in_ ? 'You are registered. It takes ${w.championsLeast} franchises.' : 'You have qualified.',
      aside: '${c.champions} registered',
      buttons: [
        if (in_) ...[
          Go('Draw now', c.champions < w.championsLeast ? null : () => verse.act('POST', 'champions', {'now': true})),
          Go('Take the registration back', () => verse.act('DELETE', 'champions'), primary: false),
        ] else
          Go('Register', () => verse.act('POST', 'champions', {'now': false})),
      ],
    );
  }
}

/// All divisions, the first on top, with your place among them.
class _Ladder extends StatelessWidget {
  const _Ladder(this.world, this.franchise);
  final World world;
  final Franchise franchise;

  @override
  Widget build(BuildContext context) {
    final w = world, f = franchise, wide = MediaQuery.textScalerOf(context).scale(24);
    return SandPart('Divisions', [
      for (final (i, name) in w.divisions.indexed)
        SandRow(
          name,
          lead: SizedBox(
            width: wide,
            child: Text('${i + 1}', style: big(20)),
          ),
          end: i + 1 == f.division
              ? Shirt(f.jersey, f.emblem, size: 34)
              : i + 1 == f.bestDivision
              ? const Text('Your best', style: sandText)
              : null,
          own: i + 1 == f.division,
          last: i + 2 == f.division || i + 1 == w.divisions.length,
        ),
    ]);
  }
}

/// The mountain with a place for each division on the way up, and your shirt at yours. It stands on the lower edge of its
/// box, and runs on a little below it. In units, from the point of the flag down.
class Mountain extends StatelessWidget {
  const Mountain(this.room, this.divisions, {super.key, required this.foot, this.franchise, this.from, required this.words});
  final Size room;
  final int divisions;

  /// About how high the next step below it is, in pixels, which stays in sight with it where there is room.
  final double foot;
  final Franchise? franchise;

  /// The division from which the shirt climbs, or comes down, the first time it is seen.
  final int? from;

  /// Stands in the sky beside the mountain, or above it when it is large.
  final Widget words;

  static const _high = 544.0;

  static double high(Size room, double foot) {
    final widest = unitOf(room.width);
    return _high * max(min(0.62, widest), min((room.height - foot) / _high, widest));
  }

  /// From the foot to the top.
  static const _way = [
    Offset(70, 500), Offset(158, 468), Offset(92, 416), Offset(196, 380), Offset(118, 320), //
    Offset(214, 276), Offset(160, 218), Offset(236, 174), Offset(196, 118), Offset(238, 64),
  ];

  /// [step] of all, also between two of them.
  static Offset _on(double step, int count) {
    final at = (step * (_way.length - 1) / max(1, count - 1)).clamp(0, _way.length - 1).toDouble(), i = min(at.floor(), _way.length - 2);
    return Offset.lerp(_way[i], _way[i + 1], at - i)!;
  }

  @override
  Widget build(BuildContext context) {
    final f = franchise, large = largeText(context), k = Mountain.high(room, foot) / _high, side = (room.width - 390 * k) / 2;
    // Beside the narrow top there is more room than further down.
    final wide = k < 0.9 ? side + 178 * k - 16 : side + 196 * k - 16, high = k < 0.9 ? 200 * k : 92 * k;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (large) Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), child: words),
        Semantics(
          container: true,
          explicitChildNodes: true,
          image: true,
          label: f == null ? 'A mountain with $divisions divisions to climb' : 'Division ${f.division} of $divisions',
          child: SizedBox(
            height: _high * k,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: RepaintBoundary(child: CustomPaint(painter: _Rock(k, divisions, f?.division))),
                ),
                if (!large)
                  Positioned(
                    left: 16,
                    top: 24 * k,
                    width: wide,
                    height: high,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.topLeft,
                      child: SizedBox(width: wide.clamp(180, 320), child: words),
                    ),
                  ),
                if (f != null)
                  ExcludeSemantics(
                    // A larger sign would hide the shirt.
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: Builder(builder: (context) => _shirt(context, f, k, side)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _shirt(BuildContext context, Franchise f, double k, double side) {
    // Its sign lies over the lower end of the shirt, so that it does not hide the way it has come.
    final tall = 70.0 * k, high = tall + min(Sign.height(context), 19 * k), lowest = _high * k - 12 - high;
    Offset at(double step) {
      final on = _on(step, divisions), aside = max(0.0, step - divisions + 2);
      // At the top it stands beside the flag, and at the foot above the water.
      return Offset(side + (on.dx + 58 * aside) * k - 75, min((on.dy - 44 + 8 * aside) * k, lowest));
    }

    final goal = (divisions - f.division).toDouble(), begin = (divisions - (from ?? f.division)).toDouble();
    return Once(
      'glory ${f.division}',
      picture: 'assets/shirts/${f.jersey}.webp',
      duration: Duration(milliseconds: 500 + 500 * (goal - begin).abs().round().clamp(0, 3)),
      onStart: goal > begin ? () => context.session.playOnce('up', 'division ${f.division}') : null,
      builder: (_, climbed) => AnimatedBuilder(
        animation: climbed,
        child: RepaintBoundary(
          child: SizedBox(
            width: 150,
            height: high,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                Shirt(f.jersey, f.emblem, size: tall),
                Positioned(bottom: 0, child: Sign('Division ${f.division}', gold: true)),
              ],
            ),
          ),
        ),
        builder: (_, shirt) => Transform.translate(offset: at(begin + (goal - begin) * climbed.value), child: shirt),
      ),
    );
  }
}

class _Rock extends CustomPainter {
  const _Rock(this.scale, this.divisions, this.division);
  final double scale;
  final int divisions;

  /// Yours, or none.
  final int? division;

  static Path _shape(List<double> p) => Path()..addPolygon([for (var i = 0; i < p.length; i += 2) Offset(p[i], p[i + 1])], true);

  static final _hills = _shape(const [
    -160, 570, -60, 380, -10, 508, 40, 338, 96, 408, 150, 288, 210, 368, 300, 248, 352, 338, 400, 268, 450, 350, 480, 320, 640, 570, //
  ]);
  static final _front = _shape(const [-60, 568, 36, 388, 66, 416, 128, 266, 156, 286, 238, 40, 296, 174, 322, 154, 470, 568]);
  static final _shade = _shape(const [238, 40, 296, 174, 322, 154, 470, 568, 300, 568, 262, 428, 288, 338, 246, 248, 268, 168]);
  static final _light = _shape(const [36, 388, 66, 416, 40, 508, -20, 568, -60, 568]);
  static final _light2 = _shape(const [128, 266, 156, 286, 138, 368, 96, 338]);
  static final _snow = _shape(const [238, 40, 274, 123, 256, 136, 243, 114, 226, 138, 208, 130]);
  static final _flag = _shape(const [239, 18, 268, 26, 239, 35]);

  @override
  void paint(Canvas canvas, Size size) {
    final light = Paint()..color = const Color(0x8c94506a), wide = size.width / scale;
    canvas
      ..scale(scale)
      // The land goes on below the shoreline, but not beyond the page.
      ..clipRect(Rect.fromLTWH(0, 0, wide, 568))
      ..translate((wide - 390) / 2, 0)
      ..drawCircle(const Offset(330, 64), 40, Paint()..color = Shade.sun)
      ..drawPath(_hills, Paint()..color = Shade.hills)
      ..drawPath(
        _front,
        Paint()..shader = ui.Gradient.linear(const Offset(0, 40), const Offset(0, 568), const [Color(0xff8a4460), Color(0xff6d3350)]),
      )
      ..drawPath(_shade, Paint()..color = const Color(0xff54284a))
      ..drawPath(_light, light)
      ..drawPath(_light2, light)
      ..drawPath(_snow, Paint()..color = const Color(0xfffff4e0))
      ..drawLine(
        const Offset(238, 50),
        const Offset(238, 17),
        Paint()
          ..color = Shade.dark
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      )
      ..drawPath(_flag, Paint()..color = const Color(0xffc4352c));
    const pale = Color(0xfffbeccb);
    final own = division == null ? -1 : divisions - division!;
    final climbed = Paint()..color = Shade.gold, ahead = Paint()..color = pale.withValues(alpha: 0.7);
    for (var i = 1; i < divisions; i++) {
      final a = Mountain._on(i - 1.0, divisions), b = Mountain._on(i.toDouble(), divisions), n = (b - a).distance ~/ 9;
      for (var j = 1; j < n; j++) {
        canvas.drawCircle(Offset.lerp(a, b, j / n)!, i <= own ? 1.9 : 1.6, i <= own ? climbed : ahead);
      }
    }
    // On a small page the numbers stay 10 pixels high.
    final least = max(1.0, 0.7 / scale);
    for (var i = 0; i < divisions; i++) {
      if (i == own) continue;
      final at = Mountain._on(i.toDouble(), divisions), r = (i == divisions - 1 ? 15 : 13) * least, below = i < own;
      canvas
        ..drawCircle(at, r + 2, Paint()..color = pale)
        ..drawCircle(at, r, Paint()..color = below ? Shade.gold : Shade.dark);
      final number = TextPainter(
        text: TextSpan(
          text: '${divisions - i}',
          style: big(15 * least, color: below ? Shade.dark : Shade.cream),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      number
        ..paint(canvas, at - Offset(number.width / 2, number.height / 2))
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(_Rock old) => old.scale != scale || old.divisions != divisions || old.division != division;
}

/// Who stays for the next season. It closes with the cup when that begins at once.
class KeepPage extends StatefulWidget {
  const KeepPage(this.verse, {super.key});
  final Verse verse;

  @override
  State<KeepPage> createState() => _KeepPageState();
}

class _KeepPageState extends State<KeepPage> {
  late final _squad = widget.verse.career.franchise!.squad;
  late final _byPrice = [..._squad]..sort((a, b) => b.price - a.price);
  late final _kept = {
    for (final p in _squad)
      if (p.kept) p.id,
  };

  @override
  Widget build(BuildContext context) {
    final w = widget.verse.world;
    final spent = _costOf(_squad), all = _kept.length == _squad.length, across = largeText(context) ? 1 : 2;
    return ScenePage(
      title: 'Who stays',
      actions: const [],
      body: Footed(
        foot: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            // One line, whatever the size of the letters: the list needs the room.
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Row(
                spacing: 12,
                children: [
                  Expanded(child: Text('${_kept.length} of ${count(_squad.length, 'player')} stay', style: bold)),
                  Text('${shortMoney(w.purse - spent)} left', style: big(22)),
                ],
              ),
            ),
            _Purse(w.purse, [for (final (kind, _) in Player.kinds.indexed) _costOf(_squad.where((p) => p.kind == kind))]),
            Enter(
              widget.verse,
              () => [
                for (final p in _squad)
                  if (_kept.contains(p.id)) p.id,
              ],
              close: (cup) => Navigator.pop(context, cup),
            ),
          ],
        ),
        child: SandList('keep', [
          RowCard([
            SandMore('Between two seasons', last: true, [
              Text(
                'Players get back three quarters of the fitness they lack, and injuries heal by four matches. Form, confidence and training '
                'stay.\nWhen you start now, computer teams take the free places. Or you wait until ${w.groupSize} managers are here.',
                style: sandText.copyWith(fontSize: 15),
              ),
            ]),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: FilledButton(
              style: Around.of(context).second,
              onPressed: () => setState(() => all ? _kept.clear() : _kept.addAll(_squad.map((p) => p.id))),
              child: Text(all ? 'Release all' : 'Keep all'),
            ),
          ),
          for (final (name, group) in groupsOf(_byPrice, Player.kinds, (p) => p.kind))
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                SandHead(name, aside: Swatch(_Purse.colours[group.first.kind], shortMoney(_costOf(group)))),
                for (var i = 0; i < group.length; i += across)
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [for (final p in group.skip(i).take(across)) Expanded(child: _player(p))],
                    ),
                  ),
              ],
            ),
        ]),
      ),
    );
  }

  int _costOf(Iterable<Signed> players) => players.where((p) => _kept.contains(p.id)).fold(0, (n, p) => n + p.price);

  /// All of the card is the tick, but the shirt tells more about the player.
  Widget _player(Signed p) {
    final stays = _kept.contains(p.id), soft = sandText.copyWith(fontSize: 13, height: 1.25);
    final terms = p.contractLeft == 0 ? 'New contract' : '${count(p.contractLeft, 'season')} left';
    final more = [
      if (p.misses case final n? when n > 0) 'Misses ${count(n, 'match', 'matches')}',
      for (final MapEntry(:key, :value) in p.gains.entries) '${skillNames[key]} +$value',
    ];
    void change() => setState(() => stays ? _kept.remove(p.id) : _kept.add(p.id));
    return Give(
      DecoratedBox(
        decoration: stays ? SandCard.ground : BoxDecoration(color: const Color(0x66f5ead2), borderRadius: SandCard.ground.borderRadius),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              label: 'About ${p.name}',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showPlayer(context, p),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 10, 6, 10),
                  child: Center(
                    child: ExcludeSemantics(
                      child: Opacity(
                        opacity: stays ? 1 : 0.5,
                        child: ShirtBack(widget.verse.career.franchise!.jersey, size: 60, name: lastName(p.name), number: p.shirt),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Semantics(
                checked: stays,
                label: 'Keep ${[p.name, shortMoney(p.price), terms, ...more].join(', ')}',
                onTap: change,
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: change,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(0, 10, 8, 10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name, style: bold.copyWith(fontSize: 14.5, height: 1.2, color: Shade.dark)),
                        Row(
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(shortMoney(p.price), style: big(20, color: Shade.dark)),
                              ),
                            ),
                            IgnorePointer(
                              child: SizedBox.square(dimension: 30, child: Tick(stays, change, label: '')),
                            ),
                          ],
                        ),
                        for (final text in [terms, ...more]) Text(text, style: soft),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The money for a season as one bar: what those who stay take of it, by role, and what is left for the auction.
class _Purse extends StatelessWidget {
  const _Purse(this.whole, this.costs);
  final int whole;
  final List<int> costs;

  /// By [Player.kind]; the names of the roles on the page carry them too.
  static const colours = [Shade.gold, Color(0xffe8906b), Color(0xff6fb7c4), Color(0xffb98ac0), Color(0xffa9bf72)];

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Spent on those who stay: ${shortMoney(costs.fold(0, (n, c) => n + c))} of ${shortMoney(whole)}',
    child: ClipRRect(
      borderRadius: const BorderRadius.all(Radius.circular(7)),
      child: ColoredBox(
        color: const Color(0xff5d5060),
        child: SizedBox(
          height: 14,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, cost) in costs.indexed)
                if (cost > 0)
                  Expanded(
                    flex: cost,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colours[i],
                        border: const Border(right: BorderSide(color: Shade.dark, width: 2)),
                      ),
                    ),
                  ),
              Spacer(flex: max(1, whole - costs.fold(0, (n, c) => n + c))),
            ],
          ),
        ),
      ),
    ),
  );
}

// ---------- Immortal ----------

/// The sea with an island for each region in two columns, and below them, in the middle, the one of the last tournament. A
/// dotted wake joins the regions in the order in which their crowns were won, until all are, and a boat sails to the campaign
/// under way.
/// In units, from the horizon down.
class SeaChart extends StatelessWidget {
  const SeaChart(this.room, this.regions, this.career, this.visit, {super.key});
  final Size room;
  final List<({String id, String name})> regions;

  /// Null while it is on its way.
  final Career? career;

  /// Without the place of a region among the [regions] it is the last tournament.
  final void Function(int? region) visit;

  static const _least = 0.72;

  /// How far from the middle of an island its water ends.
  static const _shore = 66.0;

  /// From island to island through the open water between the columns. [middle] keeps two of them apart there.
  static Path _wake(Offset a, Offset b, double middle) {
    final up = (a.dy - b.dy).abs() < 40 ? 28 : 0;
    return Path()
      ..moveTo(a.dx, a.dy)
      ..cubicTo(middle, a.dy - up, middle, b.dy - up, b.dx, b.dy);
  }

  /// To a place in the open water beside the island [to].
  static Path _sail(Offset from, Offset to) {
    final (x, turn) = to.dx < 195
        ? (to.dx + 88, 40)
        : to.dx > 195
        ? (to.dx - 88, -40)
        : (to.dx + 94, 0);
    final down = to.dy - from.dy;
    return Path()
      ..moveTo(from.dx, from.dy)
      ..cubicTo(195, from.dy + (down.abs() < 40 ? -20 : 0.35 * down), x + turn, to.dy - (turn == 0 ? 60 : 0), x, to.dy);
  }

  @override
  Widget build(BuildContext context) {
    final c = career, now = c?.immortal, crowns = c?.crowns ?? const [], wonLast = c?.wonLast ?? false, sign = Sign.height(context);
    final widest = unitOf(room.width), apart = largeText(context) ? 131 + 1.7 * (sign - 24) / widest : 131;
    Offset region(int i) => Offset(i.isEven ? 102 : 289, 90.0 + apart * (i ~/ 2) + (i.isEven ? 0 : 28));
    final low = region(regions.length - 1).dy, last = Offset(195, low + (largeText(context) ? 150 : 88));
    // Every region is in sight at once, and the last tournament too where that costs little. When the islands would get too
    // small the chart scrolls.
    final all = (room.height - sign - 24) / (last.dy + 26), fit = all > 0.88 * widest ? all : room.height / (low + 54);
    final k = fit < _least ? widest : min(fit, widest), side = (room.width - 390 * k) / 2;

    final order = <int>[];
    for (final t in c?.tournaments.reversed ?? const <Never>[]) {
      final i = t.champion ? regions.indexWhere((r) => r.id == t.region) : -1;
      if (i >= 0 && !order.contains(i)) order.add(i);
    }
    final goal = now == null
        ? null
        : now.kind == 'immortality'
        ? last
        : region(max(0, regions.indexWhere((r) => r.id == now.region)));
    // The first campaign comes from beyond the horizon.
    final from = [for (final i in order) region(i)].where((p) => p != goal).lastOrNull;

    Widget place(Offset at, String name, Widget picture, {required bool won, required bool here, required VoidCallback onTap}) {
      return Positioned(
        left: side + (at.dx - 78) * k,
        top: (at.dy - 78) * k,
        width: 156 * k,
        height: 104 * k + sign,
        child: Tap(
          label: [name, if (won) 'crown won', if (here) 'campaign on now'].join(', '),
          onTap: onTap,
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              picture,
              Positioned(
                top: 104 * k,
                left: 0,
                right: 0,
                child: Center(
                  child: FittedBox(fit: BoxFit.scaleDown, child: Sign(name)),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 4,
                children: [
                  if (won && at != last) Crown(true, size: 48 * k),
                  if (here)
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Sign(now!.status == 'auction' ? 'Auction on now' : 'On now', gold: true),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      height: (last.dy + 26) * k + sign + 24,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            left: side,
            child: CustomPaint(
              painter: Dots([
                // All of them together would be a tangle.
                for (var i = 1; i < order.length && crowns.length < regions.length; i++)
                  ...dotsOn(_wake(region(order[i - 1]), region(order[i]), 195 + 22.0 * (i % 3 - 1)), from: _shore, to: _shore),
              ], k),
            ),
          ),
          if (goal != null)
            Positioned.fill(left: side, child: _Boat(now!.cup, _sail(from ?? const Offset(195, 0), goal), from == null ? 0 : _shore, k)),
          for (final (i, r) in regions.indexed)
            place(
              region(i),
              r.name,
              Positioned(
                top: 17 * k,
                child: Image.asset(
                  'assets/map/${r.id}.webp',
                  width: 132 * k,
                  height: 123 * k,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox(),
                ),
              ),
              won: crowns.contains(r.id),
              here: now?.region == r.id,
              onTap: () => visit(i),
            ),
          place(
            last,
            'Immortality',
            Positioned(
              top: 42 * k,
              child: SizedBox(
                width: 130 * k,
                height: 72 * k,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.topCenter,
                  children: [
                    const Positioned.fill(child: CustomPaint(painter: SandIsle())),
                    Positioned(
                      top: -10 * k,
                      child: Crown(wonLast, size: 58 * k),
                    ),
                  ],
                ),
              ),
            ),
            won: wonLast,
            here: now?.kind == 'immortality',
            onTap: () => visit(null),
          ),
        ],
      ),
    );
  }
}

/// The boat on its last leg, which it sails the first time it is seen, with its wake behind it.
class _Boat extends StatelessWidget {
  const _Boat(this.cup, this.way, this.from, this.scale);
  final int cup;
  final Path way;
  final double from, scale;

  @override
  Widget build(BuildContext context) {
    final leg = way.computeMetrics().first, begin = min(from, leg.length), wake = dotsOn(way, from: from, to: 24);
    Offset at(double t) => leg.getTangentForOffset(begin + (leg.length - begin) * t)!.position;
    return Once(
      'boat $cup',
      builder: (_, sailed) => Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(painter: Dots(wake, scale, grown: sailed)),
            ),
          ),
          AnimatedBuilder(
            animation: sailed,
            child: RepaintBoundary(
              child: CustomPaint(size: Size(30 * scale, 38 * scale), painter: const _Sails()),
            ),
            builder: (_, boat) => Transform.translate(offset: (at(sailed.value) - const Offset(15, 24)) * scale, child: boat),
          ),
        ],
      ),
    );
  }
}

/// In a box of 30 by 38.
class _Sails extends CustomPainter {
  const _Sails();

  static final _hull = Path()
    ..moveTo(0, 29)
    ..lineTo(30, 29)
    ..quadraticBezierTo(26, 38, 18, 38)
    ..lineTo(9, 38)
    ..quadraticBezierTo(2, 37, 0, 29)
    ..close();
  static final _main = Path()..addPolygon(const [Offset(16, 26), Offset(16, 1), Offset(1, 26)], true);
  static final _jib = Path()..addPolygon(const [Offset(19, 26), Offset(19, 7), Offset(29, 26)], true);

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..scale(size.width / 30)
    ..drawPath(_hull, Paint()..color = Shade.dark)
    ..drawPath(_main, Paint()..color = Shade.cream)
    ..drawPath(_jib, Paint()..color = Shade.gold);

  @override
  bool shouldRepaint(_Sails old) => false;
}

/// A region and its legendary franchise, or the last tournament without a [region]. It closes with the cup of the new campaign.
class RegionPage extends StatefulWidget {
  const RegionPage(this.verse, this.region, {super.key});
  final Verse verse;
  final Region? region;

  @override
  State<RegionPage> createState() => _RegionPageState();
}

class _RegionPageState extends State<RegionPage> {
  late String _level = widget.verse.world.difficulties.first;

  Future<void> _begin() async {
    final career = await widget.verse.act('POST', 'campaigns', {'region': widget.region?.id, 'difficulty': _level});
    if (mounted) Navigator.pop(context, career.immortal?.cup);
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.verse, r = widget.region, c = v.career, act = r == null ? 'enterImmortality' : 'enterCampaign', may = c.can(act);
    return ScenePage(
      title: r?.tournament ?? 'Immortality',
      bar: Night(
        floats: true,
        padding: const EdgeInsets.all(10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            if (!may) Text(c.why(act), textAlign: TextAlign.center, style: seaText),
            Go('Begin the campaign', may ? _begin : null),
          ],
        ),
      ),
      body: OpenSea(
        child: Builder(
          builder: (context) => CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // The island takes what the sand leaves, and on a small page this much.
                    Expanded(child: SizedBox(height: 180, child: _Isle(r, r == null ? c.wonLast : c.crowns.contains(r.id)))),
                    OnSand(
                      child: Shore(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(16, 18, 16, 8 + MediaQuery.paddingOf(context).bottom),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _sand(context)),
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

  List<Widget> _sand(BuildContext context) {
    final w = widget.verse.world, r = widget.region, matches = r == null ? w.lastMatches : w.regionMatches;
    final about = 'About ${r?.name ?? 'Immortality'}';
    return [
      Semantics(
        header: true,
        child: Text(r?.champion ?? 'All legends at once', style: big(31, color: Shade.dark, height: 1)),
      ),
      const SizedBox(height: 4),
      Text(r == null ? 'The last tournament' : 'Led by ${r.manager}', style: sandText.copyWith(fontSize: 15)),
      const SizedBox(height: 14),
      SandCard([
        const SizedBox(height: 4),
        Tiles([
          if (r != null) ...[
            (CustomPaint(size: const Size.square(30), painter: PitchMark(r.pitch)), pitches[r.pitch]!.$1),
            (Art(_strength(r).$1, size: 30, color: Shade.dark), _strength(r).$2),
          ] else ...[
            (Tiles.number('${w.regions.length}'), 'Legends'),
            (Tiles.number(shortMoney(w.purse)), 'Purse'),
          ],
          (Tiles.number('$matches'), matches == 1 ? 'Match' : 'Matches'),
        ]),
        const SizedBox(height: 4),
        SandRow('Opponents', onTap: () => open<void>(context, _more('Opponents', _opponents(w, r)))),
        SandRow(about, last: true, onTap: () => open<void>(context, _more(about, _about(w, r, matches)))),
      ]),
      const SandHead('Difficulty'),
      // Side by side these names would stay small.
      largeText(context)
          ? Pick(_level, {for (final d in w.difficulties) d: levels[d] ?? d}, (d) => setState(() => _level = d))
          : Segments(
              [for (final d in w.difficulties) levels[d] ?? d],
              {w.difficulties.indexOf(_level)},
              (i) => setState(() => _level = w.difficulties[i]),
            ),
      const SizedBox(height: 8),
    ];
  }

  static Widget _more(String title, List<Widget> rows) => ScenePage(title: title, body: SandList(title, rows));

  static List<Widget> _opponents(World w, Region? r) => [
    const SizedBox(height: 8),
    SandCard([
      if (r == null)
        for (final x in w.regions) SandRow(x.champion, about: '${x.manager}, ${x.name}', last: x == w.regions.last)
      else
        for (final (i, name) in [r.champion, ...r.contenders].indexed)
          SandRow(name, about: i == 0 ? 'Legendary franchise' : null, last: i == r.contenders.length),
    ]),
  ];

  static List<Widget> _about(World w, Region? r, int matches) => [
    if (r != null)
      SandPart(r.champion, [
        Text(r.slogan, style: bold.copyWith(fontSize: 16)),
        const SizedBox(height: 2),
        Text('${cultureOf(r)}. ${r.history}', style: sandText),
        const SizedBox(height: 6),
        SandRow(r.manager, about: '${r.personality}. ${r.philosophy}.'),
        SandRow(pitches[r.pitch]!.$1, about: pitches[r.pitch]!.$2),
        Fetch('/v1/climates', instead: (_, error) => SandRow('Climate', about: error ?? 'Loading'), (_, answer, _) {
          final climate = (answer['climates'] as List).cast<Json>().where((x) => x['id'] == r.climate).firstOrNull;
          return SandRow(climate?['label'] ?? '', about: 'Climate');
        }),
        SandRow(r.crown, about: 'The crown you win here', last: true),
      ]),
    SandPart('The campaign', [
      Text(
        'You begin with an auction and an empty squad, then meet each opponent once: '
        '${count(matches, 'match', 'matches')}, and the playoffs for the best four.'
        '${r == null ? ' Win it, and nobody is left to beat.' : ''}',
        style: sandText,
      ),
    ]),
    const SandPart('Difficulty', [Text('Computer teams play better on a higher one. Their players stay the same.', style: sandText)]),
  ];
}

/// The server divides the two halves with a dot.
String cultureOf(Region r) => r.culture.replaceAll(' · ', ', ');

/// What the region is known for, with its icon: a short form of its culture.
(String, String) _strength(Region r) => switch (r.id) {
  'suryagarh' => ('Batter', 'Strong in batting'),
  'haritpur' => ('pace', 'Strong in swing'),
  'rudrakot' => ('pace', 'Strong in pace'),
  'mayavan' => ('spin', 'Strong in spin'),
  'neelapur' => ('Batter', 'Strong in chases'),
  'veerabad' => ('All-rounder', 'Strong all round'),
  'himadri' => ('Keeper', 'Strong discipline'),
  _ => ('All-rounder', r.culture.split(' · ').first),
};

/// The island of a region with its crown on top, as large as the water allows, or without a [region] the last crown on sand.
class _Isle extends StatelessWidget {
  const _Isle(this.region, this.won);
  final Region? region;
  final bool won;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 380),
      child: RepaintBoundary(
        child: SizedBox.expand(
          child: FittedBox(
            child: SizedBox(
              width: 240,
              height: 244,
              child: Stack(
                alignment: Alignment.topCenter,
                children: region == null
                    ? [
                        const Positioned(
                          top: 112,
                          width: 216,
                          height: 216 * SandIsle.ratio,
                          child: CustomPaint(painter: SandIsle()),
                        ),
                        Positioned(top: 42, child: Crown(won, size: 126)),
                      ]
                    : [
                        Positioned(
                          top: 32,
                          child: Image.asset(
                            'assets/map/${region!.id}.webp',
                            width: 212,
                            height: 198,
                            filterQuality: FilterQuality.medium,
                            semanticLabel: region!.name,
                            errorBuilder: (_, _, _) => const SizedBox(),
                          ),
                        ),
                        Positioned(top: 6, child: Crown(won, size: 76)),
                      ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Facts side by side, each a picture or a number over its name. When the words are large they stand below each other.
class Tiles extends StatelessWidget {
  const Tiles(this.facts, {super.key});
  final List<(Widget, String)> facts;

  static const _name = TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.3);

  static Widget number(String text) => Text(text, style: big(30, color: Shade.dark, height: 1));

  @override
  Widget build(BuildContext context) {
    final large = largeText(context);
    return Grid(
      columns: large ? 1 : facts.length,
      children: [
        for (final (sign, name) in facts)
          MergeSemantics(
            child: DecoratedBox(
              decoration: BoxDecoration(color: Shade.dark.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14)),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: large ? 10 : 16, horizontal: large ? 14 : 4),
                child: Flex(
                  direction: large ? Axis.horizontal : Axis.vertical,
                  spacing: large ? 14 : 8,
                  children: [
                    sign,
                    if (large)
                      Expanded(child: Text(name, style: _name))
                    else
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(name, maxLines: 1, style: _name),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The strip seen from one end, with what makes it that kind of pitch: cracks, grass, a ball that does a bit of everything,
/// or nothing at all. In a box of 30 by 30.
class PitchMark extends CustomPainter {
  const PitchMark(this.pitch);
  final String pitch;

  static final _edge = Path()..addPolygon(const [Offset(10, 3), Offset(20, 3), Offset(25, 27), Offset(5, 27)], true);
  static final _crack = Path()..addPolygon(const [Offset(14, 8), Offset(17, 13), Offset(13, 17), Offset(16, 22)], false);
  static final _grass = Path()
    ..moveTo(15, 21)
    ..lineTo(15, 11)
    ..moveTo(12.5, 21)
    ..lineTo(10.5, 14)
    ..moveTo(17.5, 21)
    ..lineTo(19.5, 14);

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = Shade.dark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..scale(size.width / 30)
      ..drawPath(_edge, line);
    line.strokeWidth = 2;
    switch (pitch) {
      case 'dry':
        canvas.drawPath(_crack, line);
      case 'green':
        canvas.drawPath(_grass, line);
      case 'sporting':
        canvas.drawCircle(const Offset(15, 16), 3.4, Paint()..color = Shade.dark);
    }
  }

  @override
  bool shouldRepaint(PitchMark old) => old.pitch != pitch;
}
