/// The cup's first page after the auction: the shirts of your next match on a washing line, what waits for you now, the
/// table, and the latest results.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'grades.dart';
import 'players.dart';
import 'session.dart';
import 'calendar.dart';
import 'live.dart';

import 'auction.dart';
import 'buzz.dart';
import 'cup.dart';
import 'cup_matches.dart';
import 'fixture.dart';
import 'fixtures.dart';
import 'frame.dart';
import 'ground.dart';
import 'models.dart';
import 'motion.dart';
import 'my_matches.dart';
import 'organise.dart';
import 'recruitment.dart' show DraftPicks;
import 'room.dart';
import 'scene.dart';
import 'seasons.dart';
import 'sign_off.dart';
import 'statistics.dart';
import 'table.dart';
import 'theme.dart';
import 'trades.dart';
import 'widgets.dart';

typedef Task = ({String title, String? about, IconData icon, VoidCallback open});

/// What somebody waits for this person to do in a cup after its auction. [go] opens a part of the cup.
List<Task> tasksOf(BuildContext context, Room room, void Function(Part) go) {
  final cup = room.cup, you = room.you, own = room.own;
  return [
    for (final o in you.trades)
      if (o.can('accept') || o.can('reject'))
        (
          title: '${cup.team(o.from == own?.id ? o.to : o.from)?.name} want to trade',
          about: null,
          icon: Icons.swap_horiz,
          open: () => go(Part.trades),
        ),
    if (cup.status == 'trading' && you.can('finishTrading') && !(own?.doneBuying ?? true))
      (
        title: cup.friendly ? 'Trade players' : 'Trade, or say that you have finished',
        about: cup.tradingEndsAt == null
            ? (cup.friendly ? 'Offer a player from your squad for one from another team.' : null)
            : 'Trading closes ${whenMid(context, cup.tradingEndsAt!)}',
        icon: Icons.handshake_outlined,
        open: () => go(Part.trades),
      ),
    if (cup.auction == null && you.can('times') && cup.rounds.any((r) => r.open && r.startsAt == null) && cup.fixtures.isNotEmpty)
      (title: 'Set the match dates', about: null, icon: Icons.event_outlined, open: () => open<void>(context, DatesPage(room))),
    if (own != null)
      for (final f in cup.fixtures)
        if (f.askedBy != null && f.askedBy != own.id && f.has(own.id))
          (
            title: '${cup.team(f.askedBy)?.name} ask for a new time',
            about: '${stageText(f)}: ${when(context, f.askedFor!)}',
            icon: Icons.schedule,
            open: () => open<void>(context, FixturePage(room, f.id)),
          ),
  ];
}

class HomePage extends StatelessWidget {
  const HomePage(this.room, this.go, {super.key, this.about = '', this.origin});
  final Room room;
  final void Function(Part) go;

  /// Who runs the cup, or what is played for in it.
  final String about;

  /// Leads to what the cup is played for, where that has a page.
  final VoidCallback? origin;

  @override
  Widget build(BuildContext context) {
    final cup = room.cup, own = room.own;
    final coming = [
      for (final f in cup.fixtures)
        if (f.result == null && (own == null || f.has(own.id))) f,
    ]..sort((a, b) => a.startsAt == null || b.startsAt == null ? a.round - b.round : a.startsAt!.compareTo(b.startsAt!));
    final next = coming.firstOrNull;
    if (own == null || next == null || next.startedAt != null || cup.status == 'trading' || cup.status == 'signing') {
      return _page(context, next, null);
    }
    return Fetch(
      '/v1/cups/${room.id}/fixtures/${next.id}',
      version: room.version,
      instead: (context, _) => _page(context, next, null),
      (context, answer, _) => _page(context, next, Preparation(answer)),
    );
  }

