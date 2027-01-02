/// Immortal: the choice between Conquest and Dominion, the sea of each with its crowns and contests, and the page of a region or
/// of the last tournament.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'contest.dart';
import 'cup.dart' show pitches;
import 'immortal_playbook.dart';
import 'legacy.dart' show Crown, placeText;
import 'models.dart';
import 'motion.dart';
import 'scene.dart';
import 'sea_chart.dart';
import 'seen.dart';
import 'theme.dart';
import 'verse.dart';
import 'verse_guide.dart';
import 'widgets.dart';

/// On the sand: a card for each of the two.
class ImmortalChoice extends StatelessWidget {
  const ImmortalChoice(this.world, this.career, {super.key});

  /// Both null while they are on their way.
  final World? world;
  final Career? career;

  static const _modes = [
    (
      Contest.conquest,
      Icons.flag,
      'Play at your own pace against seven AI franchises.',
      'Win eight crowns to unlock the Immortality Tournament.',
    ),
    (
      Contest.dominion,
      Icons.emoji_events,
      'Face other managers in weekly regional championships.',
      'Win official crowns and return to defend them.',
    ),
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      const gap = 12.0;
      final wide = size.maxWidth >= 560 && !largeText(context);
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final (mode, icon, about, goal) in _modes)
            SizedBox(
              width: wide ? (size.maxWidth - gap) / 2 : size.maxWidth,
              child: SandCard([
                Row(
                  spacing: gap,
                  children: [
                    Disc(Icon(icon)),
                    Expanded(child: Text(mode.label, style: big(23))),
                    if ((world, career) case (final w?, final c?))
                      Text('${c.crownsOf(mode).length} of ${w.regions.length} crowns', style: sandText),
                  ],
                ),
                const SizedBox(height: gap),
                _Islands(world?.regions ?? const [], career?.crownsOf(mode) ?? const []),
                const SizedBox(height: gap),
                Text(about, style: bold.copyWith(fontSize: 15)),
                Text(goal, style: sandText.copyWith(fontSize: 15)),
                const SizedBox(height: gap),
                Give(FilledButton(onPressed: () => open<void>(context, ImmortalPage(mode)).ignore(), child: Text('Explore ${mode.label}'))),
              ]),
            ),
          SizedBox(width: size.maxWidth, child: const _Hall()),
        ],
      );
    },
  );
}

/// The islands of the regions in their sea, with a crown on those won.
class _Islands extends StatelessWidget {
  const _Islands(this.regions, this.won);

  /// None while they are on their way: the sea keeps their place.
  final List<Region> regions;
  final List<String> won;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = largeText(context) ? 2 : 4, each = (box.maxWidth - 16 - 8 * (columns - 1)) / columns;
      final wide = min(each, 76.0), high = wide * 198 / 212 + 10;
      const name = TextStyle(fontSize: 12.5, height: 1.3, fontWeight: FontWeight.w600, color: Shade.cream);
      Widget island(Region? r) => MergeSemantics(
        child: Column(
          children: [
            SizedBox(
              width: wide,
              height: high,
              child: r == null
                  ? null
                  : Stack(
                      alignment: Alignment.topCenter,
                      children: [
                        Positioned(
                          top: 10,
                          child: ExcludeSemantics(
                            child: Image.asset(
                              'assets/map/${r.id}.webp',
                              width: wide,
                              filterQuality: FilterQuality.medium,
                              errorBuilder: (_, _, _) => const SizedBox(),
                            ),
                          ),
                        ),
                        if (won.contains(r.id)) Crown(true, size: wide * 0.42),
                      ],
                    ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(r?.name ?? '', style: name),
            ),
          ],
        ),
      );
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: Shade.seas),
          borderRadius: const BorderRadius.all(Radius.circular(14)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 10),
          child: Grid(columns: columns, children: [for (var i = 0; i < 8; i++) island(regions.elementAtOrNull(i))]),
        ),
      );
    },
  );
}

