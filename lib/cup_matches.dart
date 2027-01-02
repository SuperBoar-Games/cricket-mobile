/// The matches of a cup: the one that counts now, the way of a team through its season, and all rounds.
library;

import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'calendar.dart';
import 'fixture.dart';
import 'fixtures.dart';
import 'frame.dart';
import 'home.dart' show Bats, Pegs;
import 'models.dart';
import 'motion.dart';
import 'room.dart';
import 'scene.dart';
import 'sections.dart';
import 'session.dart';
import 'table.dart' show LastResults;
import 'theme.dart';
import 'widgets.dart';

/// Matches in the order in which they are played.
int byTime(Fixture a, Fixture b) {
  final x = a.startsAt, y = b.startsAt;
  return x == null || y == null || x == y ? (a.round - b.round == 0 ? a.id - b.id : a.round - b.round) : x.compareTo(y);
}

bool _live(Fixture f) => f.result == null && f.startedAt != null;

/// The one that counts now of [matches]: the one being played, else the next.
Fixture? nextOf(Iterable<Fixture> matches) {
  final open = [
    for (final f in matches)
      if (f.result == null) f,
  ]..sort((a, b) => _live(a) == _live(b) ? byTime(a, b) : (_live(a) ? -1 : 1));
  return open.firstOrNull;
}

// ---------- The page ----------

class CupMatches extends StatefulWidget {
  const CupMatches(this.room, {super.key});
  final Room room;

  @override
  State<CupMatches> createState() => _CupMatchesState();
}

class _CupMatchesState extends State<CupMatches> with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this, initialIndex: widget.room.cup.champion == null ? 0 : 1)
    ..addListener(() => _show(_team));
  final _scroll = ScrollController(), _above = GlobalKey();
  int? _team;

  @override
  void dispose() {
    _tabs.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Another list is read from its head, unless that is still further down.
  void _show(int? team) {
    setState(() => _team = team);
    final head = _top + (_above.currentContext?.size?.height ?? 0);
    if (_scroll.hasClients && _scroll.offset > head) _scroll.jumpTo(head);
  }

  static const _top = 10.0;

  @override
  Widget build(BuildContext context) {
    final room = widget.room, cup = room.cup, you = room.you, done = _tabs.index == 1;
    final own = room.own, champion = cup.team(cup.champion);
    final next = nextOf(cup.fixtures.where((f) => f.has(own?.id))) ?? nextOf(cup.fixtures);
    // Who has no team here follows the first of the table.
    final followed = own ?? cup.team(cup.table.firstOrNull?.team);
    final lists = _team == null ? _rounds(context, done) : _ofTeam(context, _team!, done);
    return Beach(
      refresh: room.ask,
      child: LayoutBuilder(
        builder: (context, box) => CustomScrollView(
          key: const PageStorageKey('matches'),
          controller: _scroll,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, _top, 16, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  key: _above,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: [
                    if (champion != null) ...[
                      _Won(cup, champion),
                      if (cup.fixtures.where((f) => f.stage == 'final' && f.result != null).firstOrNull case final f?)
                        RoundCard(room, 'The final', [f]),
                    ] else if (next != null)
                      NextMatch(room, next),
                    if (followed != null) SeasonWay(room, followed),
                    // Without a date the next match has this as its button.
                    if (you.can('times') && cup.rounds.any((r) => r.open) && (next?.startsAt != null || next?.startedAt != null))
                      SandCard([
                        SandRow(
                          'Match dates',
                          about: switch (cup.rounds.where((r) => r.open && r.startsAt == null).length) {
                            0 => 'Every round has its date',
                            final n => '${count(n, 'round')} without a date',
                          },
                          lead: const Icon(Icons.event_outlined),
                          onTap: () => open<void>(context, DatesPage(room)),
                          last: true,
                        ),
                      ]),
                  ],
                ),
              ),
            ),
            PinnedHeaderSliver(
              child: ColoredBox(
                color: Shade.sand,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [
                      NameBar(const ['To come', 'Results'], controller: _tabs, height: 46, ground: nameGround),
                      Pick<int?>(_team, {null: 'All teams', for (final t in cup.teams) t.id: t.name}, _show),
                    ],
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.builder(
                itemCount: max(1, lists.length),
                itemBuilder: (_, i) =>
                    lists.isEmpty ? SandCard([Blank(done ? 'No match has been played yet.' : 'Every match is played.')]) : lists[i],
              ),
            ),
            // A short list keeps the room of a long one, so that the choices above it stay where they are.
            SliverToBoxAdapter(
              child: SizedBox(height: max(24 + MediaQuery.paddingOf(context).bottom, box.maxHeight - 120 - 100 * max(1, lists.length))),
            ),
          ],
        ),
      ),
    );
  }

  /// Of a round under way each match stands where it belongs: with those to come, or with the results.
  List<Widget> _rounds(BuildContext context, bool done) {
    final room = widget.room, cup = room.cup, rounds = <int, List<Fixture>>{}, playoffs = <Fixture>[];
    for (final f in cup.fixtures) {
      if ((f.result != null) == done) f.stage == 'league' ? (rounds[f.round] ??= []).add(f) : playoffs.add(f);
    }
    final numbers = [...rounds.keys]..sort((a, b) => done ? b - a : a - b);
    final cards = [for (final n in numbers) RoundCard(room, roundName(rounds[n]!.first), rounds[n]!..sort(byTime))];
    final after = [
      if (!done && cup.champion == null)
        for (final r in cup.rounds)
          if (r.stage != 'league' && !cup.fixtures.any((f) => f.stage == r.stage)) r,
    ];
    final last = playoffs.isEmpty && after.isEmpty
        ? null
        : RoundCard(room, 'Playoffs', playoffs..sort((a, b) => done ? byTime(b, a) : byTime(a, b)), after: after);
    return done ? [?last, ...cards] : [...cards, ?last];
  }

  List<Widget> _ofTeam(BuildContext context, int team, bool done) {
    final matches = [
      for (final f in widget.room.cup.fixtures)
        if (f.has(team) && (f.result != null) == done) f,
    ]..sort((a, b) => done ? byTime(b, a) : byTime(a, b));
    if (matches.isEmpty) return const [];
    return [
      SandCard([for (final f in matches) MatchRow(widget.room, f, of: team, last: f == matches.last)]),
    ];
  }
}

