/// The seven league days of a regional contest: the time at the ground, what is played on, and all its matches day by day.
library;

import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';
import 'models.dart';
import 'room.dart';
import 'scene.dart';
import 'sections.dart';
import 'theme.dart';
import 'widgets.dart';

String pitchWord(String pitch) => const {'flat': 'Flat', 'green': 'Green', 'dry': 'Crumbling'}[pitch] ?? 'Sporting';

/// How far the clocks at the grounds are ahead of UTC. The server names no other place than these.
const _ahead = {'Asia/Kolkata': Duration(hours: 5, minutes: 30)};

/// "Day match, 12:00 PM at the ground"
String venueTime(BuildContext context, Fixture f) {
  final at = f.startsAt, ahead = _ahead[f.calendar?.venueTimezone];
  if (at == null || ahead == null) return atGround(context, f.start);
  final there = at.toUtc().add(ahead);
  final time = timeText(context, DateTime(2000, 1, 1, there.hour, there.minute));
  return '${f.day ? 'Day' : 'Night'} match, $time at the ground';
}

/// "Strip 2 · Sporting · red soil"
String surfaceOf(Fixture f) => [
  if (f.strip case final strip?) strip == 0 ? 'Replacement wicket' : 'Strip $strip',
  pitchWord(f.pitch),
  if (f.calendar?.soil case final soil?) '$soil soil',
].join(' · ');

/// "Round 3", or its day and session where the league has them.
String roundName(Fixture f) => f.calendar == null ? 'Round ${f.round}' : 'Day ${(f.round / 2).ceil()} · Session ${(f.round - 1) % 2 + 1}';

/// The matches of all days, there as soon as the squads are.
class SeasonCalendar extends StatefulWidget {
  const SeasonCalendar(this.room, {super.key});
  final Room room;

  @override
  State<SeasonCalendar> createState() => _SeasonCalendarState();
}

class _SeasonCalendarState extends State<SeasonCalendar> {
  static const _days = 7;
  late bool _all = widget.room.you.team == null;

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    final league = [
      for (final f in room.cup.fixtures)
        if (f.calendar != null && f.stage == 'league') f,
    ];
    if (league.isEmpty) return const SizedBox();
    return SandPart('Immortal match calendar', [
      const Text('Seven league days', style: bold),
      const SizedBox(height: 4),
      Text(
        'Times are shown in your phone’s timezone. Match windows are fixed in ${league.first.calendar!.timezone}. Open a fixture to '
        'change its time within the assigned session.',
        style: sandText,
      ),
      const SizedBox(height: 10),
      Segments(const ['Your matches', 'All matches'], {_all ? 1 : 0}, (i) => setState(() => _all = i == 1)),
      const SizedBox(height: 4),
      for (var day = 1; day <= _days; day++) _day(day, league),
    ]);
  }

  Widget _day(int day, List<Fixture> league) {
    final room = widget.room;
    final matches = [
      for (final f in league)
        if (f.calendar!.day == day && (_all || f.has(room.you.team))) f,
    ]..sort((a, b) => a.round == b.round ? a.id - b.id : a.round - b.round);
    return SandMore('Day $day', name: 'day $day', about: count(matches.length, 'match', 'matches'), last: day == _days, [
      for (final f in matches) MatchRow(room, f, last: f == matches.last),
    ]);
  }
}
