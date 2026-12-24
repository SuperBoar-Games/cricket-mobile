/// The cup's matches by day, moving one, and setting the dates of all rounds.
library;

import 'package:material_ui/material_ui.dart';

import 'cup.dart';
import 'fixture.dart';
import 'models.dart';
import 'motion.dart';
import 'room.dart';
import 'scene.dart';
import 'sections.dart';
import 'theme.dart';
import 'widgets.dart';

const stages = {'q1': 'Qualifier 1', 'elim': 'Eliminator', 'q2': 'Qualifier 2', 'final': 'Final'};

String stageText(Fixture f) => stages[f.stage] ?? 'Round ${f.round}';

/// A round without a date can still be played, and then the start counts.
DateTime? _date(Fixture f) => f.startsAt ?? f.startedAt;

/// What your next match needs from you, as the words of its button. The server says so only with the match itself.
String stepOf(Preparation? p) => p == null
    ? 'Open the match'
    : p.can('chooseStrip')
    ? 'Choose the strip'
    : p.saved == null && p.can('saveTeam')
    ? 'Choose your team'
    : 'Open the match';

/// Both teams with what they scored, when it is, and how it stands.
class MatchRow extends StatelessWidget {
  const MatchRow(this.room, this.fixture, {super.key, this.underDay = false});
  final Room room;
  final Fixture fixture;

  /// The day stands above the row already.
  final bool underDay;

  @override
  Widget build(BuildContext context) {
    final f = fixture, at = _date(f), asked = f.askedBy;
    final about = f.result != null
        ? f.result!.text
        : f.startedAt != null
        ? 'Being played now'
        : asked != null
        ? '${asked == room.you.team ? 'You ask' : '${room.cup.team(asked)?.name} ask'} to play ${whenMid(context, f.askedFor!)}'
        : null;
    final date = at == null
        ? (underDay || f.result != null ? '' : ', no date yet')
        : ', ${underDay ? timeText(context, at) : whenMid(context, at)}';
    return SandLine(
      onTap: () => open<void>(context, FixturePage(room, f.id)),
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                for (final (i, id) in [f.home, f.away].indexed)
                  if (room.cup.team(id) case final team?) _side(context, i, team),
                Text('${stageText(f)}$date', style: sandText),
                if (about != null)
                  Text(
                    about,
                    style: f.result == null ? sandText.copyWith(color: Shade.dark, fontWeight: FontWeight.w600) : sandText,
                  ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: Shade.onSand),
        ],
      ),
    );
  }

  Widget _side(BuildContext context, int i, Team team) {
    final result = fixture.result, ink = result?.winner == null || result?.winner == team.id ? Shade.dark : Shade.onSand;
    final name = Text.rich(
      TextSpan(
        text: team.name,
        children: [
          if (fixture.host == team.id)
            TextSpan(
              text: '  at\u00a0home',
              style: sandText.copyWith(fontWeight: FontWeight.w400),
            ),
        ],
      ),
      style: bold.copyWith(fontSize: 16, color: ink),
    );
    final score = result == null || !result.played ? null : Text(result.side(i), style: big(18, color: ink));
    final jersey = i == 1 && team.jersey == room.cup.team(fixture.home)?.jersey ? team.backupJersey ?? team.jersey : team.jersey;
    return Row(
      spacing: 10,
      children: [
        Shirt(jersey, null, size: 34),
        Expanded(
          child: score != null && largeText(context) ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [name, score]) : name,
        ),
        if (score != null && !largeText(context)) score,
      ],
    );
  }
}

class FixturesPage extends StatefulWidget {
  const FixturesPage(this.room, {super.key});
  final Room room;

  @override
  State<FixturesPage> createState() => _FixturesPageState();
}