/// The matches of one round, or of the playoffs, whose rows then say which each is.
class RoundCard extends StatelessWidget {
  const RoundCard(this.room, this.title, this.matches, {super.key, this.after = const []});
  final Room room;
  final String title;
  final List<Fixture> matches;

  /// Rounds of the playoffs whose teams are not known yet.
  final List<Round> after;

  static const _meet = {
    'q1': ['1st of the table', '2nd of the table'],
    'elim': ['3rd of the table', '4th of the table'],
    'q2': ['Loser of qualifier 1', 'Winner of the eliminator'],
    'final': ['Winner of qualifier 1', 'Winner of qualifier 2'],
  };

  /// The team that a playoff already played sends there: of [_meet] the first or the second.
  Team? _sent(String stage, int k) {
    if (stage != 'q2' && stage != 'final') return null;
    final from = k == 0
        ? 'q1'
        : stage == 'final'
        ? 'q2'
        : 'elim';
    final f = room.cup.fixtures.where((f) => f.stage == from).firstOrNull, winner = f?.result?.winner;
    if (f == null || winner == null) return null;
    return room.cup.team(stage == 'q2' && k == 0 ? (winner == f.home ? f.away : f.home) : winner);
  }

  @override
  Widget build(BuildContext context) {
    // Without a date a match can still be played, and then the start counts.
    final times = {
      for (final f in matches)
        if (f.result != null)
          if (f.startsAt ?? f.startedAt case final at?) dayText(context, at) else ''
        else if (f.startedAt == null)
          f.startsAt == null ? 'No date yet' : when(context, f.startsAt!),
    };
    final one = matches.every((f) => f.stage == 'league') && times.length == 1 && times.first.isNotEmpty ? times.first : null;
    return SandPart(title, aside: one == null ? null : Text(one), [
      for (final f in matches)
        MatchRow(
          room,
          f,
          inRound: f.stage == 'league',
          staged: f.stage != 'league' && matches.length + after.length > 1,
          timed: one != null,
          last: f == matches.last && after.isEmpty,
        ),
      for (final r in after)
        SandLine(
          last: r == after.last,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text(stages[r.stage] ?? '', style: bold.copyWith(fontSize: 16)),
              Text(r.startsAt == null ? 'No date yet' : when(context, r.startsAt!), style: sandText),
              for (final (k, who) in (_meet[r.stage] ?? const <String>[]).indexed)
                Row(
                  spacing: 10,
                  children: [
                    if (_sent(r.stage, k) case final team?) ...[
                      Shirt(team.jersey, team.emblem, size: 34),
                      Expanded(child: Text(team.name, style: bold.copyWith(fontSize: 16))),
                    ] else ...[
                      Opacity(opacity: 0.55, child: ShirtBack(null, size: 34)),
                      Expanded(child: Text(who, style: sandText.copyWith(fontSize: 16))),
                    ],
                  ],
                ),
            ],
          ),
        ),
    ]);
  }
}

// ---------- The match that counts now ----------

/// The shirts on their line between two bats, under the sky of the hour, and on the dark below it what there is to know and
/// to do.
class StageCard extends StatelessWidget {
  const StageCard(
    this.shirts,
    this.night,
    this.rows, {
    super.key,
    this.signs = const [],
    this.onTap,
    this.bare = false,
    this.size = 1,
    this.wicket,
  });
  final List<(String, String?)> shirts;

  /// Of the drawing, for a card that shares the first screen with a list.
  final double size;

  /// Where there are no shirts to hang on a line: the stumps alone, [Wicket.down] or not.
  final Wicket? wicket;

  /// [bare] is for a sheet, which is as dark as the card: there the picture is round by itself.
  final bool night, bare;
  final List<Widget> rows;

  /// One for each shirt, over its hem.
  final List<Widget?> signs;

  /// For a card that is one button as a whole.
  final VoidCallback? onTap;

