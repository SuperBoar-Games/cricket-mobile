/// The matches of a cup: the one that counts now, the way of a team through its season, and all rounds.
library;

import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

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

/// A side of a match and the jersey it wears in it.
typedef Shirts = ({Team team, String jersey});

List<Shirts> kitsOf(Cup cup, Fixture f) {
  final home = cup.team(f.home), away = cup.team(f.away);
  if (home == null || away == null) return const [];
  return [
    (team: home, jersey: home.jersey),
    (team: away, jersey: away.jersey == home.jersey ? away.backupJersey ?? away.jersey : away.jersey),
  ];
}

/// "won by 4 wickets", as the [team] sees it.
String howOf(Cup cup, Score r, {required int team}) {
  final name = cup.team(r.winner)?.name, text = r.text;
  if (name != null && text.startsWith('$name won')) return '${r.winner == team ? 'won' : 'lost'}${text.substring(name.length + 4)}';
  return text.isEmpty ? '' : text[0].toLowerCase() + text.substring(1);
}

String _place(Cup cup, int team) {
  final at = cup.table.indexWhere((s) => s.team == team), row = at < 0 ? null : cup.table[at];
  if (row == null || row.played == 0) return 'Not played yet';
  final n = at + 1, end = n ~/ 10 % 10 == 1 ? 'th' : const {1: 'st', 2: 'nd', 3: 'rd'}[n % 10] ?? 'th';
  return '$n$end, ${count(row.points, 'point')}';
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
    ..addListener(() => setState(() {}));
  int? _team;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room, cup = room.cup, you = room.you, done = _tabs.index == 1;
    final own = room.own, champion = cup.team(cup.champion);
    final next = nextOf(cup.fixtures.where((f) => f.has(own?.id))) ?? nextOf(cup.fixtures);
    // Who has no team here follows the first of the table.
    final followed = cup.team(_team) ?? own ?? cup.team(cup.table.firstOrNull?.team);
    final lists = _team == null ? _rounds(context, done) : _ofTeam(context, _team!, done);
    return Beach(
      refresh: room.ask,
      child: LayoutBuilder(
        builder: (context, box) => CustomScrollView(
          key: const PageStorageKey('matches'),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: [
                    if (champion != null) _Won(cup, champion) else if (next != null) _Next(room, next),
                    if (followed != null) SeasonWay(room, followed),
                    if (you.can('times') && cup.rounds.any((r) => r.open))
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
                      Pick<int?>(_team, {null: 'All teams', for (final t in cup.teams) t.id: t.name}, (t) => setState(() => _team = t)),
                    ],
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.separated(
                itemCount: max(1, lists.length),
                itemBuilder: (_, i) => lists.isEmpty
                    ? SandCard([
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(done ? 'No match has been played yet.' : 'No matches to come.', style: sandText),
                        ),
                      ])
                    : lists[i],
                separatorBuilder: (_, _) => const SizedBox(height: 12),
              ),
            ),
            // A short list keeps the room of a long one, so that the choices above it stay where they are.
            SliverToBoxAdapter(
              child: SizedBox(height: max(24 + MediaQuery.paddingOf(context).bottom, lists.length > 1 ? 0 : box.maxHeight - 220)),
            ),
          ],
        ),
      ),
    );
  }

  /// A round is shown whole, with what was played and what is to come of it.
  List<Widget> _rounds(BuildContext context, bool done) {
    final room = widget.room, cup = room.cup, rounds = <int, List<Fixture>>{}, playoffs = <Fixture>[];
    for (final f in cup.fixtures) {
      f.stage == 'league' ? (rounds[f.round] ??= []).add(f) : playoffs.add(f);
    }
    bool shown(List<Fixture> all) => all.any((f) => (f.result != null) == done);
    final numbers = [...rounds.keys]..sort((a, b) => done ? b - a : a - b);
    final cards = [
      for (final n in numbers)
        if (shown(rounds[n]!)) _RoundCard(room, 'Round $n', rounds[n]!..sort(byTime)),
    ];
    final after = [
      for (final r in cup.rounds)
        if (r.stage != 'league' && !playoffs.any((f) => f.stage == r.stage)) r,
    ];
    final last = done
        ? (shown(playoffs) ? _RoundCard(room, 'Playoffs', playoffs..sort(byTime)) : null)
        : shown(playoffs) || (after.isNotEmpty && cup.champion == null)
        ? _RoundCard(room, 'Playoffs', playoffs..sort(byTime), after: after)
        : null;
    return done ? [?last, ...cards] : [...cards, ?last];
  }

  List<Widget> _ofTeam(BuildContext context, int team, bool done) {
    final matches = [
      for (final f in widget.room.cup.fixtures)
        if (f.has(team) && (f.result != null) == done) f,
    ]..sort((a, b) => done ? byTime(b, a) : byTime(a, b));
    if (matches.isEmpty) return const [];
    return [
      SandCard([for (final f in matches) MatchRow(widget.room, f)]),
    ];
  }
}

