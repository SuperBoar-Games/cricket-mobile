/// The Gullyverse: one franchise of your own that climbs the divisions of Glory and takes the crowns of Immortal. Its
/// tournaments are cups and open as such.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'franchise.dart';
import 'frame.dart';
import 'glory_club.dart';
import 'glory_operations.dart';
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
  GlorySection _clubSection = GlorySection.overview;
  final _gloryNavigation = GlobalKey();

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
      return ScenePage(title: 'Glory', body: Beginning(world, () => found(glory: true), ask));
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
    final desk = f.j['matchDesk'] as Json?;
    final next = switch (desk?['next']) {
      final Json data => MyFixture(data),
      _ => null,
    };
    final recent = (desk?['recent'] as List? ?? const []).cast<Json>().map(MyFixture.new);
    final last = c.tournaments.where((t) => t.kind == 'division' && t.finishedAt != null).firstOrNull;
    final championship = c.tournaments.where((entry) => entry.kind == 'champions').toList();
    final currentChampionship = championship.where((entry) => entry.cup == c.glory?.cup).firstOrNull;
    final idle = c.glory == null && c.since == null, champions = c.championsSince != null || c.can('enterChampions');
    void pick(GlorySection section) => setState(() => _clubSection = section);
    void showSection(GlorySection section) {
      pick(section);
      if (_gloryNavigation.currentContext case final navigation?) {
        Scrollable.ensureVisible(navigation, alignment: 0.12).ignore();
      }
    }

    void openFixture(MyFixture match) {
      if (match.match case final int id? when !match.over || match.scorecard) {
        openMatch(context, id);
      } else {
        open<void>(context, CupPage(CupLink(match.cup), fixture: match.id)).ignore();
      }
    }

    final Verse fixtures = (
      world: w,
      career: c,
      act: v.act,
      open: (cup) => open<void>(context, CupPage(CupLink(cup), part: Part.matches)).ignore(),
    );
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
            : next != null
            ? 250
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
          next == null ? _Running(now, fixtures.open) : _NextGloryMatch(next, () => openFixture(next))
        else if (c.since != null)
          _Waiting(fixtures)
        else if (c.championsSince == null)
          _Season(fixtures),
        if (idle && champions) _Champions(fixtures),
      ],
      sand: [
        GloryNavigation(_clubSection, pick, key: _gloryNavigation),
        const SizedBox(height: 12),
        if (_clubSection == GlorySection.overview) ...[
          if (c.tournaments.any((t) => t.glory)) _Portal(c, key: ValueKey(c.glory?.cup)),
          if (recent.isNotEmpty)
            SandPart('Recent results', [
              for (final match in recent) SandRow(match.against, about: match.text, onTap: () => openFixture(match)),
            ]),
          SandPart('Club at a glance', [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              runSpacing: 8,
              spacing: 16,
              children: [
                _GloryFact('Division', '${f.division}'),
                _GloryFact('Season', '${f.season}'),
                if (f.club case final club?) _GloryFact('Available to spend', shortMoney(club.available)),
              ],
            ),
            if (f.squad.isNotEmpty)
              SandRow('Review squad', about: count(f.squad.length, 'player'), onTap: () => showSection(GlorySection.players)),
            if (f.finances != null || f.j['exchange'] != null)
              SandRow(
                'Scout the market',
                about: f.club?.played == false ? 'Browse before your first match' : 'Bids, transfers and loans',
                onTap: () => showSection(GlorySection.market),
              ),
            if (f.club != null || f.j['operations'] != null)
              SandRow('Plan club upgrades', last: true, onTap: () => showSection(GlorySection.club)),
          ]),
          SandPart('Club identity', aside: Text(f.title), [
            Text(f.slogan, style: bold.copyWith(fontSize: 16)),
            Text('From ${w.region(f.region)?.name}, season ${f.season}', style: sandText),
            const SizedBox(height: 12),
            if (may)
              FilledButton(style: secondOnSand, onPressed: () => found(glory: true), child: const Text('Edit club details'))
            else
              Text(c.why('edit'), style: sandText),
          ]),
          if (currentChampionship != null) _ChampionsPath(currentChampionship),
          if (currentChampionship == null && !champions)
            SandPart('Champions League route', [
              Text(
                f.division > 1
                    ? 'Finish in the top ${w.up} to move up a division. In Division 1, the top ${w.up} qualify for the Champions League.'
                    : 'Finish in the top ${w.up} of Division 1 to qualify for the Champions League.',
                style: sandText,
              ),
              if (f.division == 1 && idle) Text(c.why('enterChampions'), style: sandText),
              SandRow('Division ladder and season history', last: true, onTap: () => showSection(GlorySection.history)),
            ]),
        ],
        if (_clubSection == GlorySection.players) ...[
          if (f.j['retirementWatch'] case final List watch when watch.isNotEmpty)
            SandPart('Retirement watch', [
              for (final player in watch.cast<Json>())
                SandRow(
                  player['name'],
                  about: player['finalSeason'] == true
                      ? 'Final playing season · retirement after season ${player['season']}'
                      : "${player['ifRetained'] == true ? 'If retained, retires' : 'Due to retire'} after season ${player['season']}",
                  arrow: false,
                ),
              Text('Plan a replacement through the academy or player market.', style: sandText),
            ]),
          if (f.squad.isNotEmpty)
            SandCard([
              SandRow(
                'Glory squad',
                about: count(f.squad.length, 'player'),
                last: true,
                onTap: () => open<void>(context, GlorySquadPage(c)).ignore(),
              ),
            ]),
          if (f.finances case final finances?)
            if (f.club case final club?) GloryClubManagement(club, finances, v, section: GlorySection.players),
          if (f.academy case final academy?) GloryAcademy(academy, v),
          if (f.finances == null && f.academy == null && f.j['exchange'] == null)
            SandPart('Recruitment', [Text('Recruitment details are unavailable for this club.', style: sandText)]),
        ],
        if (_clubSection == GlorySection.market) ...[
          if (f.club?.played == false)
            SandPart('Bidding opens after your first match', [
              Text('You can scout and watch players now.', style: sandText),
              if (next != null) Go('Open your match', () async => openFixture(next)),
            ]),
          if (f.finances case final finances?) Market(finances, v, club: f.club, refresh: ask),
          GloryOperationsCards(f, v, section: GlorySection.market),
          if (f.finances == null && f.j['exchange'] == null)
            SandPart('Player market', [Text('Recruitment details are unavailable for this club.', style: sandText)]),
        ],
        if (_clubSection == GlorySection.finances)
          if (f.finances != null && f.club != null)
            GloryClubManagement(f.club!, f.finances!, v, section: GlorySection.finances)
          else
            SandPart('Club finances', [Text('No club accounts are available yet.', style: sandText)]),
        if (_clubSection == GlorySection.club)
          LayoutBuilder(
            builder: (context, bounds) {
              final ground = <Widget>[
                if (f.finances case final finances?)
                  if (f.club case final club?) GloryClubManagement(club, finances, v, section: GlorySection.club),
                if (c.glory case final season?)
                  SandPart('Home ground', [
                    SandRow(
                      'Pitch and stadium',
                      about: f.ground,
                      last: true,
                      onTap: () => open<void>(context, CupPage(CupLink(season.cup), ownGround: true)).ignore(),
                    ),
                  ]),
              ];
              final hasOperations = f.j['operations'] != null;
              if (ground.isEmpty && !hasOperations) {
                return SandPart('Club management', [Text('Club management details are unavailable.', style: sandText)]);
              }
              final groundColumn = Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: ground);
              final clubOperations = GloryOperationsCards(f, v, section: GlorySection.club);
              if (ground.isEmpty) return clubOperations;
              if (!hasOperations) return groundColumn;
              if (bounds.maxWidth >= 760 && !largeText(context)) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    Expanded(child: groundColumn),
                    Expanded(child: clubOperations),
                  ],
                );
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [groundColumn, clubOperations]);
            },
          ),
        if (_clubSection == GlorySection.history) ...[
          if (championship.isNotEmpty)
            SandPart('Champions League record', [
              for (final entry in championship)
                SandRow(
                  _championsPhases[entry.j['phase']] ?? entry.name,
                  about: entry.champion
                      ? 'Champion'
                      : entry.rank == null
                      ? 'In progress'
                      : 'Place ${entry.rank} · ${entry.won} won',
                  onTap: () => fixtures.open(entry.cup),
                ),
            ]),
          if (c.tournaments.any((t) => t.glory)) _Portal(c, archive: true, key: ValueKey(c.glory?.cup)),
          GloryOperationsCards(f, v, section: GlorySection.history),
          _Ladder(w, f),
          ModeGuide.glory(w),
        ],
      ],
    );
  }

  /// The two ways to play Immortal, which need no answer to be told.
  Widget _immortal(Future<void> Function()? refresh) => Coast(
    'gullyverse Immortal',
    refresh: refresh,
    afloat: true,
    scene: (_, _) => const SizedBox(height: 26),
    sand: [ImmortalChoice(world, career)],
  );
}

