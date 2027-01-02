/// Who bowls each over, and how the team bats and bowls in each part of the innings.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'compare.dart';
import 'models.dart';
import 'players.dart';
import 'scene.dart';
import 'sections.dart';
import 'session.dart';
import 'stumps.dart';
import 'team_sheet.dart';
import 'theme.dart';
import 'widgets.dart';

/// The parts of an innings, with the first over of each and the one after its last.
const phases = [('Powerplay', 0, 6), ('Middle overs', 6, 15), ('Death overs', 15, 20)];

typedef Change = void Function([void Function()? what]);

class PhasePick extends StatelessWidget {
  const PhasePick(this.phase, this.pick, {super.key});
  final int phase;
  final void Function(int phase) pick;

  @override
  Widget build(BuildContext context) => Segments([for (final (name, _, _) in phases) name], {phase}, pick);
}

// ---------- Who bowls when ----------

class BowlingTab extends StatefulWidget {
  const BowlingTab(
    this.sheet,
    this.change, {
    super.key,
    this.phase = 0,
    this.saveDraft,
    this.previous,
    this.autoPick,
    this.firstOver = 0,
    this.overs = Sheet11.overs,
    this.previousBowler,
    this.remaining,
  });
  final Sheet11 sheet;
  final Change change;
  final Future<void> Function()? saveDraft;
  final List<String>? previous;
  final Widget? autoPick;
  final int firstOver, overs;
  final String? previousBowler;
  final Map<String, int>? remaining;

  /// The part of the innings to begin with.
  final int phase;

  @override
  State<BowlingTab> createState() => _BowlingTabState();
}

class _BowlingTabState extends State<BowlingTab> with AutomaticKeepAliveClientMixin {
  static const _names = ['Control', 'Threat'];
  static final Columns _columns = [...columnsOf(_names), ('Overs', 66)];

  late int _phase = widget.phase;

  @override
  bool get wantKeepAlive => true;

  List<dynamic> get _plan => widget.sheet.bowlers;
  int _given(String id) => _plan.skip(widget.firstOver).take(widget.overs - widget.firstOver).where((b) => b == id).length;
  int _quota(String id) => widget.remaining?[id] ?? 4;

  /// Why this bowler cannot have this over.
  String? _closed(String id, int over) {
    if (_plan[over] == id) return null;
    final previous = over == widget.firstOver ? widget.previousBowler : _plan[over - 1];
    if (previous == id || over + 1 < widget.overs && _plan[over + 1] == id) return 'Never two overs in a row.';
    return _given(id) >= _quota(id) ? '${context.session.players[id]!.name} has no overs left.' : null;
  }

