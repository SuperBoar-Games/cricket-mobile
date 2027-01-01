/// The Gullyverse: one franchise of your own that climbs the divisions of Glory and takes the crowns of Immortal. Its
/// tournaments are cups and open as such.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'cup_way.dart';
import 'franchise.dart';
import 'frame.dart';
import 'immortal.dart';
import 'legacy.dart';
import 'cup.dart';
import 'market.dart';
import 'map.dart' show Climber, Land, mountain;
import 'models.dart';
import 'motion.dart';
import 'scene.dart';
import 'seen.dart';
import 'theme.dart';
import 'verse.dart';
import 'verse_guide.dart';
import 'widgets.dart';

export 'verse.dart' show Verse;

class GullyversePage extends StatefulWidget {
  const GullyversePage({super.key, this.part = 0});

  /// What it begins with where it is opened by itself: 0 Glory, 1 Immortal, 2 Legacy.
  final int part;

  @override
  State<GullyversePage> createState() => _GullyversePageState();
}

class _GullyversePageState extends State<GullyversePage> with Asks, Verses {
  static const _says = 'Opening Gullyverse';

  /// The lines and buttons of the card below the mountain, at least.
  static const _foot = 162.0;

  @override
  Future<void> load() async {
    // The home page may have created the franchise.
    if (career?.franchise == null) career = Frame.of(context)?.mine.career ?? career;
    await super.load();
  }