  /// [p] is what the server says about the [next] match, once it is known.
  Widget _page(BuildContext context, Fixture? next, Preparation? p) {
    final cup = room.cup, you = room.you, own = room.own, champion = cup.team(cup.champion);
    final home = cup.team(next?.home), away = cup.team(next?.away);
    final played = [
      for (final f in cup.fixtures)
        if (f.result != null) f,
    ]..sort(byTime);
    // Not by the time alone: a league match can be played long before the time it was set for.
    final last = played.lastOrNull, league = played.every((f) => f.stage == 'league');
    final picks = p != null && p.saved == null && p.can('saveTeam');
    final tasks = [
      ...tasksOf(context, room, go),
      if (picks && p.can('chooseStrip'))
        (
          title: 'Pick your XI',
          about: '${stageText(next!)} against ${(next.home == own?.id ? away : home)?.name}',
          icon: Icons.groups_outlined,
          open: () => open<void>(context, FixturePage(room, next.id)),
        ),
    ];
    return Coast(
      'home',
      refresh: room.ask,
      high: _horizon * unitOf(MediaQuery.sizeOf(context).width),
      scene: (context, size) => _Bay(size.width),
      sand: [
        if (champion != null) ...[
          WashingLine('champion ${cup.id}', [(champion.jersey, champion.emblem)]),
          _words('${champion.name} are champions', champion.slogan),
          if (Earlier.of(cup)) Earlier(cup),
          if (NextSeason.of(room)) NextSeason(room),
        ] else if (next != null) ...[
          WashingLine('match ${next.id}', [
            for (final t in [?home, ?away]) (t == away && t.jersey == home?.jersey ? t.backupJersey ?? t.jersey : t.jersey, t.emblem),
          ]),
          ..._next(context, next, home, away, p),
          if (p != null && !picks && !p.can('chooseStrip') && tasks.isEmpty)
            Padding(padding: const EdgeInsets.only(top: 10), child: _centred('You are ready for your next match.')),
        ] else ...[
          // Who has no team here sees two of the others, those that people manage first.
          WashingLine('own ${cup.id}', [
            for (final t
                in own != null
                    ? [own]
                    : [
                        for (final computer in [false, true])
                          for (final t in cup.teams)
                            if (!t.removed && t.computer == computer) t,
                      ].take(2))
              (t.jersey, t.emblem),
          ]),
          switch (cup.status) {
            'trading' => _words('Trading', cup.tradingEndsAt == null ? null : 'Until ${whenMid(context, cup.tradingEndsAt!)}'),
            'signing' => _words('Signing off', null),
            _ => _words('No next match', null),
          },
        ],
        if (champion == null && next != null) _facts(context, next),
        if (champion != null)
          if (cup.fixtures.where((f) => f.stage == 'final' && f.result != null).firstOrNull case final f?)
            RoundCard(room, 'The final', [f]),
        if (cup.status == 'signing') ...[SignOff(room), SquadGrades(room)],
        if (tasks.isNotEmpty)
          SandPart('Waiting for you', [
            for (final t in tasks) SandRow(t.title, about: t.about, lead: Icon(t.icon), onTap: t.open, last: t == tasks.last),
          ]),
        if (cup.table.isNotEmpty && const {'league', 'playoffs', 'finished'}.contains(cup.status)) ShortTable(room),
        if (own != null) SeasonWay(room, own),
        if (last != null)
          if ([
                for (final f in league ? played : played.reversed)
                  if (league
                      ? f.stage == 'league' && f.round == last.round
                      : f.stage != 'league' && (champion == null || f.stage != 'final'))
                    f,
              ]
              case final some when some.isNotEmpty)
            RoundCard(room, league ? 'Round ${last.round} results' : 'Playoff results', some),
        if (played.isNotEmpty) _Leaders(room),
        if (own != null && cup.status != 'finished' && played.isNotEmpty) _Injuries(room, own),
        if (cup.seasons.length > 1) Seasons(room),
        SandPart('More', [
          _way('Gully Buzz', null, Icons.campaign_outlined, () => open<void>(context, BuzzPage(room))),
          if (played.isNotEmpty) _way('Statistics', null, Icons.leaderboard_outlined, () => open<void>(context, CupStatistics(room))),
          if (own != null)
            _way('Your home ground', own.ground, Icons.stadium_outlined, () => open<void>(context, GroundPage(room, own.id))),
          if (cup.status != 'trading')
            _way(
              'Completed trades',
              count(cup.trades.length, 'trade'),
              Icons.swap_horiz,
              () => _list(context, 'Completed trades', DoneTrades(room)),
            ),
          if (cup.table.isNotEmpty)
            _way(
              'Slogans and statements',
              null,
              Icons.format_quote,
              () => _list(context, 'What the teams signed', Slogans(room, title: 'Teams this season')),
            ),
          if (cup.recruitment?.draft ?? false)
            _way(
              'Draft picks',
              null,
              Icons.format_list_numbered,
              () => _list(context, 'Draft picks', DraftPicks(cup)),
              last: !you.organiser && about.isEmpty,
            )
          else
            _way(
              'Prices at the auction',
              null,
              Icons.gavel,
              () => open<void>(context, ScenePage(title: 'Prices at the auction', body: AuctionPrices(room))),
              last: !you.organiser && about.isEmpty,
            ),
          if (you.organiser) _way('Running the cup', null, Icons.tune, () => open<void>(context, OrganisePage(room)), last: about.isEmpty),
          if (about.isNotEmpty)
            origin == null
                ? SandLine(last: true, child: Text(about, style: sandText))
                : _way(about, null, Icons.flag_outlined, origin!, last: true),
        ]),
      ],
    );
  }