  void _tap(String id, int over) {
    if (_closed(id, over) case final why?) return say(context, why);
    widget.change(() => _plan[over] = _plan[over] == id ? '' : id);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final pool = context.session.players, sheet = widget.sheet;
    final parts = [
      for (final (name, from, end) in phases)
        if (end > widget.firstOver && from < widget.overs) (name, max(from, widget.firstOver), min(end, widget.overs)),
    ];
    if (parts.isEmpty) return const Center(child: Text('No overs remain to plan.'));
    final phase = max(0, parts.indexWhere((part) => part.$1 == phases[_phase].$1));
    final (_, from, end) = parts[phase];
    final bowlers = <Player>[
      for (final id in [...sheet.xi, ...sheet.impact])
        if (id != sheet.leaders['keeper'] && (widget.remaining == null || (widget.remaining![id] ?? 0) > 0))
          if (pool[id] case final p? when p.bowl != null) p,
    ];
    final hint = Text('Empty overs: your captain decides', style: sandText);
    final reset = FilledButton(
      style: secondOnSand,
      onPressed: _plan.skip(widget.firstOver).take(widget.overs - widget.firstOver).every((b) => b == '')
          ? null
          : () => widget.change(() => _plan.fillRange(widget.firstOver, widget.overs, '')),
      child: const Text('Reset plan'),
    );
    final previous = widget.previous;
    final eligible = {
      for (final b in bowlers)
        if (sheet.xi.contains(b.id)) b.id,
    };
    return PinnedLists(
      bottom: 24 + MediaQuery.paddingOf(context).bottom,
      above: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          const SizedBox(height: 2),
          if (parts.length > 1)
            Segments([for (final (name, _, _) in parts) name], {phase}, (i) {
              setState(() => _phase = phases.indexWhere((part) => part.$1 == parts[i].$1));
            }),
          if (largeText(context)) ...[
            hint,
            reset,
          ] else
            Row(
              spacing: 12,
              children: [
                Expanded(child: hint),
                reset,
              ],
            ),
          if (bowlers.isEmpty) SandCard([Text('Pick your eleven first. Its bowlers show here.', style: sandText)]),
          if (widget.autoPick != null || bowlers.isNotEmpty && (widget.saveDraft != null || previous?.any((id) => id.isNotEmpty) == true))
            Abreast([
              ?widget.autoPick,
              if (previous != null && previous.any((id) => id.isNotEmpty))
                FilledButton(
                  style: secondOnSand,
                  onPressed: () => widget.change(() => sheet.useBowlingOrder(previous, eligible)),
                  child: const Text('Use last bowling order', textAlign: TextAlign.center),
                ),
              if (widget.saveDraft != null) Go('Save bowling order', widget.saveDraft, primary: false),
            ]),
        ],
      ),
      [
        if (bowlers.isNotEmpty)
          (
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FigureHead('Bowler', _columns, size: 20, above: 6),
                // On a ground of their own, or they read as the figures of the words above.
                Padding(
                  padding: const EdgeInsets.fromLTRB(SandCard.margin, 4, SandCard.margin, 0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: Shade.box, borderRadius: BorderRadius.all(Radius.circular(9))),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        spacing: _Overs.gap,
                        children: [
                          for (var over = from; over < end; over++)
                            Expanded(
                              child: Text(
                                '${over + 1}',
                                textAlign: TextAlign.center,
                                textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35),
                                semanticsLabel: '',
                                style: big(16, color: Shade.cream),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            bowlers.length,
            (i) => _row(bowlers[i], from, end, last: i == bowlers.length - 1),
          ),
      ],
    );
  }

  Widget _row(Player p, int from, int end, {required bool last}) => CustomPaint(
    foregroundPainter: last ? null : const SandRule(),
    child: Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FigureRow(
            p.name,
            _columns,
            [for (final name in _names) measured(name, p), '${_given(p.id)} of ${_quota(p.id)}'],
            last: true,
            onTap: () => showPlayer(context, p),
          ),
          _Overs(
            from: from,
            end: end,
            name: p.name,
            state: (over) => _plan[over] == p.id
                ? _Over.own
                : _closed(p.id, over) != null
                ? _Over.closed
                : _plan[over] == ''
                ? _Over.free
                : _Over.taken,
            tap: (over) => _tap(p.id, over),
            put: (over, {required bool on}) => widget.change(() => _plan[over] = on ? p.id : ''),
          ),
        ],
      ),
    ),
  );
}

enum _Over {
  own('bowls it'),
  free('free'),
  taken('given to another bowler'),
  closed('closed');

  const _Over(this.text);
  final String text;
}

/// The overs of one bowler, to tap or to drag along. A drag that begins on an own over takes overs back, any other gives the
/// free ones it passes.
class _Overs extends StatefulWidget {
  const _Overs({required this.from, required this.end, required this.name, required this.state, required this.tap, required this.put});
  final int from, end;
  final String name;
  final _Over Function(int over) state;
  final void Function(int over) tap;
  final void Function(int over, {required bool on}) put;

  static const gap = 4.0;

  @override
  State<_Overs> createState() => _OversState();
}

class _OversState extends State<_Overs> {
  bool _gives = true;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final all = widget.end - widget.from;
      int at(double x) => widget.from + (x * all / box.maxWidth).floor().clamp(0, all - 1);
      void pass(double x) {
        final over = at(x), state = widget.state(over);
        if (_gives && state == _Over.free) widget.put(over, on: true);
        if (!_gives && state == _Over.own) widget.put(over, on: false);
      }

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTapUp: (d) => widget.tap(at(d.localPosition.dx)),
        onHorizontalDragDown: (d) => _gives = widget.state(at(d.localPosition.dx)) != _Over.own,
        onHorizontalDragStart: (d) => pass(d.localPosition.dx),
        onHorizontalDragUpdate: (d) => pass(d.localPosition.dx),
        child: Row(
          spacing: _Overs.gap,
          children: [
            for (var over = widget.from; over < widget.end; over++)
              Expanded(
                child: Semantics(
                  button: true,
                  label: 'Over ${over + 1}, ${widget.name}, ${widget.state(over).text}',
                  onTap: () => widget.tap(over),
                  child: SizedBox(height: 44, child: _cell(context, widget.state(over))),
                ),
              ),
          ],
        ),
      );
    },
  );

  static const _round = BorderRadius.all(Radius.circular(9));

  Widget _cell(BuildContext context, _Over state) => switch (state) {
    _Over.own => DecoratedBox(
      decoration: BoxDecoration(color: Shade.box, borderRadius: _round),
      child: Center(
        child: CustomPaint(size: Size.square(24), painter: LeatherBall()),
      ),
    ),
    _Over.free => DecoratedBox(
      decoration: BoxDecoration(
        color: Around.of(context).menu,
        border: Border.all(color: Shade.line, width: 1.5),
        borderRadius: _round,
      ),
    ),
    _Over.taken => DecoratedBox(
      decoration: BoxDecoration(color: Shade.line, borderRadius: _round),
      child: Icon(Icons.person, size: 16, color: Shade.onSand),
    ),
    _Over.closed => Center(
      child: SizedBox(width: 12, height: 2.5, child: ColoredBox(color: Shade.line)),
    ),
  };
}

