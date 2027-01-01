/// A match of the cup as a row, moving one, and setting the dates of all rounds.
library;

import 'package:material_ui/material_ui.dart';

import 'calendar.dart';
import 'cup.dart';
import 'fixture.dart';
import 'frame.dart' show openMatch;
import 'models.dart';
import 'room.dart';
import 'scene.dart';
import 'sections.dart';
import 'theme.dart';
import 'widgets.dart';

const stages = {'q1': 'Qualifier 1', 'elim': 'Eliminator', 'q2': 'Qualifier 2', 'final': 'Final'};

String stageText(Fixture f) => stages[f.stage] ?? 'Round ${f.round}';

/// What your next match needs from you, as the words of its button. The server says so only with the match itself.
String stepOf(Preparation? p) => p == null
    ? 'Open the match'
    : p.can('chooseStrip')
    ? 'Choose the strip'
    : p.saved == null && p.can('saveTeam')
    ? 'Choose your team'
    : 'Open the match';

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
String howOf(Cup cup, Score r, {int? team}) {
  final name = cup.team(r.winner)?.name, text = r.text;
  if (name != null && text.startsWith('$name won')) return '${r.winner == team ? 'won' : 'lost'}${text.substring(name.length + 4)}';
  return text.isEmpty ? '' : text[0].toLowerCase() + text.substring(1);
}

/// The match itself, its scorecard once it is over, and before that the page to get ready for it.
void openFixture(BuildContext context, Room room, Fixture f) =>
    f.match == null ? open<void>(context, FixturePage(room, f.id)).ignore() : openMatch(context, f.match!);

/// "3rd", or null before a team has played.
String? placeOf(Cup cup, int team) {
  final at = cup.table.indexWhere((s) => s.team == team), n = at + 1;
  if (at < 0 || cup.table[at].played == 0) return null;
  return '$n${n ~/ 10 % 10 == 1 ? 'th' : const {1: 'st', 2: 'nd', 3: 'rd'}[n % 10] ?? 'th'}';
}

/// Both teams with their scores or, before the match, their places in the table, and below them when it is or how it ended.
/// The winner is strong, and yours on the dark.
class MatchRow extends StatelessWidget {
  const MatchRow(
    this.room,
    this.fixture, {
    super.key,
    this.of,
    this.inRound = false,
    this.timed = false,
    this.staged = false,
    this.last = false,
    this.note,
    this.watch,
  });
  final Room room;
  final Fixture fixture;
  final String? note;

  /// Opens a match for somebody without an account.
  final void Function(int match)? watch;

  /// The team whose matches all rows are: the result is told from its side, and yours are not dark.
  final int? of;

  /// The name of its round or its time stand above the row already.
  final bool inRound, timed;

  /// Which match of the playoffs it is stands over the teams.
  final bool staged;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final f = fixture, r = f.result, at = f.startsAt, asked = f.askedBy, live = r == null && f.startedAt != null;
    final own = of == null && f.has(room.you.team), ink = own ? Shade.cream : Shade.ink, soft = own ? Shade.onSea : Shade.onSand;
    final about = [
      if (!inRound && !staged) stageText(f),
      if (r != null)
        howOf(room.cup, r, team: of ?? (own ? room.you.team : r.winner))
      else if (!live && !timed && f.calendar == null)
        at == null ? 'no date yet' : whenMid(context, at),
      if (asked != null && r == null && !live)
        '${asked == room.you.team ? 'you ask' : '${room.cup.team(asked)?.name} ask'} for ${whenMid(context, f.askedFor!)}',
    ].join(', ');
    return SandLine(
      onTap: () => watch != null && f.match != null ? watch!(f.match!) : openFixture(context, room, f),
      own: own,
      last: last,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            if (staged) ...[
              Text(stageText(f), style: bold.copyWith(fontSize: 16, color: ink)),
              if (about.isNotEmpty) Text(about[0].toUpperCase() + about.substring(1), style: sandText.copyWith(color: soft)),
            ],
            for (final (i, k) in kitsOf(room.cup, f).indexed) _side(i, k, ink, soft, largeText(context)),
            if (f.calendar case final day?)
              Text(
                [
                  f.ground,
                  surfaceOf(f),
                  if (r == null && !live) ...[
                    if (at != null) ...[whenMid(context, at), f.day ? 'day match' : 'night match'],
                    if (own) day.signed ? 'Signed off' : 'Plan pending',
                  ],
                ].join(' · '),
                style: sandText.copyWith(color: soft),
              ),
            if (live) Sign('Being played now', gold: own),
            for (final text in [if (!staged && about.isNotEmpty) about[0].toUpperCase() + about.substring(1), ?note])
              Text(text, style: sandText.copyWith(color: soft)),
          ],
        ),
      ),
    );
  }

  Widget _side(int i, Shirts k, Color ink, Color soft, bool large) {
    final r = fixture.result, strong = r == null || r.winner == null || r.winner == k.team.id, color = strong ? ink : soft;
    final name = Text(
      k.team.name,
      style: TextStyle(fontSize: 16, height: 1.25, color: color, fontWeight: strong ? FontWeight.w600 : FontWeight.w500),
    );
    final parts = r != null && r.played ? r.side(i).split(' ') : null;
    final place = r == null && fixture.stage == 'league' ? placeOf(room.cup, k.team.id) : null;
    final score = parts == null
        ? (place == null ? null : Text(place, style: sandText.copyWith(color: soft)))
        : Text.rich(
            TextSpan(
              text: parts.first,
              children: [
                TextSpan(
                  text: ' ${parts.last}',
                  style: sandText.copyWith(color: soft, height: 1),
                ),
              ],
            ),
            style: big(18, color: color),
          );
    return Row(
      spacing: 10,
      children: [
        Shirt(k.jersey, null, size: 32),
        Expanded(
          child: parts != null && large ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [name, score!]) : name,
        ),
        if (parts == null || !large) ?score,
      ],
    );
  }
}

