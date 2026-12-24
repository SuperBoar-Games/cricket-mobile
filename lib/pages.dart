/// Your matches, and the parts of the friendly side that show what the server has: the season and the player pool.
library;

import 'package:material_ui/material_ui.dart';

import 'compare.dart';
import 'cup.dart';
import 'cup_way.dart';
import 'frame.dart';
import 'legacy.dart';
import 'mine.dart';
import 'models.dart';
import 'motion.dart';
import 'my_matches.dart';
import 'scene.dart';
import 'session.dart';
import 'stumps.dart';
import 'theme.dart';
import 'widgets.dart';

/// One answer of the server as rows on the sand, asked for again by pulling and at each visit.
class Listed extends StatelessWidget {
  const Listed(this.path, this.rows, {super.key, this.above});
  final String path;
  final List<Widget> Function(BuildContext context, Json answer) rows;

  /// Stands over the rows, and also while they are on their way.
  final Widget? above;

  @override
  Widget build(BuildContext context) => Fetch(
    path,
    version: Visit.of(context),
    around: (blank) => Beach(
      child: Column(
        children: [
          if (above != null) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: above),
          Expanded(child: blank),
        ],
      ),
    ),
    (context, answer, again) => SandList(path, [?above, ...rows(context, answer)], refresh: again),
  );
}

/// A page with nothing in it yet, and the way to change that.
class Nothing extends StatelessWidget {
  const Nothing(this.title, this.text, {super.key, this.trophy = false, this.button, this.go});
  final String title;
  final String? text, button;
  final VoidCallback? go;

  /// Where cups or champions would stand, and not the wicket of the mark.
  final bool trophy;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        trophy
            ? const CustomPaint(size: Size(128, 84), painter: _Trophy())
            : CustomPaint(size: const Size(96, 78), painter: Wicket(Theme.of(context).scaffoldBackgroundColor, down: true)),
        Text(title, style: big(30)),
        if (text != null) Text(text!, style: small.copyWith(fontSize: 16, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        if (button != null)
          Give(
            FilledButton(
              onPressed: go,
              child: Text(button!, textAlign: TextAlign.center),
            ),
          ),
      ],
    ),
  );
}

/// The trophy of the web's ui/Nothing.tsx, in a box of 160 by 104. Gold only on the dark of the cup: on sand it cannot be seen.
class _Trophy extends CustomPainter {
  const _Trophy();

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = Shade.dark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final cup = Path()
      ..moveTo(57, 11)
      ..lineTo(103, 11)
      ..lineTo(103, 34)
      ..quadraticBezierTo(103, 55, 86, 61)
      ..quadraticBezierTo(85, 73, 93, 80)
      ..lineTo(101, 80)
      ..lineTo(101, 91)
      ..lineTo(59, 91)
      ..lineTo(59, 80)
      ..lineTo(67, 80)
      ..quadraticBezierTo(75, 73, 74, 61)
      ..quadraticBezierTo(57, 55, 57, 34)
      ..close();
    final handles = Path()
      ..moveTo(58, 20)
      ..lineTo(40, 20)
      ..quadraticBezierTo(39, 45, 64, 50)
      ..moveTo(102, 20)
      ..lineTo(120, 20)
      ..quadraticBezierTo(121, 45, 96, 50);
    canvas
      ..scale(size.width / 160)
      ..drawOval(const Rect.fromLTRB(6, 88, 154, 102), Paint()..color = Shade.dark.withValues(alpha: 0.12))
      ..drawPath(handles, line)
      ..drawPath(cup, Paint()..color = Shade.dark)
      ..drawPath(cup, line)
      ..drawLine(
        const Offset(66, 24),
        const Offset(94, 24),
        line
          ..color = Shade.gold
          ..strokeWidth = 6,
      );
  }

  @override
  bool shouldRepaint(_Trophy old) => false;
}

// ---------- Matches ----------

/// The way to a match without a cup.
class QuickCard extends StatelessWidget {
  const QuickCard({super.key});