class _RoundCard extends StatelessWidget {
  const _RoundCard(this.room, this.title, this.matches, {this.after = const []});
  final Room room;
  final String title;
  final List<Fixture> matches;

  /// Rounds of the playoffs whose teams are not known yet.
  final List<Round> after;

  static const _meet = {
    'q1': '1st against 2nd of the table',
    'elim': '3rd against 4th of the table',
    'q2': 'Loser of qualifier 1 against winner of the eliminator',
    'final': 'Winners of the two qualifiers',
  };

  @override
  Widget build(BuildContext context) {
    final days = {
      for (final f in matches)
        if (f.startsAt case final at?) dayText(context, at),
    };
    final one = title != 'Playoffs' && days.length == 1 ? days.first : null;
    return SandCard([
      Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 2),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 12,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: big(22, color: Shade.dark)),
            ),
            if (one != null) Text(one, style: sandText),
          ],
        ),
      ),
      for (final f in matches) MatchRow(room, f, underDay: one != null),
      for (final r in after)
        SandRow(
          stages[r.stage] ?? '',
          about: '${_meet[r.stage]}, ${r.startsAt == null ? 'no date yet' : whenMid(context, r.startsAt!)}',
          last: r == after.last,
        ),
    ]);
  }
}

// ---------- The match that counts now ----------

/// The shirts on their line between two bats, under the sky of the hour, and on the dark below it what there is to know and
/// to do.
class _Stage extends StatelessWidget {
  const _Stage(this.shirts, this.night, this.rows);
  final List<(String, String)> shirts;
  final bool night;
  final List<Widget> rows;