/// Whether its manager alone chooses the time of this match, within the hours the calendar gives it.
bool rescheduled(Cup cup, Fixture f) => cup.immortal && cup.ownerOnly && f.calendar?.from != null && f.calendar?.to != null;

/// Asks the other manager for a new time, or moves the match where nobody has to agree.
Future<void> moveMatch(BuildContext context, Room room, Fixture f) async {
  final own = rescheduled(room.cup, f), from = f.calendar?.from, to = f.calendar?.to ?? f.movesUntil;
  final at = await pickWhen(context, f.startsAt, to, from);
  if (at == null || !context.mounted) return;
  if (from != null && to != null && (at.isBefore(from) || at.isAfter(to))) {
    return say(context, 'Pick a time between ${whenMid(context, from)} and ${whenMid(context, to)}.');
  }
  final other = room.cup.team(f.home == room.you.team ? f.away : f.home);
  final alone = own || room.you.organiser || other?.manager == null;
  final sure = await confirm(
    context,
    title: own ? 'Reschedule match' : 'Change match time',
    body: '${when(context, at)}. ${alone ? 'The match moves straight away.' : '${other!.name} has to accept before the match moves.'}',
    yes: alone ? 'Move match' : 'Ask to move',
  );
  if (sure && context.mounted) {
    await attempt(context, () async {
      await room.act('move', 'POST', 'fixtures/${f.id}/move', {'at': at.toUtc().toIso8601String()});
      if (own && context.mounted) say(context, 'Match rescheduled to ${whenMid(context, at)}');
    });
  }
}

/// A start for every round still open, spread over the days people can play.
class DatesPage extends StatefulWidget {
  const DatesPage(this.room, {super.key});
  final Room room;

  @override
  State<DatesPage> createState() => _DatesPageState();
}

class _DatesPageState extends State<DatesPage> {
  DateTime? _first;
  final _days = {1, 2, 3, 4, 5, 6, 7};
  int _perDay = 2, _gap = 45;

  List<DateTime> _times(int rounds) {
    final first = _first;
    if (first == null || _days.isEmpty) return const [];
    final times = <DateTime>[];
    for (var day = 0; times.length < rounds; day++) {
      final at = DateTime(first.year, first.month, first.day + day, first.hour, first.minute);
      if (!_days.contains(at.weekday)) continue;
      for (var k = 0; k < _perDay && times.length < rounds; k++) {
        times.add(at.add(Duration(minutes: k * _gap)));
      }
    }
    return times;
  }

  @override
  Widget build(BuildContext context) {
    final rounds = [
      for (final r in widget.room.cup.rounds)
        if (r.open) r,
    ];
    final times = _times(rounds.length), names = MaterialLocalizations.of(context).narrowWeekdays;
    return ScenePage(
      title: 'Match dates',
      about: widget.room.cup.name,
      actions: const [],
      body: Footed(
        foot: Go(
          'Save dates',
          times.isEmpty
              ? null
              : () async {
                  await widget.room.act('times', 'PUT', 'times', {
                    'times': [for (final t in times) t.toUtc().toIso8601String()],
                  });
                  if (context.mounted) Navigator.pop(context);
                },
        ),
        child: SandList('dates', [
          const SizedBox(height: 8),
          DecoratedBox(
            decoration: SandCard.ground,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                children: [
                  for (final (name, field, out) in [
                    (
                      'First match',
                      FilledButton(
                        style: secondOnSand,
                        onPressed: () async {
                          final at = await pickWhen(context, _first);
                          if (at != null) setState(() => _first = at);
                        },
                        child: Text(_first == null ? 'Choose a day and time' : when(context, _first!), textAlign: TextAlign.center),
                      ),
                      0.0,
                    ),
                    (
                      'Play on',
                      Segments(
                        [for (var d = 1; d <= 7; d++) names[d % 7]],
                        {for (final d in _days) d - 1},
                        (i) => setState(() => _days.contains(i + 1) ? _days.remove(i + 1) : _days.add(i + 1)),
                        several: true,
                      ),
                      // The gap around the first and the last day lies in the margin: each day is 44 wide to touch at 360.
                      Segments.gap / 2,
                    ),
                    ('Matches a day', Choice(const [1, 2, 3], _perDay, (n) => setState(() => _perDay = n)), 0.0),
                    ('Minutes between starts', Choice(const [30, 45, 60, 90, 120], _gap, (n) => setState(() => _gap = n)), 0.0),
                  ])
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 8, horizontal: SandCard.margin - out),
                      child: Named(name, field, out: out),
                    ),
                ],
              ),
            ),
          ),
          if (times.isNotEmpty)
            SandPart('Every round', [
              for (final (i, r) in rounds.indexed)
                SandRow(
                  stages[r.stage] ?? 'Round ${r.round}',
                  about: largeText(context) ? when(context, times[i]) : null,
                  end: largeText(context) ? null : Text(when(context, times[i]), style: sandText),
                  last: i == rounds.length - 1,
                ),
            ]),
        ]),
      ),
    );
  }
}