  /// Units of the drawing above the bats that are left out, and its whole height.
  static const _cut = 26.0, _high = 262.0;

  @override
  Widget build(BuildContext context) {
    const round = BorderRadius.all(Radius.circular(18));
    final picture = LayoutBuilder(builder: (_, box) => _scene(unitOf(box.maxWidth, 1.15) * size));
    final card = ClipRRect(
      borderRadius: round,
      child: ColoredBox(
        color: Shade.box,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (bare) ClipRRect(borderRadius: round, child: picture) else picture,
            OnSea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(bare ? 0 : 16, 14, bare ? 0 : 16, bare ? 0 : 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
              ),
            ),
          ],
        ),
      ),
    );
    if (onTap == null) return card;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Give(GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: card)),
      ),
    );
  }

  /// A wide card keeps the height of the scene and shows more sky beside it.
  Widget _scene(double u) {
    final size = Size(390 * u, 252 * u), wide = 122 * u, two = shirts.length > 1, room = (two ? 140 : 280) * u;
    double middle(int i) => (two ? 125 + 140.0 * i : 195) * u;
    return SizedBox(
      height: (_high - _cut) * u,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _Ground(night, u),
          child: wicket != null
              ? Align(
                  alignment: const Alignment(0, 0.72),
                  child: CustomPaint(size: wicket!.box(162.5 * u), painter: wicket),
                )
              : OverflowBox(
                  alignment: Alignment.bottomCenter,
                  minHeight: _high * u,
                  maxHeight: _high * u,
                  minWidth: size.width,
                  maxWidth: size.width,
                  child: Stack(
                    children: [
                      CustomPaint(
                        size: size,
                        painter: Bats(cord: night ? Shade.cream : Shade.ink, ground: const Color(0x40502c1c)),
                      ),
                      for (final (i, (jersey, emblem)) in shirts.indexed)
                        Positioned(
                          left: middle(i) - wide / 2,
                          top: (two ? 66 : 70) * u,
                          child: ExcludeSemantics(
                            child: Transform.rotate(
                              alignment: Alignment.topCenter,
                              angle: two ? (i == 0 ? 0.07 : -0.07) : 0,
                              child: Shirt(jersey, emblem, size: wide * 310 / 272),
                            ),
                          ),
                        ),
                      CustomPaint(size: size, painter: Pegs(shirts.length)),
                      for (final (i, sign) in signs.indexed)
                        if (sign != null)
                          Positioned(
                            left: middle(i) - room / 2,
                            width: room,
                            top: 214 * u,
                            child: FractionalTranslation(
                              translation: const Offset(0, -0.5),
                              child: Center(
                                heightFactor: 1,
                                child: FittedBox(fit: BoxFit.scaleDown, child: sign),
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

/// A sunset with hills for a match in daylight, or a ground under its lamps, and the sand in front.
class _Ground extends CustomPainter {
  const _Ground(this.night, this.unit);
  final bool night;
  final double unit;

  static const _dusk = [Color(0xff2b2140), Color(0xff573049), Color(0xffa04a50)];
  static List<Color> get _day => Shade.night ? Shade.sky : const [Color(0xfff08a4e), Color(0xfff9c77e), Color(0xfffbe3b0)];

  @override
  void paint(Canvas canvas, Size size) {
    final horizon = size.height - 74 * unit, middle = size.width / 2;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawRect(
        Rect.fromLTRB(0, 0, size.width, horizon),
        Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, horizon), night ? _dusk : _day, const [0, 0.6, 1]),
      );
    if (night) {
      for (final (x, turn) in [(size.width * 0.2, 1.0), (size.width * 0.8, -1.0)]) {
        final head = Offset(x, 30 * unit);
        canvas
          ..drawPath(
            Path()
              ..moveTo(head.dx - 14 * unit, head.dy)
              ..lineTo(head.dx + 14 * unit, head.dy)
              ..lineTo(middle + (110 - 60 * turn) * unit, horizon)
              ..lineTo(middle - (110 + 60 * turn) * unit, horizon)
              ..close(),
            Paint()..shader = ui.Gradient.linear(head, Offset(middle, horizon), const [Color(0x38fff1c9), Color(0x00fff1c9)]),
          )
          ..drawLine(
            head,
            Offset(x, horizon),
            Paint()
              ..color = const Color(0xff1f1830)
              ..strokeWidth = 4 * unit,
          )
          ..drawRRect(
            RRect.fromRectAndRadius(Rect.fromCenter(center: head, width: 38 * unit, height: 16 * unit), Radius.circular(3 * unit)),
            Paint()..color = const Color(0xff1f1830),
          );
        for (final dx in const [-11.0, 0.0, 11.0]) {
          canvas.drawCircle(head + Offset(dx * unit, 0), 4 * unit, Paint()..color = Shade.sun);
        }
      }
    } else {
      canvas.drawCircle(Offset(middle, horizon - 34 * unit), 46 * unit, Paint()..color = Shade.sun);
    }
    final hills = Path()..moveTo(0, horizon);
    for (var x = 0.0; x < size.width; x += 160 * unit) {
      hills
        ..relativeQuadraticBezierTo(40 * unit, -30 * unit, 80 * unit, -12 * unit)
        ..relativeQuadraticBezierTo(40 * unit, -18 * unit, 80 * unit, 12 * unit);
    }
    canvas
      ..drawPath(hills..close(), Paint()..color = night ? const Color(0xff3a2740) : Shade.hills)
      ..drawRect(
        Rect.fromLTRB(0, horizon, size.width, size.height),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, horizon),
            Offset(0, size.height),
            night
                ? const [Color(0xff9a6a52), Color(0xffc08a5c)]
                : Shade.night
                ? const [Color(0xff3a2f44), Color(0xff2b2334)]
                : const [Color(0xffe9c27c), Color(0xffdcb06c)],
          ),
      );
  }

  @override
  bool shouldRepaint(_Ground old) => old.night != night || old.unit != unit;
}

class _Won extends StatelessWidget {
  const _Won(this.cup, this.team);
  final Cup cup;
  final Team team;

  @override
  Widget build(BuildContext context) {
    final last = cup.fixtures.where((f) => f.stage != 'league' && f.result != null).toList()..sort(byTime);
    return StageCard(
      [(team.jersey, team.emblem)],
      false,
      [
        Text(
          '${team.name} are champions',
          textAlign: TextAlign.center,
          style: big(28, color: Shade.gold),
        ),
        if (last.lastOrNull case final f?)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('${stageText(f)}: ${f.result!.text}', textAlign: TextAlign.center, style: seaText),
          ),
        if (team.slogan case final slogan? when slogan.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '“$slogan”',
              textAlign: TextAlign.center,
              style: seaText.copyWith(color: Shade.cream),
            ),
          ),
      ],
    );
  }
}

class NextMatch extends StatelessWidget {
  const NextMatch(this.room, this.fixture, {super.key});
  final Room room;
  final Fixture fixture;

  @override
  Widget build(BuildContext context) {
    final f = fixture;
    if (_live(f) || !f.has(room.you.team)) return _stage(context, null);
    return Fetch(
      '/v1/cups/${room.id}/fixtures/${f.id}',
      key: ValueKey(f.id),
      version: room.version,
      instead: (context, _) => _stage(context, null),
      (context, answer, _) => _stage(context, Preparation(answer)),
    );
  }

  Widget _stage(BuildContext context, Preparation? p) {
    final cup = room.cup, f = fixture, live = _live(f), asked = f.askedBy;
    final kits = kitsOf(cup, f);
    return StageCard(
      [for (final k in kits) (k.jersey, k.team.emblem)],
      !f.day,
      [
        _sides(context, kits),
        const SizedBox(height: 12),
        _When(f),
        const SizedBox(height: 4),
        Text(
          [stageText(f), f.ground, f.calendar == null ? '${pitchWord(f.pitch)} pitch' : surfaceOf(f), venueTime(context, f)].join('\n'),
          textAlign: TextAlign.center,
          style: seaText,
        ),
        if (asked != null && !live)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${asked == room.you.team ? 'You ask' : '${cup.team(asked)?.name} ask'} for a new time:\n${when(context, f.askedFor!)}',
              textAlign: TextAlign.center,
              style: seaText.copyWith(color: Shade.gold, fontWeight: FontWeight.w600),
            ),
          ),
        if (_starts(context) case final words? when !live)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(words, textAlign: TextAlign.center, style: seaText),
          ),
        const SizedBox(height: 14),
        _actions(context, p),
      ],
    );
  }

  /// How it starts, in one line: its hour stands above.
  String? _starts(BuildContext context) {
    final rival = fixture.earlyWith(room.cup, room.you.team), at = fixture.playsAt, start = fixture.startsAt;
    if (at == null) return rival == null ? null : 'Starts as soon as $rival accepts.';
    final then = start != null && at.isAtSameMomentAs(start) ? 'then' : whenMid(context, at);
    return 'Starts by itself $then${rival == null ? '' : ', or as soon as $rival accepts'}.';
  }

  Widget _sides(BuildContext context, List<Shirts> kits) {
    final teams = [for (final k in kits) k.team];
    final standings = [for (final team in teams) room.cup.table.where((s) => s.team == team.id).firstOrNull];
    // Each side keeps to its own half, with the sign between the names.
    Widget pair(List<Widget> sides, {bool sign = false}) => Row(
      crossAxisAlignment: sign ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Expanded(child: sides.first),
        SizedBox(
          width: 36,
          child: sign
              ? Container(
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Shade.cream.withValues(alpha: 0.14), shape: BoxShape.circle),
                  child: Text(
                    'v',
                    textScaler: TextScaler.noScaling,
                    style: big(16, color: Shade.cream),
                  ),
                )
              : null,
        ),
        Expanded(child: sides.last),
      ],
    );
    String standing(int i) {
      final place = placeOf(room.cup, teams[i].id);
      // Before its first match, who leads it.
      if (place == null) return teams[i].id == room.you.team ? 'You' : teams[i].runner;
      return '$place, ${count(standings[i]!.points, 'point').replaceFirst(' ', '\u00a0')}';
    }

    return Column(
      spacing: 4,
      children: [
        pair([
          for (final team in teams)
            Text(
              team.name,
              textAlign: TextAlign.center,
              textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4),
              style: big(21, color: Shade.cream),
            ),
        ], sign: true),
        pair([for (var i = 0; i < teams.length; i++) Text(standing(i), textAlign: TextAlign.center, style: seaText)]),
        if (standings.any((s) => s != null && s.form.isNotEmpty))
          pair([
            for (final s in standings)
              if (s != null && s.form.isNotEmpty) LastResults(s.form, labelInk: Shade.cream) else const SizedBox.shrink(),
          ]),
      ],
    );
  }

  /// First what counts now, and at most one thing beside it. Everything else is on the page of the match.
  Widget _actions(BuildContext context, Preparation? p) {
    final f = fixture, yours = f.has(room.you.team), match = f.match;
    void page() => open<void>(context, FixturePage(room, f.id));
    Widget button(String text, VoidCallback go, {bool main = true}) => Give(
      FilledButton(
        style: main ? null : second,
        onPressed: go,
        child: Text(text, textAlign: TextAlign.center),
      ),
    );
    if (_live(f)) {
      return button(yours ? 'Go to the match' : 'Watch the match', () => match == null ? page() : openMatch(context, match));
    }
    final label = f.playLabel(room.cup, room.you.team);
    Future<void> play() async {
      final Json made = await room.api.call('POST', '/v1/cups/${room.id}/fixtures/${f.id}/match');
      if (context.mounted) openMatch(context, made['id']);
    }

    if (p != null && p.can('declineMove') && f.invitedBy == null) {
      Future<void> answer(String a) =>
          room.act('move', 'POST', 'fixtures/${f.id}/move/answer', {'at': f.askedFor!.toUtc().toIso8601String(), 'answer': a});
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (!p.can('acceptMove') && p.why('acceptMove') != null)
            Text(inLocal(context, p.why('acceptMove')!, p.whyAt('acceptMove')), textAlign: TextAlign.center, style: seaText),
          Abreast([
            Go('Accept new time', p.can('acceptMove') ? () => answer('acceptMove') : null),
            Go('Decline', () => answer('declineMove'), primary: false),
          ]),
          button('Open the match', page, main: false),
          if (label != null && !f.waitsForTeam(label, p)) Go(label, play, primary: false),
        ],
      );
    }
    final undated = f.startsAt == null && f.invitedBy == null && room.you.can('times');
    Widget dates() => button('Set the match dates', () => open<void>(context, DatesPage(room)));
    if (!yours || p == null) return undated ? dates() : button('Open the match', page);
    final picks = !p.signedOff && p.can('saveTeam'), late = f.startsAt?.isBefore(DateTime.now()) ?? false;
    final team = button(picks ? 'Choose your team' : 'Change your team', page, main: picks && !late && !undated);
    final moves = p.can('move') && rescheduled(room.cup, f);
    Widget withTime(Widget first) => moves || undated
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [if (undated) dates(), first, if (moves) button('Reschedule match', () => moveMatch(context, room, f), main: false)],
          )
        : first;
    if (label == null || f.waitsForTeam(label, p)) return withTime(team);
    if (f.invitedBy != null) return Abreast([Go(label, label == 'Invitation sent' ? null : play), team], wide: const [2, 3]);
    return withTime(
      picks && !late || undated
          ? Abreast([team, Go(label, play, primary: false)], wide: const [3, 2])
          : Abreast([Go(label, play), team], wide: const [2, 3]),
    );
  }
}