/// The crowns of one of the two in a row, those to come in outline.
class _CrownRow extends StatelessWidget {
  const _CrownRow(this.title, this.regions, this.won);
  final String title;
  final List<Region> regions;
  final List<String> won;

  @override
  Widget build(BuildContext context) => Night(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: big(21, color: Shade.cream)),
              ),
            ),
            Text('${won.length} of ${regions.length}', style: seaText),
          ],
        ),
        ExcludeSemantics(
          child: LayoutBuilder(
            builder: (_, box) => Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [for (final r in regions) Crown(won.contains(r.id), size: min(60, box.maxWidth / regions.length - 5))],
            ),
          ),
        ),
      ],
    ),
  );
}

/// A page of the career that stands by itself. While there is nothing to show it says why.
Widget _awaited(String title, String? error, VoidCallback again) => ScenePage(
  title: title,
  body: Beach(
    afloat: true,
    child: error == null ? const Loading('Opening Gullyverse', [Pale.cards], scene: 180) : Blank(error, retry: again),
  ),
);

/// The sea of one of the two, with its islands.
class ImmortalPage extends StatefulWidget {
  const ImmortalPage(this.mode, {super.key});
  final Contest mode;

  @override
  State<ImmortalPage> createState() => _ImmortalPageState();
}

class _ImmortalPageState extends State<ImmortalPage> with Asks, Verses {
  @override
  Widget build(BuildContext context) {
    final w = world, c = career, mode = widget.mode, title = mode.label;
    if (w == null || c == null) return _awaited(title, error, load);
    final dominion = mode == .dominion, active = [...c.of(mode).where((t) => !t.over)];
    return ScenePage(
      title: title,
      body: Coast(
        'immortal ${mode.name}',
        refresh: ask,
        afloat: true,
        scene: (context, room) => SeaChart(
          room,
          [for (final r in w.regions) (id: r.id, name: r.name)],
          c,
          mode,
          (i) => open<void>(context, RegionPage(mode, i == null ? null : w.regions[i].id)).ignore(),
        ),
        sand: [
          const SizedBox(height: 14),
          _CrownRow(dominion ? 'Official regions won' : 'Your crowns', w.regions, c.crownsOf(mode)),
          RegionalPlaybooks([for (final r in w.regions) (id: r.id, name: r.name)], dominion: dominion),
          ModeGuide.immortal(w),
          if (active.isNotEmpty) ContestList('Your Immortal contests', active, enter),
          if (!dominion) const _Hall(),
          if (c.franchise == null) ...[
            const SizedBox(height: 16),
            Give(FilledButton(onPressed: found, child: const Text('Create franchise'))),
          ],
        ],
      ),
    );
  }
}

/// Contests that are still on, each with the way in.
class ContestList extends StatelessWidget {
  const ContestList(this.title, this.contests, this.enter, {super.key});
  final String title;
  final List<Tournament> contests;
  final void Function(int cup) enter;

  @override
  Widget build(BuildContext context) => SandPart(title, [
    for (final t in contests) SandRow(t.name, about: 'Open contest', last: t == contests.last, onTap: () => enter(t.cup)),
  ]);
}

/// Those who have won the last tournament of Conquest.
class _Hall extends StatelessWidget {
  const _Hall();