  /// How both teams of the next match stand, and where and when it is.
  Widget _facts(BuildContext context, Fixture f) {
    final cup = room.cup;
    Widget line(String name, Widget value) => SandLine(
      last: name == 'Time',
      child: Row(
        spacing: 12,
        children: [
          Expanded(child: Text(name, style: sandText)),
          value,
        ],
      ),
    );
    Widget said(String text) => Expanded(
      child: Text(
        text,
        textAlign: TextAlign.right,
        style: bold.copyWith(color: Shade.ink),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: SandCard([
        for (final t in [?cup.team(f.home), ?cup.team(f.away)])
          if ((placeOf(cup, t.id), cup.table.where((s) => s.team == t.id).firstOrNull) case (final place?, final s?))
            line(
              t.name,
              Row(
                spacing: 8,
                children: [
                  Text('$place, ${count(s.points, 'point')}', style: bold.copyWith(color: Shade.ink)),
                  LastResults(s.form.length > 5 ? s.form.sublist(s.form.length - 5) : s.form),
                ],
              ),
            ),
        if (f.ground.isNotEmpty) line('Ground', said(f.ground)),
        line('Pitch', said(f.calendar == null ? pitchWord(f.pitch) : surfaceOf(f))),
        line('Time', said(venueTime(context, f))),
      ]),
    );
  }

  static Widget _way(String title, String? about, IconData icon, VoidCallback onTap, {bool last = false}) =>
      SandRow(title, about: about, lead: Icon(icon), onTap: onTap, last: last);

  static Widget _centred(String text) => Text(text, textAlign: TextAlign.center, style: sandText);

  static Widget _words(String title, String? text) => Column(
    spacing: 4,
    children: [
      Text(
        title,
        textAlign: TextAlign.center,
        style: big(28, color: Shade.ink),
      ),
      if (text != null && text.isNotEmpty) _centred(text),
    ],
  );

  List<Widget> _next(BuildContext context, Fixture next, Team? home, Team? away, Preparation? p) {
    final asked = next.askedBy, match = next.match, live = next.startedAt != null;
    void go() => live && match != null ? openMatch(context, match) : open<void>(context, FixturePage(room, next.id));
    return [
      // Half a page has no room for a longer word in larger letters.
      MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.6,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            for (final t in [?home, ?away])
              Expanded(
                child: Text(
                  t.name,
                  textAlign: TextAlign.center,
                  style: big(20, color: Shade.ink),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 4),
      _centred(
        [
          if (room.own == null) 'Next match, ${stageText(next).toLowerCase()}' else stageText(next),
          if (live)
            'being played now'
          else if (next.startsAt case final at?)
            at.isBefore(DateTime.now()) ? 'was due ${whenMid(context, at)}' : whenMid(context, at)
          else
            'no date yet',
        ].join(', '),
      ),
      // What the other team asks waits below, among the tasks.
      if (asked != null && !live && (room.own == null || asked == room.own!.id))
        _centred('${room.own == null ? '${room.cup.team(asked)?.name} ask' : 'You ask'} to play ${whenMid(context, next.askedFor!)}'),
      const SizedBox(height: 12),
      Give(
        FilledButton(
          onPressed: go,
          child: Text(
            !live
                ? stepOf(p)
                : room.own == null
                ? 'Watch the match'
                : 'Go to the match',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    ];
  }

  void _list(BuildContext context, String title, Widget child) =>
      open<void>(context, ScenePage(title: title, body: SandList(title, [child])));
}

/// Who is first on the boards that count most.
class _Leaders extends StatelessWidget {
  const _Leaders(this.room);
  final Room room;

  static const _boards = {'runs', 'wickets', 'mvp', 'high', 'figures'};

  @override
  Widget build(BuildContext context) =>
      Fetch('/v1/cups/${room.id}/statistics', version: room.version, instead: (_, _) => const SizedBox.shrink(), (context, answer, _) {
        final boards = [
          for (final b in (answer['boards'] as List).cast<Json>())
            if (_boards.contains(b['id']) && (b['entries'] as List).isNotEmpty) b,
        ];
        if (boards.isEmpty) return const SizedBox.shrink();
        return SandPart('Leaders', [
          for (final b in boards)
            if (b['entries'][0] case final Json first)
              SandRow(
                context.session.players[first['player']]?.name ?? context.who(first['player']),
                about: b['title'],
                lead: switch (room.cup.team(first['team'])) {
                  final t? => Shirt(t.jersey, t.emblem, size: 36),
                  _ => null,
                },
                end: Text(first['text'], style: big(18, color: Shade.ink)),
                onTap: () => open<void>(context, CupStatistics(room)).ignore(),
                last: b == boards.last,
              ),
        ]);
      });
}

/// Who of your team is hurt, and who stands in.
class _Injuries extends StatelessWidget {
  const _Injuries(this.room, this.team);
  final Room room;
  final Team team;

  @override
  Widget build(BuildContext context) => Fetch(
    '/v1/cups/${room.id}/teams/${team.id}/condition',
    version: room.version,
    instead: (_, _) => const SizedBox.shrink(),
    (context, answer, _) {
      final hurt = [
        for (final c in Condition(answer).players)
          if (c.injury != null) (c.player, c.injury!),
      ];
      final ins = [for (final id in team.j['standIns'] as List? ?? const []) (id as String, 'Stands in, from the unsold players')];
      final all = [...hurt, ...ins];
      if (all.isEmpty) return const SizedBox.shrink();
      return SandPart(hurt.isEmpty ? 'Stand-ins' : 'Injuries', aside: hurt.isEmpty ? null : Text('${hurt.length} out'), [
        for (final (id, about) in all)
          SandRow(
            context.session.players[id]?.name ?? context.who(id),
            about: about,
            onTap: switch (context.session.players[id]) {
              final p? => () => showPlayer(context, p),
              _ => null,
            },
            last: (id, about) == all.last,
          ),
      ]);
    },
  );
}

// ---------- The washing line ----------

/// Units from the top of the scene down to the horizon, to the shore, and to the foot of the bats.
const _horizon = 126.0, _shore = 160.0, _foot = 252.0;

/// The sun, the hills and a strip of sea behind the washing line.
class _Bay extends StatelessWidget {
  const _Bay(this.wide);
  final double wide;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(size: Size(wide, _shore * unitOf(wide)), painter: const _BayPainter()),
  );
}

class _BayPainter extends CustomPainter {
  const _BayPainter();

  static final _hills = Path()
    ..moveTo(-4, 0)
    ..quadraticBezierTo(50, -34, 100, -20)
    ..quadraticBezierTo(150, -6, 214, -32)
    ..quadraticBezierTo(278, -58, 300, -14)
    ..quadraticBezierTo(322, 30, 394, -38)
    ..lineTo(394, 10)
    ..lineTo(-4, 10)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.height / _shore;
    canvas
      ..drawCircle(Offset(size.width / 2, 98 * u), 48 * u, Paint()..color = Shade.sun)
      ..save()
      ..translate(0, 132 * u)
      ..scale(size.width / 390, u)
      ..drawPath(_hills, Paint()..color = Shade.hills)
      ..restore()
      ..drawRect(Rect.fromLTRB(0, _horizon * u, size.width, size.height + 4), Paint()..color = Shade.seas.first);
  }

  @override
  bool shouldRepaint(_BayPainter old) => false;
}

/// Shirts hung with pegs on a line between two bats that stand in the sand. The first thing on the sand below a [_Bay],
/// over which it reaches. The shirts swing a little the first time that something called [name] hangs there.
class WashingLine extends StatelessWidget {
  const WashingLine(this.name, this.shirts, {super.key});
  final String name;

  /// Two at most.
  final List<Kit> shirts;

  @override
  Widget build(BuildContext context) {
    final u = unitOf(MediaQuery.sizeOf(context).width), size = Size(390 * u, _foot * u), wide = 122 * u;
    final two = shirts.length > 1;
    return ExcludeSemantics(
      child: SizedBox(
        // The shore keeps eight pixels free above what stands on it.
        height: (_foot - _shore) * u - 8 + 6,
        child: OverflowBox(
          minWidth: size.width,
          maxWidth: size.width,
          minHeight: size.height,
          maxHeight: size.height,
          alignment: const Alignment(0, 1),
          child: Transform.translate(
            offset: const Offset(0, -6),
            child: Stack(
              children: [
                RepaintBoundary(
                  child: CustomPaint(size: size, painter: const Bats()),
                ),
                Once(
                  name,
                  duration: const Duration(milliseconds: 1600),
                  curve: Curves.easeOut,
                  picture: shirts.isEmpty ? null : 'assets/shirts/${shirts.first.$1}.webp',
                  builder: (_, at) => Stack(
                    children: [
                      for (final (i, (jersey, emblem)) in shirts.indexed)
                        Positioned(
                          left: (two ? 125 + 140.0 * i : 195) * u - wide / 2,
                          top: (two ? 66 : 70) * u,
                          child: AnimatedBuilder(
                            animation: at,
                            builder: (_, child) => Transform.rotate(
                              alignment: Alignment.topCenter,
                              angle: (two ? (i == 0 ? 0.07 : -0.07) : 0) + 0.15 * (1 - at.value) * cos(at.value * 3.5 * pi),
                              child: child,
                            ),
                            child: RepaintBoundary(child: Shirt(jersey, emblem, size: wide * 310 / 272)),
                          ),
                        ),
                    ],
                  ),
                ),
                CustomPaint(size: size, painter: Pegs(shirts.length)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class Bats extends CustomPainter {
  const Bats({this.cord, this.ground});

  /// The [ground] has the colour of what the bats throw on the ground they stand in.
  final Color? cord, ground;
  Color get rope => cord ?? Shade.ink;
  Color get shade => ground ?? (Shade.night ? const Color(0xff110e17) : const Color(0xffdfba70));

  static final _blade = Path()
    ..moveTo(-7, -148)
    ..lineTo(7, -148)
    ..lineTo(14, -132)
    ..lineTo(14, -2)
    ..quadraticBezierTo(0, 6, -14, -2)
    ..lineTo(-14, -132)
    ..close();
  static final _side = Path()
    ..moveTo(4, -146)
    ..lineTo(7, -146)
    ..lineTo(14, -132)
    ..lineTo(14, -2)
    ..quadraticBezierTo(9, 2, 4, 3)
    ..close();
  static final _rope = Path()
    ..moveTo(19, 58)
    ..quadraticBezierTo(195, 92, 371, 58);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 390);
    for (final (x, turn) in const [(32.0, -4.0), (358.0, 4.0)]) {
      canvas
        ..save()
        ..translate(x, 250)
        ..rotate(turn * pi / 180)
        ..drawOval(Rect.fromCenter(center: const Offset(0, 4), width: 60, height: 14), Paint()..color = shade)
        ..drawRRect(RRect.fromLTRBR(-5, -206, 5, -144, const Radius.circular(5)), Paint()..color = const Color(0xff7a3a55));
      final grip = Paint()
        ..color = const Color(0xff54284a)
        ..strokeWidth = 2.5;
      for (final y in const [-196.0, -184.0, -172.0]) {
        canvas.drawLine(Offset(-5, y), Offset(5, y), grip);
      }
      canvas
        ..drawPath(_blade, Paint()..color = const Color(0xffe8b765))
        ..drawPath(_side, Paint()..color = const Color(0xffcf9447))
        ..restore();
    }
    canvas.drawPath(
      _rope,
      Paint()
        ..color = rope
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );
  }

  @override
  bool shouldRepaint(Bats old) => false;
}

class Pegs extends CustomPainter {
  const Pegs(this.shirts);
  final int shirts;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 390);
    final edge = Paint()
      ..color = const Color(0xffa8742f)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (final (x, y) in switch (shirts) {
      0 => const <(double, double)>[],
      1 => const [(170.0, 66.0), (220.0, 66.0)],
      _ => const [(101.0, 62.0), (150.0, 68.0), (240.0, 68.0), (289.0, 62.0)],
    }) {
      final peg = RRect.fromRectAndRadius(Rect.fromLTWH(x - 3, y, 6, 17), const Radius.circular(2.5));
      canvas
        ..drawRRect(peg, Paint()..color = Shade.gold)
        ..drawRRect(peg, edge);
    }
  }

  @override
  bool shouldRepaint(Pegs old) => old.shirts != shirts;
}