// ---------- Glory ----------

/// What comes next, on the sea at the foot of the mountain.
class _Step extends StatelessWidget {
  const _Step(this.title, this.about, {this.aside, required this.buttons});
  final String title;
  final String? about, aside;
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
        const SizedBox(height: 12),
        for (final (i, b) in buttons.indexed) ...[if (i > 0) const SizedBox(height: 8), b],
      ],
    ),
  );
}

class _GloryFact extends StatelessWidget {
  const _GloryFact(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: .start,
    children: [
      Text(label, style: sandText),
      Text(value, style: big(21)),
    ],
  );
}

class _NextGloryMatch extends StatelessWidget {
  const _NextGloryMatch(this.match, this.open);
  final MyFixture match;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) => _Step(
    match.live ? 'Live match' : 'Next match',
    null,
    aside: 'Round ${match.round}',
    buttons: [
      if (match.rival case (final jersey, final emblem))
        Row(
          crossAxisAlignment: .start,
          spacing: 8,
          children: [
            _side(match.j['team']['name'] as String, match.jersey, match.emblem),
            Text('v', style: seaText),
            _side(match.against, jersey, emblem),
          ],
        )
      else
        Text(match.against, style: seaText),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        children: [
          Text(match.j['home'] == true ? 'Home' : 'Away', style: seaText),
          if (!match.live)
            if (match.startsAt case final at?) Text(whenMid(context, at), style: seaText),
        ],
      ),
      Give(FilledButton(onPressed: open, child: Text(match.live ? 'Go to the match' : 'Prepare for the match'))),
    ],
  );

  Widget _side(String name, String jersey, String emblem) => Expanded(
    child: Column(
      spacing: 4,
      children: [
        Shirt(jersey, emblem, size: 38),
        Text(name, textAlign: TextAlign.center, style: seaText),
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
          ? 'Your round is complete. View fixtures to check what comes next.'
          : t.played > 0
          ? 'Won ${t.won} of ${count(t.played, 'match', 'matches')}'
          : null,
      aside: over
          ? 'Next round'
          : t.status == 'playoffs'
          ? 'Playoffs'
          : 'Season in progress',
      buttons: [Give(FilledButton(onPressed: () => open(t.cup), child: const Text('View fixtures')))],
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
        '${count(verse.world.divisionMatches, 'match', 'matches')} at home and away. Your squad carries over into the league.',
        if (may)
          'Join the queue to find opponents, or fill open places with computer teams once you’re in.'
        else if (c.why('enterSeason').isNotEmpty)
          c.why('enterSeason'),
      ].join('\n'),
      buttons: [
        Go(
          'Join the season',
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
      'Finding opponents',
      [
        'Joined ${whenMid(context, c.since!)}. Start with computer teams if you’re ready to play.',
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
          if (c.can('leaveSeason')) Go('Leave the queue', () => verse.act('DELETE', 'season'), primary: false),
        ]),
      ],
    );
  }
}