  @override
  Widget build(BuildContext context) => Fetch(
    '/v1/gullyverse/immortals',
    instead: (_, error) => SandPart('Hall of Fame', [Text(error ?? 'Loading championship records…', style: sandText)]),
    (context, answer, _) {
      final champions = (answer['champions'] as List).cast<Json>();
      return SandPart('Hall of Fame', [
        if (champions.isEmpty)
          Text('The first franchise to win the Immortality Tournament will appear here.', style: sandText)
        else
          for (final c in champions)
            SandMore(
              c['franchise'],
              name: 'immortal ${c['date']} ${c['franchise']}',
              lead: Shirt(c['jersey'], c['emblem'], size: 40),
              last: c == champions.last,
              [
                SandRow(
                  c['manager'],
                  about: c['slogan'],
                  end: Text(dayText(context, DateTime.parse(c['date']).toLocal()), style: sandText),
                ),
                SandRow('Regional crowns', end: Text('8 / 8', style: big(18))),
                SandRow('Tournament record', about: '${count(c['won'], 'win')} in ${count(c['played'], 'match', 'matches')}'),
                if (c['final'] case final String told? when told.isNotEmpty) SandRow('Grand final', about: told),
                SandRow('Winning squad', about: (c['squad'] as List).join(', '), last: true),
              ],
            ),
      ]);
    },
  );
}

// ---------- One region ----------

/// Closes what lies on the page of a region, or opens that page where the way did not lead over it: for a contest that is no more.
void leaveContest(NavigatorState navigator, Contest mode, String? region) {
  var there = false;
  navigator.popUntil((route) => (there = route.settings.arguments is RegionPage) || route.isFirst);
  if (!there) navigator.push(Turn<void>.of(RegionPage(mode, region))).ignore();
}

/// A region with its Immortal franchise, or the last tournament without a [region].
class RegionPage extends StatefulWidget {
  const RegionPage(this.mode, this.region, {super.key});
  final Contest mode;
  final String? region;

  @override
  State<RegionPage> createState() => _RegionPageState();
}

class _RegionPageState extends State<RegionPage> with Asks, Verses {
  Contest get _mode => widget.mode;
  bool get _dominion => _mode == .dominion;
  String get _last => '${_mode.last} Tournament';

  /// The campaign or the last tournament that is on now.
  int? _on(Career c) =>
      (_dominion && widget.region == null ? c.finale?.cup : null) ??
      c.of(_mode).where((t) => !t.over && (widget.region == null ? t.kind == 'immortality' : t.region == widget.region)).firstOrNull?.cup;

  /// Asks for the name and the colours of this contest first. [method] is 'auction' or 'draft' in a region.
  Future<void> _enter(String submit, {String? method}) async {
    final region = world!.region(widget.region);
    final cup = await open<int>(
      context,
      EntryPage(
        career!.franchise!,
        title: region?.tournament ?? _last,
        submit: submit,
        save: (entry) async {
          if (region == null && _dominion) {
            await act('POST', 'immortality', {'identity': entry});
            return null;
          }
          final after = await act('POST', 'campaigns', {
            'region': region?.id,
            'competition': 'conquest',
            'recruitment': ?method,
            'identity': entry,
            'timezone': ?await session.timezone(),
          });
          return _on(after);
        },
      ),
    );
    if (cup != null && mounted) enter(cup);
  }

  @override
  Widget build(BuildContext context) {
    final w = world, c = career;
    if (w == null || c == null) return _awaited(widget.region == null ? _last : 'Region', error, load);
    final r = w.region(widget.region);
    final won = r == null ? c.wonLast(_mode) : c.crownsOf(_mode).contains(r.id);
    return ScenePage(
      title: r?.name ?? _last,
      bar: r == null ? _bar(c) : null,
      body: Coast(
        'region ${_mode.name} ${r?.id}',
        refresh: ask,
        afloat: true,
        // The island leaves room for what can be done here.
        scene: (_, room) => SizedBox(height: min(max(180, room.height * 0.4), 320), child: Isle(r, won)),
        sand: [
          const SizedBox(height: 10),
          Semantics(
            header: true,
            child: Text(r?.tournament ?? 'All legends at once', style: big(31, color: Shade.ink, height: 1)),
          ),
          if (r == null)
            ..._finale(w, c)
          else ...[
            if (_dominion)
              WeeklyContest(r, c, enter: enter, found: found)
            else ...[
              RegionPlaybook(r.id, dominion: false, featured: true),
              _campaign(c, r),
            ],
            _about(w, c, r),
            if (_dominion) RegionPlaybook(r.id, dominion: true),
            _champion(r),
            if (!_dominion && r.clubs.isNotEmpty)
              SandPart('Regional opponents', [
                for (final club in r.clubs) SandRow(club.name, about: '${club.manager}\n${club.ground}', last: club == r.clubs.last),
              ]),
            if (_dominion) RegionalPool(r),
          ],
        ],
      ),
    );
  }