  @override
  Widget build(BuildContext context) {
    final world = this.world, career = this.career;
    final chosen = Frame.of(context)?.chosen;
    final part = chosen?.part ?? widget.part;
    if (part == 1) return ScenePage(title: 'Immortal', body: _immortal(ask));
    final first = part == 2 ? 1 : 0;
    if (world == null || career == null) {
      if (error case final error?) {
        return ScenePage(
          title: 'Gullyverse',
          body: Beach(child: Blank(error, retry: load)),
        );
      }
      final large = largeText(context);
      return ScenePage.parts(key: ValueKey(chosen), first: first, {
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
        'Legacy': const Beach(afloat: true, child: Loading(_says, [Pale.list], scene: 26)),
      });
    }
    if (career.franchise == null) {
      return ScenePage(title: 'Glory', body: Beginning(world, found, ask));
    }
    // Chosen again, it begins at that part once more.
    return ScenePage.parts(key: ValueKey(chosen), first: first, {
      'Glory': _glory(verse),
      'Legacy': Coast(
        'gullyverse Legacy',
        refresh: ask,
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
      refresh: ask,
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
          _Running(now, enter)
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
            FilledButton(style: secondOnSand, onPressed: may ? found : null, child: const Text('Change the franchise')),
            on: may,
          ),
          if (!may) ...[const SizedBox(height: 6), Text(c.why('edit'), style: sandText)],
        ]),
        if (idle && !champions)
          SandPart('Champions League', aside: Text('${c.champions} registered'), [Text(c.why('enterChampions'), style: sandText)]),
        if (c.tournaments.any((t) => t.glory)) _Portal(c, key: ValueKey(c.glory?.cup)),
        if (f.finances case final finances?) Market(finances, v),
        if (f.squad.isNotEmpty) ...[
          const SizedBox(height: 14),
          SandCard([
            SandRow(
              'Glory squad',
              about: count(f.squad.length, 'player'),
              last: true,
              onTap: () => open<void>(context, GlorySquadPage(c)).ignore(),
            ),
          ]),
        ],
        _Ladder(w, f),
        ModeGuide.glory(w),
      ],
    );
  }

  /// The two ways to play Immortal, which need no answer to be told.
  Widget _immortal(Future<void> Function()? refresh) => Coast(
    'gullyverse Immortal',
    refresh: refresh,
    afloat: true,
    scene: (_, _) => const SizedBox(height: 26),
    sand: const [ImmortalChoice()],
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

/// The next season, which the squad goes into as it is.
class _Season extends StatelessWidget {
  const _Season(this.verse);
  final Verse verse;

  @override
  Widget build(BuildContext context) {
    final c = verse.career, may = c.can('enterSeason');
    return _Step(
      'Season ${c.franchise!.season}',
      [
        '${count(verse.world.divisionMatches, 'match', 'matches')} at home and away. Your squad carries over.',
        if (may)
          'Join the queue for your division. While waiting, you can fill the remaining places with computer teams.'
        else if (c.why('enterSeason').isNotEmpty)
          c.why('enterSeason'),
      ].join('\n'),
      buttons: [
        Go(
          'Join Glory',
          may
              ? () async {
                  final now = await verse.act('POST', 'season', {'keep': const <String>[], 'fill': false});
                  if (now.glory case final t?) verse.open(t.cup);
                }
              : null,
        ),
      ],
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting(this.verse);
  final Verse verse;

  @override
  Widget build(BuildContext context) {
    final c = verse.career, w = verse.world, f = c.franchise!;
    return _Step(
      'Waiting for the draw',
      [
        'Since ${whenMid(context, c.since!)}',
        if (!c.can('enterSeason') && c.why('enterSeason').isNotEmpty) c.why('enterSeason'),
      ].join('\n'),
      aside: '${c.waiting} of ${w.groupSize} managers',
      buttons: [
        Go(
          'Start with computer teams',
          !c.can('enterSeason')
              ? null
              : () async {
                  final now = await verse.act('POST', 'season', {
                    'keep': [
                      for (final p in f.squad)
                        if (p.kept) p.id,
                    ],
                    'fill': true,
                  });
                  if (now.glory case final t?) verse.open(t.cup);
                },
        ),
        Abreast([
          if (f.squad.isNotEmpty)
            Give(
              FilledButton(
                style: second,
                onPressed: () => open<void>(context, GlorySquadPage(c)).ignore(),
                child: const Text('View squad'),
              ),
            ),
          if (c.can('leaveSeason')) Go('Stop waiting', () => verse.act('DELETE', 'season'), primary: false),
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
          if (c.can('leaveChampions')) Go('Take the registration back', () => verse.act('DELETE', 'champions'), primary: false),
        ] else
          Go('Register', () => verse.act('POST', 'champions', {'now': false})),
      ],
    );
  }
}

/// The seasons so far, and the way into the parts of each.
class _Portal extends StatefulWidget {
  const _Portal(this.career, {super.key});
  final Career career;

  @override
  State<_Portal> createState() => _PortalState();
}

class _PortalState extends State<_Portal> {
  int? _chosen;

  @override
  Widget build(BuildContext context) {
    final seasons = [...widget.career.tournaments.where((t) => t.glory)];
    final t = seasons.where((t) => t.cup == (_chosen ?? widget.career.glory?.cup)).firstOrNull ?? seasons.first;
    SandRow way(String title, String about, Part part, {bool last = false, bool ownSquad = false}) => SandRow(
      title,
      about: about,
      last: last,
      onTap: () => open<void>(context, CupPage(CupLink(t.cup), part: part, ownSquad: ownSquad)).ignore(),
    );
    return SandPart('Manager portal', [
      const SizedBox(height: 4),
      Pick(t.cup, {for (final s in seasons) s.cup: s.name}, (cup) => setState(() => _chosen = cup), label: 'Glory season'),
      if (t.finishedAt != null) ...[
        const SizedBox(height: 10),
        Text(
          [if (t.champion) 'Champion', '${t.played} played', '${t.won} won', '${t.lost} lost', count(t.points, 'point')].join(' · '),
          style: sandText,
        ),
      ],
      const SizedBox(height: 4),
      way('Squad and home ground', 'Player profiles, fitness, ground records and finals', Part.squads, ownSquad: true),
      way('Match centre', 'Fixtures, sign-off, training and scorecards', Part.matches),
      way('Standings and progression', t.name, Part.table, last: true),
    ]);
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

/// The mountain of the home page, with the sky above it for [words]. It stands on the lower edge of its box, and the sea after it
/// runs over its foot.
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

  /// So much of the mountain is below the shoreline, and so much sky is above it.
  static const _under = 5.0, _sky = 56.0, _high = _sky + mountain - _under;

  /// Franchises whose shirt has climbed since the app was opened.
  static final _climbed = <String>{};

  @override
  Widget build(BuildContext context) {
    final f = franchise, before = from, large = largeText(context), widest = unitOf(room.width);
    final k = max(min(0.62, widest), min((room.height - foot) / _high, widest)), side = (room.width - 390 * k) / 2;
    // Beside the narrow top, above the lower peak on the left.
    final wide = side + 160 * k - 16;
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
                  bottom: -_under * k,
                  child: RepaintBoundary(child: CustomPaint(painter: Land(k, divisions, f?.division, sky: false))),
                ),
                if (!large)
                  Positioned(
                    left: 16,
                    top: 8 * k,
                    width: wide,
                    height: 130 * k,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.topLeft,
                      child: SizedBox(width: wide.clamp(150, 320), child: words),
                    ),
                  ),
                if (f != null)
                  Positioned(
                    left: side,
                    bottom: -_under * k,
                    width: 390 * k,
                    height: mountain * k,
                    child: ExcludeSemantics(
                      child: Climber(
                        f.jersey,
                        f.emblem,
                        scale: k,
                        step: divisions - f.division,
                        count: divisions,
                        // Read only when the shirt first comes: later it climbs from where it stands.
                        from: before != null && before <= divisions && _climbed.add('${f.name} ${f.division}') ? divisions - before : null,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