// ---------- How they play ----------

const batting = ['Block', 'Rotate', 'Balanced', 'Attack', 'All out'];
const battingBrings = [
  'Keeps wickets, few runs',
  'Singles and twos, little risk',
  'Bad balls are hit',
  'More boundaries, more wickets',
  'Every ball for the rope',
];

/// By the number the server gives each, with what it brings and what the bowlers do.
const bowling = {
  255: ('Their own', 'Each bowls what suits them', 'Everyone bowls the way that suits them.'),
  3: ('Wide line', 'Fewest runs, fewest wickets', 'Wide of off stump, wide yorkers at the death.'),
  2: ('Choke', 'Fewer runs, more pressure', 'A tight line and the same length. Spin bowlers fire it in flat.'),
  5: ('Pace-off', 'Best on slow pitches', 'Slower balls and cutters. Spin bowlers bowl slower with more turn.'),
  1: ('Hard length', 'Fewer runs, more edges', 'Back of a length at off stump. Spin bowlers choke instead. Strong on slow pitches.'),
  4: ('Short ball', 'More wickets, more runs', 'Bouncers at the body. Spin bowlers choke instead.'),
  0: ('Attack', 'More wickets, more boundaries', 'Full and straight, yorkers at the death. Spin bowlers flight it.'),
};

class TacticsTab extends StatefulWidget {
  const TacticsTab(this.sheet, this.change, {super.key, required this.surge, this.playing, this.phase = 0});
  final Sheet11 sheet;
  final Change change;
  final bool surge;

  /// During the match: whether the side bats now. Then only its own tactics show.
  final bool? playing;

  /// The part of the innings to begin with.
  final int phase;

  @override
  State<TacticsTab> createState() => _TacticsTabState();
}

class _TacticsTabState extends State<TacticsTab> with AutomaticKeepAliveClientMixin {
  late int _phase = widget.phase;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final sheet = widget.sheet, change = widget.change, playing = widget.playing;
    final List bat = sheet.tactics['bat'], bowl = sheet.tactics['bowl'];
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 10, 16, 24 + MediaQuery.paddingOf(context).bottom),
      children: [
        PhasePick(_phase, (i) => setState(() => _phase = i)),
        if (playing != false)
          SandPart('Batting', [_Scale('Batting, ${phases[_phase].$1}', bat[_phase], (level) => change(() => bat[_phase] = level))]),
        if (playing != true)
          SandPart('Bowling', [
            for (final MapEntry(:key, value: (name, brings, _)) in bowling.entries)
              _Plan(key, name, brings, on: bowl[_phase] == key, pick: () => change(() => bowl[_phase] = key)),
            SandMore('What the plans mean', last: true, [
              for (final MapEntry(:key, value: (name, _, means)) in bowling.entries)
                Meaning(CustomPaint(size: const Size.square(38), painter: _Length(key, false)), name, means),
            ]),
          ]),
        if (widget.surge)
          SandPart('Power Surge', [
            Text('Two overs with only two fielders outside the circle, when you bat.', style: sandText),
            const SizedBox(height: 10),
            for (final (i, row) in _surges.indexed)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
                child: Segments(
                  [for (final over in row) over == 19 ? 'Choose later' : '$over–${over + 1}'],
                  {row.indexOf(sheet.j['surge'] == null || sheet.j['surge'] == 0 ? 5 : sheet.j['surge'])},
                  (i) => change(() => sheet.j['surge'] = row[i]),
                ),
              ),
            const SizedBox(height: 6),
            Text('Select Choose later to pick a start over from 11–19 during your innings.', style: sandText),
          ]),
        if (playing == null)
          SandPart('If you win the toss', [
            Text('Who or what decides when you are not there.', style: sandText),
            const SizedBox(height: 10),
            Segments(
              const ['Captain', 'Bat first', 'Bowl first'],
              {_choices.indexOf(sheet.j['tossChoice'])},
              (i) => change(() => sheet.j['tossChoice'] = _choices[i]),
            ),
          ]),
        if (sheet.impact.isNotEmpty)
          SandPart('Impact Player', [
            SandSwitch(
              'Captain may bring one in without you',
              sheet.j['captainBringsImpact'],
              (v) => change(() => sheet.j['captainBringsImpact'] = v),
              last: true,
            ),
          ]),
      ],
    );
  }

  /// The first over of a Power Surge. A saved 0 uses the engine’s 5–6 default.
  static const _surges = [
    [5, 11, 12, 13, 14],
    [15, 16, 17, 18],
    [19],
  ];
  static const _choices = ['', 'bat', 'field'];
}