/// The time until a match, or how it stands with it.
class _When extends StatefulWidget {
  const _When(this.fixture);
  final Fixture fixture;

  @override
  State<_When> createState() => _WhenState();
}

class _WhenState extends State<_When> {
  Timer? _tick;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tick?.cancel();
    _tick = TickerMode.valuesOf(context).enabled ? Timer.periodic(const Duration(seconds: 1), (_) => setState(() {})) : null;
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  static String _left(Duration d) => d.inHours >= 48
      ? '${d.inDays} days'
      : '${d.inHours}:${'${d.inMinutes % 60}'.padLeft(2, '0')}:${'${d.inSeconds % 60}'.padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final f = widget.fixture, at = f.startsAt;
    final left = at == null ? 0 : context.session.link.until(at);
    final (title, about) = _live(f)
        ? ('Being played now', null)
        : at == null
        ? ('No date yet', null)
        : left > 0
        ? (_left(Duration(milliseconds: left)), when(context, at))
        : ('Ready to play', 'Was due ${whenMid(context, at)}');
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(title, style: big(left > 0 ? 40 : 30, color: Shade.gold)),
        ),
        if (about != null)
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              about,
              style: seaText.copyWith(fontSize: 16, color: Shade.cream, fontWeight: FontWeight.w600),
            ),
          ),
      ],
    );
  }
}

