/// The league table with net run rate, and the playoffs.
library;

import 'package:material_ui/material_ui.dart';

import 'cup_teams.dart';
import 'fixtures.dart';
import 'models.dart';
import 'motion.dart';
import 'room.dart';
import 'scene.dart';
import 'statistics.dart' show Ranked;
import 'theme.dart';
import 'widgets.dart';

class TablePage extends StatelessWidget {
  const TablePage(this.room, {super.key, this.places});
  final Room room;

  /// What each place leads to, in a tournament of the Gullyverse.
  final List<String>? places;

  static const _leads = {
    'up': 'Go up',
    'champions': 'To the Champions League',
    'on': 'Go through',
    'stay': 'Stay',
    'down': 'Go down',
    'out': 'Out',
  };
  static Color get _good => Shade.night ? const Color(0xff8fd8a8) : const Color(0xff14532d);
  static Map<String, Color> get _inks => {'up': _good, 'champions': _good, 'on': _good, 'down': Shade.wrong};

  @override
  Widget build(BuildContext context) {
    final cup = room.cup, places = this.places, columns = _columnsOf(cup.table);
    final playoffs = [
      for (final f in cup.fixtures)
        if (stages.containsKey(f.stage)) f,
    ];
    // Without places of its own a cup has those who go on and the others.
    String place(int i) => places == null
        ? i < cup.through
              ? 'on'
              : 'out'
        : i < places.length
        ? places[i]
        : '';
    String lead(int i) => places != null
        ? _leads[place(i)] ?? ''
        : i == 0
        ? 'Top ${cup.through} go through'
        : 'The others';
    // Neighbours who share what their places lead to share a card.
    final starts = [
      for (var i = 0; i < cup.table.length; i++)
        if (i == 0 || place(i) != place(i - 1)) i,
    ];
    final groups = [for (final (n, from) in starts.indexed) (from, n + 1 < starts.length ? starts[n + 1] : cup.table.length)];
    return SandList('table', refresh: room.ask, [
      if (playoffs.isNotEmpty) ...[
        const SandHead('Playoffs'),
        SandCard([for (final f in playoffs) MatchRow(room, f, last: f == playoffs.last)]),
      ],
      FigureHead('Table', columns),
      for (final (from, to) in groups) ...[
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 4),
          child: Semantics(
            header: true,
            child: Text(lead(from), style: sandText.copyWith(fontWeight: FontWeight.w600)),
          ),
        ),
        RowCard([
          for (final (i, s) in cup.table.indexed.skip(from).take(to - from))
            _Moves(
              i,
              PlaceRow(room, i + 1, s, columns: columns, ink: _inks[place(i)]),
              key: ValueKey(s.team),
            ),
        ]),
      ],
      Padding(
        padding: EdgeInsets.only(top: 14),
        child: Text('A win is 2 points, a tie or no result 1. Level on points, the net run rate (NRR) decides.', style: sandText),
      ),
    ]);
  }
}

/// A match without a winner is rare, so ties and no results are there only when a team has one. All that were played is their
/// sum, and leaves its room to them.
Columns _columnsOf(List<Standing> table) {
  final off = table.any((s) => s.noResult > 0);
  return [
    if (!off) ('Played', 48),
    ('Won', 33),
    ('Lost', 33),
    if (table.any((s) => s.tied > 0)) ('Tied', 33),
    if (off) ('No result', 58),
    ('NRR', off ? 58 : 66),
    ('Points', 45),
  ];
}

const Columns _short = [('Played', 52), ('Points', 50)];

/// The table in short: how many each team has played, and the points.
class ShortTable extends StatelessWidget {
  const ShortTable(this.room, {super.key, this.leads = true});
  final Room room;

  /// Whether a row opens the team.
  final bool leads;

  @override
  Widget build(BuildContext context) =>
      FigureTable('Table', _short, [for (final (i, s) in room.cup.table.indexed) PlaceRow(room, i + 1, s, leads: leads)]);
}