/// How hard they bat: five steps that fill up, to tap or to slide along.
class _Scale extends StatelessWidget {
  const _Scale(this.label, this.level, this.pick);
  final String label;
  final int level;
  final void Function(int level) pick;

  @override
  Widget build(BuildContext context) {
    final last = batting.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Semantics(
          slider: true,
          label: label,
          value: '${batting[level]}. ${battingBrings[level]}',
          increasedValue: level < last ? batting[level + 1] : null,
          decreasedValue: level > 0 ? batting[level - 1] : null,
          onIncrease: level < last ? () => pick(level + 1) : null,
          onDecrease: level > 0 ? () => pick(level - 1) : null,
          child: LayoutBuilder(
            builder: (_, box) {
              void at(double x) {
                final to = (x * batting.length / box.maxWidth).floor().clamp(0, last);
                if (to != level) pick(to);
              }

              return GestureDetector(
                excludeFromSemantics: true,
                onTapUp: (d) => at(d.localPosition.dx),
                onHorizontalDragUpdate: (d) => at(d.localPosition.dx),
                child: DecoratedBox(
                  decoration: BoxDecoration(color: Shade.box, borderRadius: BorderRadius.all(Radius.circular(14))),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Row(
                      spacing: 4,
                      children: [
                        for (var i = 0; i <= last; i++)
                          Expanded(
                            child: Container(
                              height: 36,
                              decoration: BoxDecoration(
                                color: i <= level ? Shade.gold : Shade.dark2,
                                borderRadius: const BorderRadius.all(Radius.circular(8)),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(batting[level], style: big(22, color: Shade.ink)),
              Text(battingBrings[level], style: sandText),
            ],
          ),
        ),
      ],
    );
  }
}

/// What something means, beside a picture of it. [cream] is for words on the sea or the night.
class Meaning extends StatelessWidget {
  const Meaning(this.mark, this.title, this.text, {super.key, this.cream = false});
  final Widget mark;
  final String title, text;
  final bool cream;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        ExcludeSemantics(child: mark),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: bold.copyWith(fontSize: 15, color: cream ? Shade.cream : Shade.ink)),
              Text(text, style: (cream ? seaText : sandText).copyWith(height: 1.3)),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Plan extends StatelessWidget {
  const _Plan(this.plan, this.name, this.brings, {required this.on, required this.pick});
  final int plan;
  final String name, brings;
  final bool on;
  final VoidCallback pick;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      child: SandRow(
        name,
        about: brings,
        lead: CustomPaint(size: const Size.square(38), painter: _Length(plan, on)),
        own: on,
        arrow: false,
        onTap: pick,
      ),
    ),
  );
}

/// Where the ball lands on the pitch, seen from behind the bowler with the stumps of the batter far off. In a box of 30 by 30,
/// the same as on the web.
class _Length extends CustomPainter {
  const _Length(this.plan, this.on);
  final int plan;
  final bool on;

  /// Everyone their own has none of its own, but three dark ones.
  static const _balls = {
    3: Offset(10.5, 11),
    2: Offset(15, 13.5),
    5: Offset(15, 13.5),
    1: Offset(13.5, 17.5),
    4: Offset(15.5, 22.5),
    0: Offset(15, 9.5),
  };
  static const _own = [Offset(11.5, 22), Offset(15, 16.5), Offset(17.5, 11)];
  static final _strip = Path()..addPolygon(const [Offset(10, 6), Offset(20, 6), Offset(25, 28), Offset(5, 28)], true);

  @override
  void paint(Canvas canvas, Size size) {
    final ink = on ? Shade.pickInk : Shade.ink, fill = Paint();
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..color = ink;
    canvas
      ..scale(size.width / 30)
      ..drawPath(_strip, fill..color = const Color(0xffd8bf8c))
      ..drawPath(_strip, line);
    for (final x in const [13.0, 15.0, 17.0]) {
      canvas.drawLine(Offset(x, 2), Offset(x, 6), line);
    }
    final ball = _balls[plan];
    if (ball == null) {
      for (final at in _own) {
        canvas.drawCircle(at, 2.25, fill..color = Shade.dark);
      }
      return;
    }
    final slow = plan == 5, r = slow ? 2.3 : 3.0;
    canvas.drawCircle(ball, r, fill..color = Tone.dangerFill);
    line.color = const Color(0xfffffaf0);
    if (!slow) return canvas.drawCircle(ball, r, line);
    line
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.butt;
    for (var i = 0; i < 5; i++) {
      canvas.drawArc(Rect.fromCircle(center: ball, radius: r), i * 2 * pi / 5, 0.62, false, line);
    }
  }

  @override
  bool shouldRepaint(_Length old) => old.plan != plan || old.on != on;
}