  /// Units of the drawing above the bats that are left out, and its whole height.
  static const _cut = 26.0, _high = 262.0;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: const BorderRadius.all(Radius.circular(18)),
    child: ColoredBox(
      color: Shade.dark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: LayoutBuilder(
              builder: (_, box) {
                // A wide card keeps the height of the scene and shows more sky beside it.
                final u = unitOf(box.maxWidth, 1.15), size = Size(390 * u, 252 * u), wide = 122 * u, two = shirts.length > 1;
                return SizedBox(
                  height: (_high - _cut) * u,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _Ground(night, u),
                      child: OverflowBox(
                        alignment: Alignment.bottomCenter,
                        minHeight: _high * u,
                        maxHeight: _high * u,
                        minWidth: size.width,
                        maxWidth: size.width,
                        child: Stack(
                          children: [
                            CustomPaint(
                              size: size,
                              painter: Bats(rope: night ? Shade.cream : Shade.dark, shade: const Color(0x40502c1c)),
                            ),
                            for (final (i, (jersey, emblem)) in shirts.indexed)
                              Positioned(
                                left: (two ? 125 + 140.0 * i : 195) * u - wide / 2,
                                top: (two ? 66 : 70) * u,
                                child: Transform.rotate(
                                  alignment: Alignment.topCenter,
                                  angle: two ? (i == 0 ? 0.07 : -0.07) : 0,
                                  child: Shirt(jersey, emblem, size: wide * 310 / 272),
                                ),
                              ),
                            CustomPaint(size: size, painter: Pegs(shirts.length)),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          OnSea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A sunset with hills for a match in daylight, or a ground under its lamps, and the sand in front.
class _Ground extends CustomPainter {
  const _Ground(this.night, this.unit);
  final bool night;
  final double unit;

  static const _dusk = [Color(0xff2b2140), Color(0xff573049), Color(0xffa04a50)];
  static const _day = [Color(0xfff08a4e), Color(0xfff9c77e), Color(0xfffbe3b0)];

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
            night ? const [Color(0xff9a6a52), Color(0xffc08a5c)] : const [Color(0xffe9c27c), Color(0xffdcb06c)],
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
    return _Stage(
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

class _Next extends StatelessWidget {
  const _Next(this.room, this.fixture);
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
    return _Stage(
      [for (final k in kits) (k.jersey, k.team.emblem)],
      !f.day,
      [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [for (final k in kits) Expanded(child: _side(context, k.team))],
        ),
        const SizedBox(height: 12),
        _When(f),
        const SizedBox(height: 4),
        Text(
          [
            stageText(f),
            f.ground,
            '${const {'flat': 'Flat', 'green': 'Green', 'dry': 'Crumbling'}[f.pitch] ?? 'Sporting'} pitch, ${f.day ? 'in daylight' : 'under lights'}',
          ].join('\n'),
          textAlign: TextAlign.center,
          style: seaText,
        ),
        if (asked != null && !live)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${asked == room.you.team ? 'You ask' : '${cup.team(asked)?.name} ask'} to play ${whenMid(context, f.askedFor!)} instead.',
              textAlign: TextAlign.center,
              style: seaText.copyWith(color: Shade.gold, fontWeight: FontWeight.w600),
            ),
          ),
        if (f.playsAt case final at? when !live)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'If nobody starts it by ${whenMid(context, at)}, it is played with the saved teams.',
              textAlign: TextAlign.center,
              style: seaText,
            ),
          ),
        const SizedBox(height: 14),
        _actions(context, p),
      ],
    );
  }

  Widget _side(BuildContext context, Team team) {
    final form = room.cup.table.where((s) => s.team == team.id).firstOrNull?.form ?? const [];
    return Column(
      spacing: 4,
      children: [
        // Half a card has no room for a longer word in larger letters.
        Text(
          team.name,
          textAlign: TextAlign.center,
          textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4),
          style: big(21, color: Shade.cream),
        ),
        Text(_place(room.cup, team.id), textAlign: TextAlign.center, style: seaText),
        if (form.isNotEmpty) LastResults(form),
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
    if (p != null && p.can('declineMove')) {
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
        ],
      );
    }
    if (f.startsAt == null && room.you.can('times')) return button('Set the match dates', () => open<void>(context, DatesPage(room)));
    if (!yours || p == null) return button('Open the match', page);
    final picks = p.saved == null && p.can('saveTeam'), late = f.startsAt?.isBefore(DateTime.now()) ?? false;
    Future<void> play() async {
      final Json made = await room.api.call('POST', '/v1/cups/${room.id}/fixtures/${f.id}/match');
      if (context.mounted) openMatch(context, made['id']);
    }

    final team = button(picks ? 'Choose your team' : 'Change your team', page, main: picks && !late);
    return Abreast(picks && !late ? [team, Go('Play now', play, primary: false)] : [Go('Play now', play), team]);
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
          Text(
            about,
            textAlign: TextAlign.center,
            style: seaText.copyWith(fontSize: 16, color: Shade.cream, fontWeight: FontWeight.w600),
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
  int? fixture,
  int? match,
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

  static const _above = 44.0, _band = 60.0, _rise = 17.0, _least = 64.0;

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
    if (s.match case final match?) return openMatch(context, match);
    if (s.fixture case final fixture?) open<void>(context, FixturePage(widget.room, fixture)).ignore();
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
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5), large = scaler.scale(1);
    final (ys, base) = _levels(stops);
    final high = _above + _band + 28 + 38 * large;
    return SandCard([
      TapRegion(
        onTapOutside: (_) => _hide(),
        child: LayoutBuilder(
          builder: (context, box) {
            final each = max(box.maxWidth / stops.length, _least * large), whole = each * stops.length;
            final next = stops.indexWhere((s) => s.state == _State.now), goal = next < 0 ? stops.length - 1 : next;
            final along = _along ??= ScrollController(
              initialScrollOffset: ((goal + 0.5) * each - box.maxWidth / 2).clamp(0, max(0, whole - box.maxWidth)),
            );
            return Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.end,
                        spacing: 12,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              team.id == widget.room.you.team ? 'Your season' : 'Season of ${team.name}',
                              style: big(22, color: Shade.dark),
                            ),
                          ),
                          Text('$played of ${stops.length - 1} played', style: sandText),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: high,
                      child: SingleChildScrollView(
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
                    ),
                  ],
                ),
                for (final left in const [true, false])
                  Positioned(
                    left: left ? 0 : null,
                    right: left ? null : 0,
                    bottom: 0,
                    height: high,
                    width: 28,
                    child: IgnorePointer(
                      child: ListenableBuilder(
                        listenable: along,
                        builder: (_, _) => Opacity(
                          opacity: ((left ? _off(along) : whole - box.maxWidth - _off(along)) / 24).clamp(0, 1),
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
                  ),
                if (_last < stops.length)
                  Positioned.fill(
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
      ),
    ]);
  }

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
    final rise = min(_rise, _band / max(1, top - foot)), start = _above + (_band - rise * (top - foot)) / 2;
    return ([for (final l in levels) start + (top - l) * rise], start + top * rise);
  }

  Widget _stop(int i, _Stop s, TextScaler scaler) {
    final now = s.state == _State.now, reached = s.state == _State.reached, kit = s.kit;
    final mark = _marks[s.state];
    final disc = now ? 62.0 : (kit == null ? (reached ? 54.0 : 42.0) : null);
    Widget badge(double size, Color color, Widget? child) => DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: now ? Shade.dark : SandCard.ground.color!, width: 2, strokeAlign: BorderSide.strokeAlignOutside),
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
              decoration: BoxDecoration(color: reached ? Shade.gold : (now ? Shade.dark : Shade.dark2), shape: BoxShape.circle),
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
              offset: Offset(0, now ? -6 : -14),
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
                        color: k == 0 ? Shade.dark : Shade.onSand,
                        fontWeight: k == 0 ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                ],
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
          ..color = Shade.dark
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
          decoration: const BoxDecoration(
            color: Shade.dark,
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
                        child: const ColoredBox(color: Shade.dark, child: SizedBox.square(dimension: 12)),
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
    if (own.isNotEmpty)
      (
        state: champion?.id == team.id ? _State.reached : _State.ahead,
        kit: null,
        first: toCome
            ? 'Playoffs'
            : champion?.id == team.id
            ? 'Champions'
            : 'Trophy',
        second: null,
        name: toCome ? 'Playoffs' : 'The trophy',
        about: champion != null
            ? 'won by ${champion.name}'
            : toCome
            ? 'after the league'
            : 'still to be won',
        fixture: null,
        match: null,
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
  final day = at == null ? 'No date' : MaterialLocalizations.of(context).formatShortMonthDay(at);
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
    fixture: f.id,
    match: f.match,
    asked: r == null && f.askedBy != null && f.askedBy != team.id,
  );
}