/// A team in the table, your own on a dark ground.
class PlaceRow extends StatelessWidget {
  const PlaceRow(this.room, this.place, this.standing, {super.key, this.columns = _short, this.ink, this.leads = true});
  final Room room;
  final int place;
  final Standing standing;
  final Columns columns;
  final bool leads;

  /// Of the place, for what it leads to.
  final Color? ink;

  static String _rate(double rate) => '${rate > 0 ? '+' : ''}${rate.toStringAsFixed(3)}';

  @override
  Widget build(BuildContext context) {
    final s = standing, team = room.cup.team(s.team), own = s.team == room.you.team, whole = columns != _short;
    if (team == null) return const SizedBox();
    final word = team.removed
        ? 'Removed'
        : whole && room.cup.status == 'league' && s.place == 'in'
        ? 'Through'
        : null;
    return FigureRow(
      team.name,
      columns,
      [
        for (final (name, _) in columns)
          switch (name) {
            'Played' => '${s.played}',
            'Won' => '${s.won}',
            'Lost' => '${s.lost}',
            'Tied' => '${s.tied}',
            'No result' => '${s.noResult}',
            'NRR' => _rate(s.netRunRate),
            _ => '${s.points}',
          },
      ],
      main: columns.length - 1,
      own: own,
      onTap: leads ? () => showSquad(context, room, s.team) : null,
      lead: Ranked(place, Shirt(team.jersey, null, size: 36), ink: own ? Shade.cream : ink ?? Shade.ink),
      mark: word == null ? null : Tag(word, color: own ? Shade.gold : Shade.dark2, ink: own ? Shade.dark : Shade.cream),
      beside: whole && s.form.isNotEmpty ? LastResults(s.form, labelInk: own ? Shade.cream : Shade.onSand) : null,
      about: whole ? '' : null,
    );
  }
}

/// A row that goes to its new place when the order changes.
class _Moves extends StatefulWidget {
  const _Moves(this.place, this.child, {super.key});
  final int place;
  final Widget child;

  @override
  State<_Moves> createState() => _MovesState();
}

class _MovesState extends State<_Moves> with SingleTickerProviderStateMixin {
  late final _off = AnimationController.unbounded(vsync: this);

  @override
  void didUpdateWidget(_Moves old) {
    super.didUpdateWidget(old);
    if (old.place == widget.place || Motion.still) return;
    _off
      ..value += old.place - widget.place
      ..spring(0, Motion.page);
  }

  @override
  void dispose() {
    _off.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _off,
    child: widget.child,
    builder: (_, child) => FractionalTranslation(translation: Offset(0, _off.value), child: child),
  );
}

/// The last results, a letter each.
class LastResults extends StatelessWidget {
  const LastResults(this.form, {super.key, this.labelInk});
  final List<String> form;

  /// The cup table and match preview label the most recent five results.
  final Color? labelInk;

  static const _words = {'W': 'won', 'L': 'lost', 'T': 'tied', 'N': 'no result'};

  @override
  Widget build(BuildContext context) {
    final recent = labelInk != null && form.length > 5 ? form.sublist(form.length - 5) : form;
    final dots = Row(
      spacing: 3,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final r in recent)
          DecoratedBox(
            decoration: BoxDecoration(
              color: switch (r) {
                'W' => Tone.success,
                'L' => Tone.dangerFill,
                _ => Shade.onSand,
              },
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(
              dimension: 15,
              child: Center(
                child: Text(
                  r,
                  textScaler: TextScaler.noScaling,
                  style: big(10, color: r == 'W' ? Shade.dark : Tone.onNight),
                ),
              ),
            ),
          ),
      ],
    );
    return Semantics(
      label: 'Last ${recent.length}: ${recent.map((r) => _words[r] ?? r).join(', ')}',
      excludeSemantics: true,
      child: labelInk == null
          ? dots
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Last ${recent.length}', style: TextStyle(fontSize: 13, color: labelInk)),
                dots,
              ],
            ),
    );
  }
}
