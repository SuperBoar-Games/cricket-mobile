/// Leaderboards, records, awards and champions: of the whole game from the menu, and of one cup.
library;

import 'package:material_ui/material_ui.dart';

import 'cup.dart';
import 'frame.dart';
import 'models.dart';
import 'motion.dart';
import 'pages.dart';
import 'players.dart';
import 'scene.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

typedef Teams = Map<dynamic, Json>;

Teams _teams(Json answer) => {for (final t in (answer['teams'] as List).cast<Json>()) t['id']: t};

class StatisticsPage extends StatelessWidget {
  const StatisticsPage({super.key});

  @override
  Widget build(BuildContext context) => const _Statistics('/v1/statistics', more: {'Champions': _Champions()});
}

class CupStatistics extends StatelessWidget {
  const CupStatistics(this.cup, {super.key});
  final int cup;

  @override
  Widget build(BuildContext context) => _Statistics('/v1/cups/$cup/statistics');
}

class _Champions extends StatelessWidget {
  const _Champions();

  @override
  Widget build(BuildContext context) =>
      Fetch('/v1/records', version: Visit.of(context), around: (blank) => OpenSky(child: blank), (context, answer, again) {
        final champions = (answer['champions'] as List).cast<Json>(), managers = (answer['managers'] as List).cast<Json>();
        return SandList('champions', refresh: again, [
          if (champions.isEmpty && managers.isEmpty) const Nothing('No champions yet', null, trophy: true),
          for (final c in champions)
            SandRow(
              c['team'],
              about: 'Won ${c['name']}\n${c['manager'] == null ? 'Computer team' : 'Managed by ${c['manager']}'}',
              lead: Shirt(c['jersey'], c['emblem'], size: 64),
              onTap: () => open<void>(context, CupPage(CupLink(c['cup']))),
            ),
          if (managers.isNotEmpty) const SandHead('Best managers'),
          for (final m in managers)
            SandRow(
              m['name'],
              about: '${count(m['cups'], 'cup')}, won ${m['won']} of ${count(m['played'], 'match', 'matches')}',
              end: Text(count(m['titles'], 'title'), style: big(20)),
            ),
        ]);
      });
}

class _Statistics extends StatelessWidget {
  const _Statistics(this.path, {this.more = const {}});
  final String path;
  final Map<String, Widget> more;

  static const _groups = {'Batting': 'Batting', 'Bowling': 'Bowling', 'Fielding': 'Fielding', 'Most valuable': 'All-round'};

  @override
  Widget build(BuildContext context) => Fetch(
    path,
    version: Visit.of(context),
    around: (blank) => ScenePage(
      title: 'Statistics',
      body: OpenSky(child: blank),
    ),
    (context, answer, again) {
      final teams = _teams(answer);
      final boards = [
        for (final b in (answer['boards'] as List).cast<Json>())
          if ((b['entries'] as List).isNotEmpty) b,
      ];
      final awards = [
        for (final a in (answer['awards'] as List? ?? const []).cast<Json>())
          if (a['entry'] != null) a,
      ];
      final records = [...?answer['records'] as List?, ...?answer['teamRecords'] as List?].cast<Json>();
      if (boards.isEmpty) {
        final none = SandList('$path none', refresh: again, const [Nothing('No figures yet', null)]);
        return more.isEmpty ? ScenePage(title: 'Statistics', body: none) : ScenePage.parts({'Players': none, ...more}, title: 'Statistics');
      }
      return ScenePage.parts({
        for (final MapEntry(key: group, value: name) in _groups.entries)
          if (boards.where((b) => b['group'] == group).toList() case final own when own.isNotEmpty)
            name: _Boards('$path $name', path, own, teams, again),
        if (awards.isNotEmpty || records.isNotEmpty)
          'Records': SandList('$path records', refresh: again, [
            if (awards.isNotEmpty) const SandHead('Awards'),
            for (final a in awards) _Entry(a['entry'], teams, title: a['title']),
            if (records.isNotEmpty) const SandHead('Records'),
            for (final r in records) _record(context, r, teams),
          ]),
        ...more,
      }, title: 'Statistics');
    },
  );

  static Widget _record(BuildContext context, Json r, Teams teams) {
    final pool = SessionScope.of(context).players;
    return SandRow(
      r['title'],
      about: [
        [for (final id in r['players'] as List) ?pool[id]?.name].join(' and '),
        teams[r['team']]?['name'] ?? '',
      ].where((t) => t.isNotEmpty).join('\n'),
      end: _Figure(r['text']),
    );
  }
}

/// What somebody has reached, at the end of a row. It gets smaller before it takes the room of the name.
class _Figure extends StatelessWidget {
  const _Figure(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.3),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, style: big(24)),
    ),
  );
}

/// The boards of one group: the best three of the first one on rocks, everyone else on the sand.
class _Boards extends StatelessWidget {
  const _Boards(this.name, this.path, this.boards, this.teams, this.again);
  final String name, path;
  final List<Json> boards;
  final Teams teams;
  final Future<void> Function() again;