  @override
  Widget build(BuildContext context) => Press(
    onTap: () => Frame.of(context)?.go(Place.quick),
    color: Shade.dark,
    radius: 18,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        spacing: 16,
        children: [
          Expanded(
            child: Text('Play a quick match', style: big(22, color: Shade.cream)),
          ),
          const CustomPaint(size: Size.square(64), painter: LeatherBall()),
        ],
      ),
    ),
  );
}

class MatchesPage extends StatefulWidget {
  const MatchesPage({super.key});

  @override
  State<MatchesPage> createState() => _MatchesPageState();
}

class _MatchesPageState extends State<MatchesPage> {
  late final Mine _mine = Frame.of(context)!.mine;
  int _visit = -1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visit = Visit.of(context);
    if (visit == _visit) return;
    _visit = visit;
    _mine.load();
  }

  /// The cup whose results are shown, or null for all.
  int? _cup;

  static bool _invited(Json m) => m['result'] == null && m['status'] == 'invited';

  static Leg _leg(int i, int all) => (stop: i, from: i > 0, on: i < all - 1);

  /// The way of what is still to play: what is on now or waits for your answer, then your cups, the next match first.
  List<Widget> _way(List<Json> friendly, List<MyFixture> coming) {
    final all = <Object>[
      ...friendly.where(Mine.isOn),
      ...friendly.where((m) => _invited(m) && m['side'] == 1),
      ...coming.take(1),
      ...friendly.where((m) => _invited(m) && m['side'] == 0),
      ...coming.skip(1),
    ];
    final now = context.session.link.now, asked = <int>{};
    return [
      for (final (i, m) in all.indexed)
        if (friendly.contains(m))
          QuickMatch(m as Json, _leg(i, all.length), main: i == 0, now: _mine.scores[m['id']])
        else if (m as MyFixture case final m)
          MyMatch(
            m,
            _leg(i, all.length),
            main: i == 0,
            late: asked.add(m.cup) && m.waitingFor == 'you' && (m.startsAt?.millisecondsSinceEpoch ?? now) < now,
          ),
    ];
  }

  Widget _results() {
    final path = '/v1/me/results${_cup == null ? '' : '?cup=$_cup'}';
    return Paged(path, key: ValueKey(path), 'results', (context, pages) {
      final results = [for (final p in pages) ...(p['results'] as List).cast<MyFixture>()];
      return [
        if (_mine.playedIn.length > 1)
          Pick<int?>(_cup, {null: 'All cups', for (final c in _mine.playedIn) c.id: c.name}, (id) => setState(() => _cup = id)),
        // Its room keeps the first shirt off the horizon.
        const SizedBox(),
        for (final (i, m) in results.indexed) MyMatch(m, _leg(i, results.length)),
        if (results.isEmpty) const Nothing('No results yet', null),
      ];
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _mine,
    builder: (context, _) {
      if (_mine.cups == null) {
        return ScenePage(
          title: 'Matches',
          body: OpenSea(child: _mine.error == null ? const Blank.loading() : Blank(_mine.error!, retry: _mine.load)),
        );
      }
      final friendly = [..._mine.matches.where((m) => m['cup'] == null)], coming = _mine.toPlay;
      final way = _way(friendly, coming ?? const []);
      // What is on now comes first, then the invitations, then what is over.
      final quick = [...friendly.where(Mine.isOn), ...friendly.where(_invited), ...friendly.where((m) => m['result'] != null)];
      return ScenePage.parts({
        'To play': _part('To play', [
          if (_mine.error != null) Notice(_mine.error!, warn: true),
          ...way,
          if (coming == null)
            const Notice('The matches of your cups could not be loaded. Pull down to try again.', warn: true)
          else if (way.isEmpty)
            Nothing('Nothing to play', null, button: 'See the ways to play', go: () => Frame.of(context)?.go(Place.home)),
          const QuickCard(),
        ]),
        'Results': OpenSea(child: _results()),
        'Quick': _part('Quick', [
          for (final (i, m) in quick.indexed)
            QuickMatch(m, _leg(i, quick.length), main: i == 0 && Mine.isOn(m), now: _mine.scores[m['id']]),
          if (quick.isEmpty) const Nothing('No quick match yet', null),
          if (quick.length < 3) const QuickCard(),
        ]),
      }, title: 'Matches');
    },
  );

  Widget _part(String name, List<Widget> parts) => OpenSea(
    child: Pull(
      _mine.ask,
      child: ListView.separated(
        key: PageStorageKey(name),
        padding: listed(context).copyWith(top: 16),
        itemCount: parts.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, i) => Arrive('matches $name', i, child: parts[i]),
      ),
    ),
  );
}