  /// The way into the last tournament.
  Widget _bar(Career c) {
    final action = _dominion ? 'enterGrandImmortality' : 'enterImmortality', on = _on(c), may = c.can(action);
    final registered = _dominion && (c.finale?.registered ?? false);
    return Night(
      floats: true,
      padding: const EdgeInsets.all(10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (!may && on == null && c.why(action).isNotEmpty) Text(c.why(action), textAlign: TextAlign.center, style: seaText),
          if (on != null)
            Give(FilledButton(onPressed: () => enter(on), child: const Text('Open tournament')))
          else
            Go(
              registered
                  ? 'Registered'
                  : _dominion
                  ? 'Register for Grand Immortality'
                  : 'Begin Immortality Tournament',
              may && !registered ? () => _enter(_dominion ? 'Register for tournament' : 'Begin tournament') : null,
            ),
        ],
      ),
    );
  }

  List<Widget> _finale(World w, Career c) {
    final next = _dominion ? c.finale : null;
    return [
      const SizedBox(height: 4),
      Text('The last tournament', style: sandText.copyWith(fontSize: 15)),
      if (next != null)
        SandPart('Next Grand Immortality Tournament', [
          SandRow('Registration deadline', about: when(context, next.deadline)),
          SandRow('Auction starts', about: when(context, next.startsAt)),
          if (next.registered)
            if (next.identity case final entry?) EntrantRow(entry),
          const SizedBox(height: 8),
          Text(
            'Win all eight official regional championships to enter. Up to five managers join regional legends. If more enter, '
            'regional win rate and net run rate over the previous eight weeks decide the places.',
            style: sandText,
          ),
          if (next.qualified == false) ...[
            const SizedBox(height: 8),
            const Text('Your franchise did not qualify for this edition.', style: bold),
          ],
        ]),
      const SizedBox(height: 14),
      SandCard([
        Tiles([
          (Tiles.number('${w.regions.length}'), 'Legends'),
          (Tiles.number(shortMoney(w.purse)), 'Purse'),
          (Tiles.number('${w.lastMatches}'), 'Matches'),
        ]),
      ]),
      RegionalPlaybooks([for (final r in w.regions) (id: r.id, name: r.name)], dominion: _dominion),
      SandPart('Regional legends', [
        for (final r in w.regions) SandRow(r.champion, about: '${r.manager}, ${r.name}', last: r == w.regions.last),
      ]),
      SandPart('About Immortality', _campaigns(c, null)),
    ];
  }

  Widget _campaign(Career c, Region r) {
    final own = [...c.of(.conquest).where((t) => t.region == r.id)], past = [...own.where((t) => t.over)], on = _on(c);
    return SandPart('Your Conquest campaign', [
      if (c.franchise == null) ...[
        Text('Create a franchise to begin your Conquest campaign.', style: sandText),
        const SizedBox(height: 10),
        Give(FilledButton(onPressed: found, child: const Text('Create franchise'))),
      ] else if (on != null)
        Give(FilledButton(onPressed: () => enter(on), child: const Text('Resume campaign')))
      else
        Abreast([
          for (final (label, method) in const [('Begin with auction', 'auction'), ('Begin with draft', 'draft')])
            Give(
              FilledButton(
                onPressed: () => _enter(label, method: method),
                child: Text(label, textAlign: TextAlign.center),
              ),
            ),
        ]),
      if (past.isNotEmpty) const SizedBox(height: 8),
      for (final t in past)
        SandRow(
          t.name,
          about: [
            t.status == 'closed'
                ? 'Campaign closed'
                : t.champion && t.crowning
                ? 'Region conquered'
                : 'Past campaign',
            if (t.visitable) 'View campaign',
          ].join(', '),
          last: t == past.last,
          onTap: t.visitable ? () => enter(t.cup) : null,
        ),
    ]);
  }

  Widget _champion(Region r) => SandPart(r.champion, aside: const Text('Immortal franchise'), [
    Text('Managed by ${r.manager}', style: sandText.copyWith(fontSize: 15)),
    if (r.legends.take(5).toList() case final kept when kept.isNotEmpty) ...[
      const SizedBox(height: 8),
      const Text('Retained players', style: bold),
      for (final p in kept)
        SandRow(
          p.name,
          end: Text(p.role[0].toUpperCase() + p.role.substring(1), style: sandText),
          last: p == kept.last,
        ),
    ],
  ]);

  Widget _about(World w, Career c, Region r) => SandPart('About ${r.name}', [
    const SizedBox(height: 4),
    Tiles([
      (CustomPaint(size: const Size.square(30), painter: PitchMark(r.pitch)), pitches[r.pitch]!.$1),
      (Art(strengthOf(r).$1, size: 30, color: Shade.ink), strengthOf(r).$2),
    ]),
    const SizedBox(height: 12),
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
    const SizedBox(height: 12),
    ..._campaigns(c, r),
  ]);

  /// What a campaign is, and what became of those so far.
  List<Widget> _campaigns(Career c, Region? r) {
    final attempts = [
      ...c.of(_mode).where((t) => t.status == 'finished' && (r == null ? t.kind == 'immortality' : t.kind == 'region' && t.region == r.id)),
    ];
    final record = _dominion ? null : c.record(r?.id);
    Widget figure(String text) => Text(text, style: big(20));
    return [
      const Text('The campaign', style: bold),
      const SizedBox(height: 2),
      Text(
        r == null
            ? 'Build your squad at auction. Legendary franchises arrive with established squads. You meet each opponent once, and the top '
                  'four reach the playoffs.'
            : _dominion
            ? 'Register for the weekly edition. Recruitment takes place at the published time. The top four reach the playoffs.'
            : 'Build a fresh squad through auction or draft, then challenge seven AI franchises at their grounds. The top four reach the '
                  'playoffs.',
        style: sandText,
      ),
      if (attempts.isNotEmpty) ...[
        const SizedBox(height: 6),
        if (record != null && (record['played'] ?? 0) > 0)
          SandRow(
            'Match win rate',
            about: '${count(record['won'], 'win')} in ${count(record['played'], 'match', 'matches')}',
            end: figure('${record['winPercent']}%'),
          ),
        if (record?['bestFinish'] case final int best? when best > 0) SandRow('Best tournament finish', end: figure(placeText(best))),
        SandRow('Campaigns finished', end: figure('${attempts.length}')),
        for (final (method, label) in const [('auction', 'Auction'), ('draft', 'Player draft')])
          if (attempts.where((t) => t.recruitment == method).toList() case final using when using.isNotEmpty)
            SandRow(label, about: '${count(using.where((t) => t.champion).length, 'championship')} in ${count(using.length, 'campaign')}'),
        for (final Json style in record?['recruitment'] ?? const [])
          SandRow(
            style['style'],
            about:
                '${style['style'] == 'Concentrated spend' ? 'The three most expensive signings accounted for at least half the squad cost.' : 'The three most expensive signings accounted for less than half the squad cost.'}'
                '\n${style['won']}/${style['played']} wins, ${count(style['campaigns'], 'campaign')}',
          ),
        SandRow('Wins against legends', end: figure('${attempts.fold(0, (n, t) => n + t.legendsBeaten)}'), last: true),
      ],
    ];
  }
}