  @override
  Widget build(BuildContext context) {
    // Large words have no room on the rocks.
    final rocks = !largeText(context), first = boards.first, players = SessionScope.of(context).players;
    Best best(Json e) {
      final player = players[e['player']], team = teams[e['team']];
      return (
        rank: e['rank'],
        jersey: team?['jersey'] ?? '',
        emblem: team?['emblem'],
        figure: e['text'],
        name: player?.name ?? '',
        label: [?player?.name, ?team?['name'], e['text'], if (e['support'] != '') e['support']].join(', '),
        onTap: player == null ? null : () => showPlayer(context, player),
      );
    }

    return Coast(
      name,
      refresh: again,
      high: rocks ? 12 + Podium.high(context) : double.infinity,
      scene: (context, size) => rocks
          ? Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Podium(
                '$name ${first['id']}',
                [for (final e in (first['entries'] as List).cast<Json>().take(3)) best(e)],
                size.width,
                title: first['title'],
              ),
            )
          : const SizedBox(height: 18),
      sand: _board(context, boards.first, onRocks: rocks),
      rest: [for (final b in boards.skip(1)) ..._board(context, b, onRocks: false)],
    );
  }

  List<Widget> _board(BuildContext context, Json board, {required bool onRocks}) {
    final entries = (board['entries'] as List).cast<Json>(), size = board['size'] as int;
    void all() => open<void>(context, _BoardPage(path, board['id'], board['title']));
    return [
      if (!onRocks) SandHead(board['title']),
      for (final e in onRocks ? entries.skip(3).take(4) : entries.take(3)) _Entry(e, teams),
      if (onRocks || size > 3)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Give(
            FilledButton(
              style: onRocks ? null : second,
              onPressed: all,
              child: Text('All ${count(size, 'player')}', textAlign: TextAlign.center),
            ),
          ),
        ),
    ];
  }
}

class _Entry extends StatelessWidget {
  const _Entry(this.entry, this.teams, {this.title});
  final Json entry;
  final Teams teams;

  /// What it is for, in place of the rank.
  final String? title;

  @override
  Widget build(BuildContext context) {
    final player = SessionScope.of(context).players[entry['player']], team = teams[entry['team']];
    if (player == null) return const SizedBox();
    return SandRow(
      player.name,
      about: [?title, ?team?['name'], if (entry['support'] != '') entry['support']].join('\n'),
      lead: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          if (title == null)
            ConstrainedBox(
              constraints: BoxConstraints(minWidth: MediaQuery.textScalerOf(context).scale(22)),
              child: Text('${entry['rank']}', style: big(20)),
            ),
          if (!largeText(context)) Shirt(team?['jersey'] ?? '', team?['emblem'], size: 45),
        ],
      ),
      end: _Figure(entry['text']),
      arrow: false,
      onTap: () => showPlayer(context, player),
    );
  }
}

class _BoardPage extends StatelessWidget {
  const _BoardPage(this.path, this.board, this.title);
  final String path, board, title;

  @override
  Widget build(BuildContext context) => ScenePage(
    title: title,
    body: Fetch('$path?board=${Uri.encodeQueryComponent(board)}', around: (blank) => OpenSky(child: blank), (context, answer, again) {
      final teams = _teams(answer);
      final Json? whole = (answer['boards'] as List).cast<Json>().where((b) => b['id'] == board).firstOrNull;
      final entries = (whole?['entries'] as List? ?? const []).cast<Json>();
      final String? needs = whole?['needs'];
      return SandList(title, refresh: again, [
        if (needs != null && needs.isNotEmpty) Text(needs, style: sandText),
        for (final e in entries) _Entry(e, teams),
      ]);
    }),
  );
}

// ---------- The rocks ----------

/// Somebody who may stand on a rock. [label] is what a screen reader says of them after their rank.
typedef Best = ({int rank, String jersey, String? emblem, String figure, String name, String label, VoidCallback? onTap});

/// The best three with their shirts on rocks as high as their ranks, so that a tie stands level. Fewer leave no empty rock.
class Podium extends StatelessWidget {
  const Podium(this.name, this.all, this.wide, {super.key, this.title});
  final String name;
  final List<Best> all;
  final double wide;
  final String? title;

  /// Where the sky is at its palest.
  static double high(BuildContext context) => _foot * unitOf(MediaQuery.sizeOf(context).width);

  /// The foot of the rocks, and the top of the one for each rank.
  static const _foot = 306.0, _tops = {1: 142.0, 2: 188.0, 3: 204.0};