// ---------- The way through the season ----------

enum _State { won, lost, tied, none, now, ahead, reached }

typedef _Stop = ({
  _State state,

  /// The rival. Without one it is the trophy.
  Shirts? kit,
  String first,
  String? second,
  String name,
  String about,
  Fixture? fixture,
  bool asked,
});

const _marks = {_State.won: 'W', _State.lost: 'L', _State.tied: 'T', _State.none: 'N'};

/// The season of a [team] in a card of its own: the rival of each match, and at the end the trophy. The line rises after a
/// win and falls after a loss, so its shape is the season; from the next match on it is level. It begins at the next match.
class SeasonWay extends StatefulWidget {
  const SeasonWay(this.room, this.team, {super.key});
  final Room room;
  final Team team;

  @override
  State<SeasonWay> createState() => _SeasonWayState();
}

class _SeasonWayState extends State<SeasonWay> {
  ScrollController? _along;

  /// The stop whose sign is shown, and the one it was at before.
  int? _shown;
  int _last = 0;

  static const _above = 44.0, _band = 44.0, _rise = 17.0, _least = 64.0;

  /// What a [SandCard] leaves free beside and below its rows.
  static const _side = 16.0, _foot = 10.0;

  /// How far the words of a stop reach up under its picture.
  static double _tuck(_Stop s) => s.state == _State.now ? 8 : 14;

