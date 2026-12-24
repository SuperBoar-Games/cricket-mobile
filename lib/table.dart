/// The league table with net run rate, and the playoffs.
library;

import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';
import 'models.dart';
import 'motion.dart';
import 'players.dart';
import 'room.dart';
import 'scene.dart';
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
  static const _good = Color(0xff14532d);
  static const _inks = {'up': _good, 'champions': _good, 'on': _good, 'down': Color(0xff8f1d2c)};
  String _lead(int i) => places != null && i < places!.length ? places![i] : '';

  @override
  Widget build(BuildContext context) {
    final cup = room.cup;
    final playoffs = [
      for (final f in cup.fixtures)
        if (stages.containsKey(f.stage)) f,
    ];
    // Beyond this size the names would have no room beside the numbers.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.4,
      child: SandList('table', refresh: room.ask, [
        if (playoffs.isNotEmpty) ...[const SandHead('Playoffs'), for (final f in playoffs) MatchRow(room, f)],
        const TableHead('NRR'),
        for (final (i, s) in cup.table.indexed) ...[
          if (_leads[_lead(i)] case final to? when i == 0 || _lead(i) != _lead(i - 1))
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 4),
              child: Text(to, style: sandText.copyWith(fontWeight: FontWeight.w600)),
            ),
          _Moves(
            i,
            PlaceRow(room, i + 1, s, whole: true, ink: _inks[_lead(i)] ?? (places == null && s.place == 'in' ? _good : null)),
            key: ValueKey(s.team),
          ),
        ],
        if (places == null)
          const Padding(
            padding: EdgeInsets.only(top: 14),
            child: Text('Top 4 go through', style: sandText),
          ),
      ]),
    );
  }
}

/// The two columns of numbers of a [PlaceRow].
Widget _numbers(Widget left, Widget points) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    for (final (width, number) in [(58.0, left), (46.0, points)])
      SizedBox(
        width: width,
        child: Center(
          child: FittedBox(fit: BoxFit.scaleDown, child: number),
        ),
      ),
  ],
);

class TableHead extends StatelessWidget {
  const TableHead(this.left, {super.key});

  /// What stands before the points.
  final String left;

  @override
  Widget build(BuildContext context) => SandHead(
    'Table',
    aside: _numbers(Text(left, style: sandText.copyWith(fontSize: 13)), Text('Points', style: sandText.copyWith(fontSize: 13))),
  );
}

/// A team in the table, your own on a dark ground.
class PlaceRow extends StatelessWidget {
  const PlaceRow(this.room, this.place, this.standing, {super.key, this.whole = false, this.ink});
  final Room room;
  final int place;
  final Standing standing;

  /// With the net run rate, what it won and lost, and its last results.
  final bool whole;

  /// Of the place, for what it leads to.
  final Color? ink;

  static String _rate(double rate) => '${rate > 0 ? '+' : ''}${rate.toStringAsFixed(3)}';

  @override
  Widget build(BuildContext context) {
    final s = standing, team = room.cup.team(s.team), own = s.team == room.you.team;
    if (team == null) return const SizedBox();
    return SandRow(
      team.name,
      own: own,
      arrow: false,
      onTap: () => showSquad(context, room, s.team),
      lead: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(minWidth: MediaQuery.textScalerOf(context).scale(24)),
            child: Text('$place', style: big(19, color: own ? Shade.cream : ink ?? Shade.dark)),
          ),
          Shirt(team.jersey, null, size: 36),
        ],
      ),
      about: whole ? 'Played ${s.played}, won ${s.won}, lost ${s.lost}${s.noResult > 0 ? ', ${s.noResult} no result' : ''}' : null,
      more: whole && s.form.isNotEmpty ? Padding(padding: const EdgeInsets.only(top: 3), child: LastResults(s.form)) : null,
      end: _numbers(
        whole
            ? Text(_rate(s.netRunRate), style: figures.copyWith(fontSize: 14))
            : Text('${s.played}', semanticsLabel: '${s.played} played', style: const TextStyle(fontSize: 16)),
        Roll(s.points, (n) => '$n', style: big(20)),
      ),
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
  const LastResults(this.form, {super.key});
  final List<String> form;

  static const _words = {'W': 'won', 'L': 'lost', 'T': 'tied', 'N': 'no result'};

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Last matches: ${form.map((r) => _words[r]).join(', ')}',
    excludeSemantics: true,
    child: Row(
      spacing: 3,
      children: [
        for (final r in form)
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
    ),
  );
}