  @override
  Widget build(BuildContext context) {
    final u = unitOf(wide), best = all.take(3).toList();
    // Their middles from the first to the third, and how wide the rocks are.
    final places = switch (best.length) {
      1 => const [(195.0, 140.0)],
      2 => const [(126.0, 130.0), (264.0, 130.0)],
      _ => const [(195.0, 130.0), (74.0, 122.0), (318.0, 118.0)],
    };
    final rocks = [for (final (i, e) in best.indexed) (x: places[i].$1, top: _tops[e.rank] ?? 204, wide: places[i].$2)];
    return SizedBox(
      height: _foot * u,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Positioned.fill(
            child: RepaintBoundary(child: CustomPaint(painter: _Behind(rocks.first.x))),
          ),
          Once(
            name,
            curve: Curves.easeOutCubic,
            builder: (context, at) => SizedBox(
              width: 390 * u,
              child: Stack(
                children: [
                  // The one in front last.
                  for (final i in [for (var i = best.length - 1; i >= 0; i--) i])
                    AnimatedBuilder(
                      animation: at,
                      builder: (_, child) =>
                          Transform.translate(offset: Offset(0, (1 - at.value) * (_foot - rocks[i].top) * u), child: child),
                      child: RepaintBoundary(child: _rock(best[i], rocks[i], u)),
                    ),
                ],
              ),
            ),
          ),
          if (title != null)
            Positioned(
              top: 2 * u,
              left: 16,
              right: 16,
              child: Semantics(
                header: true,
                child: Text(
                  title!,
                  textAlign: TextAlign.center,
                  style: big(25, color: Shade.dark),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _rock(Best one, ({double x, double top, double wide}) rock, double u) {
    final first = one.rank == 1, shirt = (first ? 104 : 86) * u, words = rock.wide * 0.86 * u;
    return Stack(
      children: [
        Positioned(
          left: (rock.x - rock.wide / 2) * u,
          top: rock.top * u,
          child: CustomPaint(size: Size(rock.wide * u, (_foot - rock.top) * u), painter: const _Rock()),
        ),
        Positioned(
          left: rock.x * u - words / 2,
          top: rock.top * u - shirt * 0.97,
          width: words,
          height: _foot * u - (rock.top * u - shirt * 0.97),
          child: Semantics(
            button: one.onTap != null,
            label: 'Rank ${one.rank}, ${one.label}',
            excludeSemantics: true,
            onTap: one.onTap,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: one.onTap,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: (words - shirt) / 2,
                    top: 0,
                    child: Shirt(one.jersey, one.emblem, size: shirt * 310 / 272),
                  ),
                  Positioned.fill(
                    top: shirt * 0.97 + 17 * u,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.topCenter,
                      child: SizedBox(
                        width: words,
                        child: Column(
                          children: [
                            FittedBox(
                              child: Text(one.figure, style: big(first ? 40 : 33, color: Shade.cream, height: 1)),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              one.name,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Shade.cream, height: 1.2),
                            ),
                          ],
                        ),
                      ),
                    ),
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

/// The sun behind the best one, and the hills.
class _Behind extends CustomPainter {
  const _Behind(this.x);
  final double x;

  static final _hills = Path()
    ..moveTo(-4, 256)
    ..quadraticBezierTo(50, 208, 100, 232)
    ..quadraticBezierTo(150, 256, 214, 216)
    ..quadraticBezierTo(278, 176, 300, 238)
    ..quadraticBezierTo(322, 300, 394, 208)
    ..lineTo(394, 276)
    ..lineTo(-4, 276)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.height / Podium._foot;
    canvas
      ..drawCircle(Offset(size.width / 2 + (x - 195) * u, 82 * u), 74 * u, Paint()..color = Shade.sun)
      ..scale(size.width / 390, u)
      ..drawPath(_hills, Paint()..color = Shade.hills);
  }

  @override
  bool shouldRepaint(_Behind old) => old.x != x;
}

/// A flat rock that fills its box, and goes on below it.
class _Rock extends CustomPainter {
  const _Rock();

  @override
  void paint(Canvas canvas, Size size) {
    final wide = size.width, foot = size.height + 6;
    canvas
      ..drawPath(
        Path()..addPolygon([
          Offset(0, foot),
          Offset(wide * 0.07, 10),
          Offset(wide * 0.2, 0),
          Offset(wide * 0.82, 0),
          Offset(wide * 0.94, 12),
          Offset(wide, foot),
        ], true),
        Paint()..color = const Color(0xff7a3a55),
      )
      ..drawPath(
        Path()..addPolygon([
          Offset(wide * 0.82, 0),
          Offset(wide * 0.94, 12),
          Offset(wide, foot),
          Offset(wide * 0.66, foot),
          Offset(wide * 0.72, 60),
        ], true),
        Paint()..color = const Color(0xff54284a),
      )
      ..drawPath(
        Path()..addPolygon([Offset(wide * 0.07, 10), Offset(wide * 0.2, 0), Offset(wide * 0.82, 0), Offset(wide * 0.94, 12)], true),
        Paint()..color = Shade.gold,
      );
  }

  @override
  bool shouldRepaint(_Rock old) => false;
}