  @override
  void didUpdateWidget(SeasonWay old) {
    super.didUpdateWidget(old);
    if (old.team.id != widget.team.id) _shown = null;
  }

  @override
  void dispose() {
    _along?.dispose();
    super.dispose();
  }

  void _hide() => _shown == null ? null : setState(() => _shown = null);

  void _open(_Stop s) {
    _hide();
    if (s.fixture case final fixture?) openFixture(context, widget.room, fixture);
  }

  void _tap(int i, _Stop s) => _shown == i && s.fixture != null
      ? _open(s)
      : setState(() {
          _shown = i;
          _last = i;
        });

  @override
  Widget build(BuildContext context) {
    final cup = widget.room.cup, team = widget.team, stops = _stopsOf(context, cup, team);
    if (stops.length < 2) return const SizedBox.shrink();
    final played = stops.where((s) => _marks.containsKey(s.state)).length;
    final own = [
      for (final f in cup.fixtures)
        if (f.has(team.id)) f,
    ]..sort((a, b) => a.round == b.round ? byTime(a, b) : a.round - b.round);
    final out = _outOf(cup, team, own);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5), large = scaler.scale(1);
    final (ys, base) = _levels(stops);
    final high = stops.indexed.fold(0.0, (most, stop) {
      final (i, s) = stop;
      return max(most, ys[i] + _above - _tuck(s) + (s.second == null ? 1 : 2) * 18 * large + 4);
    });
    return TapRegion(
      onTapOutside: (_) => _hide(),
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth - 2 * _side, each = max(wide / stops.length, _least * large), whole = each * stops.length;
          final next = stops.indexWhere((s) => s.state == _State.now), goal = next < 0 ? stops.length - 1 : next;
          final along = _along ??= ScrollController(initialScrollOffset: ((goal + 0.5) * each - wide / 2).clamp(0, max(0, whole - wide)));
          return Stack(
            children: [
              SandPart(
                team.id == widget.room.you.team ? 'Your season' : 'Season of ${team.name}',
                aside: Text(out ?? '$played of ${stops.where((s) => s.fixture != null).length} played'),
                [
                  SizedBox(
                    height: high,
                    child: Stack(
                      children: [
                        SingleChildScrollView(
                          key: PageStorageKey('season ${team.id}'),
                          controller: along,
                          scrollDirection: Axis.horizontal,
                          child: CustomPaint(
                            painter: _Line(ys, base, each, played),
                            child: SizedBox(
                              width: whole,
                              child: Stack(
                                children: [
                                  for (final (i, s) in stops.indexed)
                                    Positioned(left: i * each, top: ys[i] - _above, width: each, child: _stop(i, s, scaler)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        for (final left in const [true, false]) _fade(along, left, whole - wide),
                      ],
                    ),
                  ),
                ],
              ),
              // Over the heading too, so that it never covers the jersey it speaks of.
              if (_last < stops.length)
                Positioned(
                  left: _side,
                  right: _side,
                  top: 0,
                  bottom: _foot,
                  child: _Sign(
                    stop: stops[_last],
                    at: Offset((_last + 0.5) * each, high - ys[_last] + _above - 8),
                    shown: _shown != null,
                    along: along,
                    onTap: stops[_last].fixture == null ? null : () => _open(stops[_last]),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// The row goes on beyond this edge.
  Widget _fade(ScrollController along, bool left, double most) => Positioned(
    left: left ? 0 : null,
    right: left ? null : 0,
    top: 0,
    bottom: 0,
    width: 28,
    child: IgnorePointer(
      child: ListenableBuilder(
        listenable: along,
        builder: (_, _) => Opacity(
          opacity: ((left ? _off(along) : most - _off(along)) / 24).clamp(0, 1),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: left ? Alignment.centerLeft : Alignment.centerRight,
                end: left ? Alignment.centerRight : Alignment.centerLeft,
                colors: [SandCard.ground.color!, SandCard.ground.color!.withValues(alpha: 0)],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  /// How far down each stop is, and the line where the season began.
  (List<double>, double) _levels(List<_Stop> stops) {
    var level = 0;
    final levels = [
      for (final s in stops)
        level += switch (s.state) {
          _State.won => 1,
          _State.lost => -1,
          _ => 0,
        },
    ];
    final top = levels.fold(0, max), foot = levels.fold(0, min);
    final rise = min(_rise, _band / max(1, top - foot));
    return ([for (final l in levels) _above + (top - l) * rise], _above + top * rise);
  }

  Widget _stop(int i, _Stop s, TextScaler scaler) {
    final now = s.state == _State.now, reached = s.state == _State.reached, kit = s.kit;
    final mark = _marks[s.state];
    final disc = now ? 62.0 : (kit == null ? (reached ? 54.0 : 42.0) : null);
    Widget badge(double size, Color color, Widget? child) => DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: now ? Shade.ink : SandCard.ground.color!, width: 2, strokeAlign: BorderSide.strokeAlignOutside),
      ),
      child: SizedBox.square(
        dimension: size,
        child: Center(child: child),
      ),
    );
    final picture = SizedBox(
      width: 64,
      height: _above * 2,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (disc != null)
            DecoratedBox(
              decoration: BoxDecoration(color: reached ? Shade.gold : (now ? Shade.box : Shade.dark2), shape: BoxShape.circle),
              child: SizedBox.square(dimension: disc),
            ),
          if (kit != null)
            Opacity(
              opacity: s.state == _State.ahead ? 0.62 : 1,
              child: Shirt(kit.jersey, kit.team.emblem, size: now ? 48 : 42),
            )
          else
            Icon(Icons.emoji_events_outlined, size: reached ? 32 : 24, color: reached ? Shade.dark : Shade.cream),
          if (mark != null)
            Positioned(
              right: 4,
              bottom: 18,
              child: badge(
                20,
                switch (s.state) {
                  _State.won => const Color(0xff14532d),
                  _State.lost => Tone.dangerFill,
                  _ => Shade.dark2,
                },
                Text(
                  mark,
                  textScaler: TextScaler.noScaling,
                  style: big(13, color: Tone.onNight),
                ),
              ),
            ),
          if (s.asked) Positioned(right: 6, top: 14, child: badge(12, Shade.gold, null)),
        ],
      ),
    );
    return Semantics(
      button: s.fixture != null,
      label: '${s.name}, ${s.about}',
      onTap: s.fixture == null ? null : () => _open(s),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _tap(i, s),
        child: Column(
          children: [
            AnimatedScale(
              scale: _shown == i ? 1.16 : 1,
              duration: Motion.still ? Duration.zero : Motion.short,
              curve: Curves.easeOut,
              child: picture,
            ),
            Transform.translate(
              offset: Offset(0, -_tuck(s)),
              // The line where the season began would cross the words.
              child: ColoredBox(
                color: SandCard.ground.color!,
                child: Column(
                  children: [
                    for (final (k, text) in [s.first, ?s.second].indexed)
                      Text(
                        text,
                        maxLines: 1,
                        textScaler: scaler,
                        style: figures.copyWith(
                          fontSize: 14,
                          height: 1.25,
                          color: k == 0 ? Shade.ink : Shade.onSand,
                          fontWeight: k == 0 ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

double _off(ScrollController c) => c.hasClients ? c.offset : c.initialScrollOffset;

class _Line extends CustomPainter {
  const _Line(this.ys, this.base, this.each, this.played);
  final List<double> ys;
  final double base, each;
  final int played;

  @override
  void paint(Canvas canvas, Size size) {
    Offset stop(int i) => i < 0 ? Offset(0, base) : Offset((i + 0.5) * each, ys[i]);
    Path way(int from, int to) {
      final path = Path()..moveTo(stop(from - 1).dx, stop(from - 1).dy);
      for (var i = from; i < to; i++) {
        final a = stop(i - 1), b = stop(i), bend = (b.dx - a.dx) / 2;
        path.cubicTo(a.dx + bend, a.dy, b.dx - bend, b.dy, b.dx, b.dy);
      }
      return path;
    }

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(
        Offset(0, base),
        Offset(size.width, base),
        line
          ..color = Shade.line
          ..strokeWidth = 1.5,
      )
      ..drawPath(
        way(0, played),
        line
          ..color = Shade.ink
          ..strokeWidth = 3.4,
      );
    Dots(dotsOn(way(played, ys.length), gap: 8), 1, size: 3.4, color: const Color(0xff8c7763)).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_Line old) => old.each != each || old.played != played || old.base != base || old.ys.length != ys.length;
}

/// What there is to say about a stop, on a sign above it that glides from one to the next and goes along with the row.
class _Sign extends StatelessWidget {
  const _Sign({required this.stop, required this.at, required this.shown, required this.along, required this.onTap});
  final _Stop stop;

  /// The point of the sign: along the row, and up from the foot of the card.
  final Offset at;
  final bool shown;
  final ScrollController along;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final time = Motion.still ? Duration.zero : Motion.short;
    final sign = Semantics(
      liveRegion: true,
      child: GestureDetector(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Shade.box,
            borderRadius: BorderRadius.all(Radius.circular(12)),
            boxShadow: [BoxShadow(color: Color(0x592f2531), offset: Offset(0, 5), blurRadius: 14)],
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: EdgeInsets.fromLTRB(14, 6, onTap == null ? 14 : 6, 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: stop.name,
                            style: const TextStyle(color: Shade.gold, fontWeight: FontWeight.w600),
                          ),
                          TextSpan(text: ', ${stop.about}'),
                        ],
                      ),
                      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4),
                      style: const TextStyle(fontSize: 14.5, height: 1.3, color: Shade.cream),
                    ),
                  ),
                  if (onTap != null) const Icon(Icons.chevron_right, color: Shade.cream),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return IgnorePointer(
      ignoring: !shown,
      child: ExcludeSemantics(
        child: AnimatedOpacity(
          opacity: shown ? 1 : 0,
          duration: time,
          child: TweenAnimationBuilder<Offset>(
            tween: Tween(end: at),
            duration: time,
            curve: Curves.easeOut,
            child: sign,
            builder: (_, at, sign) => ListenableBuilder(
              listenable: along,
              child: sign,
              builder: (_, sign) {
                final x = at.dx - _off(along);
                return Stack(
                  children: [
                    Positioned(
                      left: x - 6,
                      bottom: at.dy - 5,
                      child: Transform.rotate(
                        angle: pi / 4,
                        child: ColoredBox(color: Shade.box, child: SizedBox.square(dimension: 12)),
                      ),
                    ),
                    Positioned.fill(
                      child: CustomSingleChildLayout(delegate: _Over(x, at.dy), child: sign),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Puts the sign above its point, inside the card.
class _Over extends SingleChildLayoutDelegate {
  const _Over(this.x, this.up);
  final double x, up;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints box) => box.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) =>
      Offset((x - child.width / 2).clamp(0, max(0, size.width - child.width)), max(0, size.height - up - child.height));

  @override
  bool shouldRelayout(_Over old) => old.x != x || old.up != up;
}

/// How it ended for a team that can no longer win, or nothing while it can.
String? _outOf(Cup cup, Team team, List<Fixture> own) {
  final last = own.lastOrNull;
  if (last == null || cup.champion == team.id || own.any((f) => f.result == null)) return null;
  if (last.stage == 'league') {
    return cup.fixtures.any((f) => f.stage != 'league') ? 'Finished ${placeOf(cup, team.id)}, out' : null;
  }
  if (last.stage == 'q1' || last.result!.winner == team.id) return null;
  return last.stage == 'final' ? 'Lost the final' : 'Out in ${stageText(last).toLowerCase()}';
}

List<_Stop> _stopsOf(BuildContext context, Cup cup, Team team) {
  final own = [
    for (final f in cup.fixtures)
      if (f.has(team.id)) f,
  ]..sort((a, b) => a.round == b.round ? byTime(a, b) : a.round - b.round);
  final next = nextOf(own), champion = cup.team(cup.champion);
  final toCome =
      champion == null && cup.status == 'league' && own.every((f) => f.stage == 'league') && cup.rounds.any((r) => r.stage != 'league');
  return [
    for (final f in own) _stopOf(context, cup, team, f, f == next),
    if (own.isNotEmpty && _outOf(cup, team, own) == null)
      (
        state: champion?.id == team.id ? _State.reached : _State.ahead,
        kit: null,
        first: toCome
            ? 'Playoffs'
            : champion?.id == team.id
            ? 'Winners'
            : 'Trophy',
        second: null,
        name: toCome ? 'Playoffs' : 'The trophy',
        about: champion != null
            ? 'won by ${champion.name}'
            : toCome
            ? 'after the league'
            : 'still to be won',
        fixture: null,
        asked: false,
      ),
  ];
}

_Stop _stopOf(BuildContext context, Cup cup, Team team, Fixture f, bool next) {
  final r = f.result, mine = f.home == team.id ? 0 : 1, at = f.startsAt, live = _live(f);
  final kits = kitsOf(cup, f), rival = kits.length == 2 ? kits[1 - mine] : null;
  final score = r != null && r.played
      ? [
          for (final i in [mine, 1 - mine]) r.side(i).split(' ').first,
        ]
      : null;
  final day = at != null
      ? MaterialLocalizations.of(context).formatShortMonthDay(at)
      : f.stage == 'league'
      ? stageText(f)
      : 'No date';
  return (
    state: r == null
        ? (next ? _State.now : _State.ahead)
        : r.winner == team.id
        ? _State.won
        : r.winner != null
        ? _State.lost
        : r.played
        ? _State.tied
        : _State.none,
    kit: rival,
    first: score?.first ?? (r != null ? 'No play' : (live ? 'Live' : day)),
    second:
        score?.last ?? (f.stage == 'league' ? null : const {'q1': 'Qual. 1', 'elim': 'Elim.', 'q2': 'Qual. 2', 'final': 'Final'}[f.stage]),
    name: stageText(f),
    about: [
      ?rival?.team.name,
      if (r != null)
        howOf(cup, r, team: team.id)
      else if (live)
        'being played now'
      else if (at == null)
        'no date yet'
      else
        whenMid(context, at),
    ].join(', '),
    fixture: f,
    asked: r == null && f.askedBy != null && f.askedBy != team.id,
  );
}