class _FixturesPageState extends State<FixturesPage> with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this)..addListener(() => setState(() {}));
  bool get _done => _tabs.index == 1;
  late int? _team = widget.room.you.team;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room, cup = room.cup;
    final shown = [
      for (final f in cup.fixtures)
        if ((f.result != null) == _done && (_team == null || f.has(_team))) f,
    ];
    // Matches of one round start together, so the round decides where there is no date.
    shown.sort((a, b) {
      final x = _date(a), y = _date(b);
      final order = x == null || y == null || x == y ? a.round - b.round : x.compareTo(y);
      return _done ? -order : order;
    });
    final rows = <Object>[];
    String? head;
    for (final f in shown) {
      final at = _date(f), day = at == null ? 'Without a date' : dayText(context, at);
      if (day != head) rows.add(head = day);
      rows.add(f);
    }
    return SandList(
      ('matches', _done, _team),
      refresh: room.ask,
      [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              NameBar(const ['Fixtures', 'Results'], controller: _tabs, height: 46, ground: nameGround),
              Pick<int?>(_team, {null: 'Every team', for (final t in cup.teams) t.id: t.name}, (t) => setState(() => _team = t)),
              if (room.you.can('times') && cup.rounds.any((r) => r.open))
                Give(
                  FilledButton(
                    style: second,
                    onPressed: () => open<void>(context, DatesPage(room)),
                    child: Text(cup.rounds.any((r) => r.startsAt != null) ? 'Reschedule all' : 'Set dates'),
                  ),
                ),
            ],
          ),
        ),
        if (rows.isEmpty) Blank(_done ? 'No match has been played yet.' : 'No matches to come.'),
        for (final row in rows) row is String ? SandHead(row) : MatchRow(room, row as Fixture, underDay: true),
      ],
    );
  }
}

/// Asks the other manager for a new time, or moves the match where nobody has to agree.
Future<void> moveMatch(BuildContext context, Room room, Fixture f) async {
  final at = await pickWhen(context, f.startsAt, f.movesUntil);
  if (at == null || !context.mounted) return;
  final other = room.cup.team(f.home == room.you.team ? f.away : f.home);
  final alone = other?.manager == null;
  final sure = await confirm(
    context,
    title: 'Change match time',
    body: '${when(context, at)}. ${alone ? 'The match moves straight away.' : '${other!.name} has to accept before the match moves.'}',
    yes: alone ? 'Move match' : 'Ask to move',
  );
  if (sure && context.mounted) {
    await attempt(context, () => room.act('move', 'POST', 'fixtures/${f.id}/move', {'at': at.toUtc().toIso8601String()}));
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
          SandCard([
            for (final (name, field) in [
              (
                'First match',
                FilledButton(
                  style: secondOnSand,
                  onPressed: () async {
                    final at = await pickWhen(context, _first);
                    if (at != null) setState(() => _first = at);
                  },
                  child: Text(_first == null ? 'Choose a day and time' : when(context, _first!)),
                ),
              ),
              (
                'Play on',
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  multiSelectionEnabled: true,
                  emptySelectionAllowed: true,
                  segments: [for (var d = 1; d <= 7; d++) ButtonSegment(value: d, label: Text(names[d % 7]))],
                  selected: _days,
                  onSelectionChanged: (s) => setState(
                    () => _days
                      ..clear()
                      ..addAll(s),
                  ),
                ),
              ),
              ('Matches a day', Choice(const [1, 2, 3], _perDay, (n) => setState(() => _perDay = n))),
              ('Minutes between starts', Choice(const [30, 45, 60, 90, 120], _gap, (n) => setState(() => _gap = n))),
            ])
              Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Named(name, field)),
          ]),
          if (times.isNotEmpty) ...[
            const SizedBox(height: 14),
            SandCard([
              const SandTitle('Every round'),
              for (final (i, r) in rounds.indexed)
                SandRow(
                  stages[r.stage] ?? 'Round ${r.round}',
                  about: largeText(context) ? when(context, times[i]) : null,
                  end: largeText(context) ? null : Text(when(context, times[i]), style: sandText),
                  last: i == rounds.length - 1,
                ),
            ]),
          ],
        ]),
      ),
    );
  }
}