// ---------- The season ----------

class SeasonPart extends StatelessWidget {
  const SeasonPart({super.key});

  @override
  Widget build(BuildContext context) => Listed('/v1/season', (context, answer) {
    final Json? season = answer['season'];
    if (season == null) return const [Nothing('No season yet', 'Every saved team plays in it.', trophy: true)];
    final Json? champion = season['champion'], playoffs = season['playoffs'];
    return [
      SandHead('Season ${season['number']}', aside: Text('${count(season['teams'], 'team')}, ${count(season['weeks'], 'week')}')),
      if (champion != null)
        SandRow(champion['name'], about: 'Champions', lead: Shirt(champion['jersey'], champion['emblem'], size: 56), own: true),
      for (final s in (season['stages'] as List).cast<Json>()) ...[
        SandHead('Stage ${s['stage']}', aside: Text('${count(s['groups'], 'group')}, ${s['on']} of ${s['teams']} go on')),
        if ((s['drawn'] as List).isEmpty) const Text('Drawn when the stage before it ends.', style: sandText),
        for (final g in (s['drawn'] as List).cast<Json>()) _Group(g),
      ],
      if (playoffs != null) ...[const SandHead('Playoffs'), _Group(playoffs)],
    ];
  });
}

/// A cup of the season: with your shirt when you play in it, or else with that of its leader.
class _Group extends StatelessWidget {
  const _Group(this.group);
  final Json group;

  @override
  Widget build(BuildContext context) {
    final teams = (group['teams'] as List).cast<Json>(), table = group['table'] as List;
    final leader = teams.where((t) => table.isNotEmpty && t['id'] == table.first['team']).firstOrNull;
    final you = teams.where((t) => t['you'] == true).firstOrNull;
    final team = you ?? leader;
    return CupRow(
      group['name'],
      group['status'],
      about: you != null
          ? 'With ${you['name']}'
          : leader != null
          ? '${leader['name']} in the lead'
          : count(teams.length, 'team'),
      lead: team == null ? null : Shirt(team['jersey'], team['emblem'], size: 45),
      onTap: () => open<void>(context, CupPage(CupLink(group['id']))),
    );
  }
}

// ---------- The player pool ----------

class PoolPart extends StatefulWidget {
  const PoolPart({super.key});

  @override
  State<PoolPart> createState() => _PoolPartState();
}

class _PoolPartState extends State<PoolPart> {
  final _finder = Finder('Form');

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final players = [...session.pool.where(_finder.fits)]..sort(_finder.order);
    final names = figuresFor(players.map((p) => p.kind), _finder.by);
    return Beach(
      refresh: session.askPlayers,
      child: Column(
        children: [
          FinderBar(_finder, () => setState(() {})),
          Expanded(
            child: session.pool.isEmpty
                ? const Blank.loading()
                : players.isEmpty
                ? const Blank('No player matches. Check the name, or choose All.')
                : PinnedLists(key: ValueKey((_finder.by, _finder.kind)), bottom: listed(context).bottom, [
                    (
                      FigureHead('Players', columnsOf(names), count: players.length, size: 20, above: 12),
                      players.length,
                      (i) => compared(players[i], names, _finder.by),
                    ),
                  ]),
          ),
        ],
      ),
    );
  }
}