const _championsPhases = {'qualifier': 'Qualifiers', 'group': 'Groups', 'quarter': 'Quarterfinals', 'semi': 'Semifinals', 'final': 'Final'};

class _ChampionsPath extends StatelessWidget {
  const _ChampionsPath(this.entry);
  final Tournament entry;

  @override
  Widget build(BuildContext context) {
    final phase = entry.j['phase'];
    final index = _championsPhases.keys.toList().indexOf(phase as String? ?? '');
    return SandPart('Champions League', aside: Text('Edition ${entry.cycle}'), [
      for (final (i, stage) in _championsPhases.entries.indexed)
        if (stage.key != 'qualifier' || phase == 'qualifier')
          SandRow(
            stage.value,
            about: i < index
                ? 'Complete'
                : i == index
                ? (entry.over ? 'Awaiting draw' : 'Current stage')
                : 'Ahead',
            arrow: false,
          ),
    ]);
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
      !in_
          ? 'You qualified from Division 1. Enter with your current squad.'
          : c.championsDrawAt == null
          ? 'Registered · at least ${w.championsLeast} clubs are needed for the draw.'
          : 'Automatic draw ${whenMid(context, c.championsDrawAt!)}',
      aside: '${c.champions} registered',
      buttons: [
        if (in_) ...[
          Go('Start Champions League', c.champions < w.championsLeast ? null : () => verse.act('POST', 'champions', {'now': true})),
          if (c.can('leaveChampions')) Go('Withdraw registration', () => verse.act('DELETE', 'champions'), primary: false),
        ] else
          Go('Register for Champions League', () => verse.act('POST', 'champions', {'now': false})),
      ],
    );
  }
}

/// The seasons so far, and the way into the parts of each.
class _Portal extends StatefulWidget {
  const _Portal(this.career, {this.archive = false, super.key});
  final bool archive;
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
    return SandPart(widget.archive ? 'Season archive' : 'Manager portal', [
      const SizedBox(height: 4),
      Pick(t.cup, {for (final s in seasons) s.cup: s.name}, (cup) => setState(() => _chosen = cup), label: 'Glory season'),
      if (t.finishedAt != null) ...[
        const SizedBox(height: 10),
        Text(
          [if (t.champion) 'Champion', '${t.played} played', '${t.won} won', '${t.lost} lost', count(t.points, 'point')].join(', '),
          style: sandText,
        ),
      ],
      const SizedBox(height: 4),
      way('Team and home ground', 'Player profiles, fitness and home pitch', Part.squads, ownSquad: true),
      way('Fixtures and results', 'Pick your XI, set the bowling order or open a scorecard', Part.matches),
      way('League table', t.name, Part.table, last: true),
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
              ? Text('Your best', style: sandText)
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
