/// Where the fielders stand: dragged on the drawing of the ground, by part of the innings, kind of bowler, end and batter.
library;

import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'controls.dart';
import 'models.dart';
import 'oval.dart';
import 'plan.dart';
import 'scene.dart';
import 'sections.dart';
import 'session.dart';
import 'team_sheet.dart';
import 'theme.dart';
import 'widgets.dart';

const _presets = <String, (String, String, List<String>)>{
  'newBall': (
    'New ball attack',
    'Two slips and a gully for pace in the first overs.',
    ['slip1', 'slip2', 'gully', 'point', 'cover', 'midOff', 'midOn', 'midwicket', 'deepFineLeg'],
  ),
  'powerplay': (
    'Powerplay balanced',
    'One slip and two fielders out.',
    ['slip1', 'point', 'cover', 'midOff', 'midOn', 'midwicket', 'squareLeg', 'deepCover', 'deepSquare'],
  ),
  'powerplaySave': (
    'Powerplay defensive',
    'No slip, and the two fielders out cover the best scoring areas.',
    ['point', 'cover', 'extraCover', 'midOff', 'midOn', 'midwicket', 'shortThird', 'deepPoint', 'deepSquare'],
  ),
  'spinAttack': (
    'Spin attack',
    'Slip, silly point and short leg around the bat.',
    ['slip1', 'sillyPoint', 'shortLeg', 'point', 'cover', 'midOff', 'midwicket', 'longOn', 'deepSquare'],
  ),
  'squeeze': (
    'Squeeze',
    'Seven in the circle to stop singles.',
    ['point', 'cover', 'extraCover', 'midOff', 'midOn', 'midwicket', 'squareLeg', 'deepMidwicket', 'deepPoint'],
  ),
  'middle': (
    'Middle overs spread',
    'Five out. Singles are there, boundaries are harder.',
    ['point', 'cover', 'longOff', 'midwicket', 'shortThird', 'deepCover', 'longOn', 'deepMidwicket', 'deepBackwardSquare'],
  ),
  'shortBall': (
    'Short ball trap',
    'Catchers deep on the leg side for the pull and hook.',
    ['gully', 'point', 'cover', 'midOff', 'midOn', 'deepMidwicket', 'deepBackwardSquare', 'deepFineLeg', 'deepPoint'],
  ),
  'yorker': (
    'Yorker field',
    'Straight boundaries covered for full balls at the death.',
    ['point', 'extraCover', 'midwicket', 'shortThird', 'longOff', 'longOn', 'deepMidwicket', 'deepBackwardSquare', 'deepCover'],
  ),
  'wideLine': (
    'Wide line field',
    'The off side packed, for balls wide of off stump.',
    ['shortThird', 'cover', 'extraCover', 'midOn', 'midwicket', 'thirdMan', 'deepPoint', 'deepCover', 'longOff'],
  ),
  'protect': (
    'Protect boundaries',
    'Five out to defend a total.',
    ['point', 'cover', 'midOff', 'squareLeg', 'deepPoint', 'longOff', 'longOn', 'deepMidwicket', 'deepBackwardSquare'],
  ),
};
// These have no more than two outside the circle.
const _forPowerplay = ['newBall', 'powerplay', 'powerplaySave', 'spinAttack', 'squeeze'];

class FieldTab extends StatefulWidget {
  const FieldTab(this.sheet, this.change, {super.key, required this.edge, required this.rivals, this.phase = 0, this.playing = false});
  final Sheet11 sheet;
  final Change change;

  /// The rope, as in a [Ground].
  final List<num> edge;
  final List<String> rivals;

  /// The part of the innings to begin with.
  final int phase;

  /// The captain's freedom is settled before the match.
  final bool playing;

  @override
  State<FieldTab> createState() => _FieldTabState();
}

class _FieldTabState extends State<FieldTab> with AutomaticKeepAliveClientMixin {
  late int _phase = widget.phase;
  bool _spin = false, _far = false;
  String _batter = '';
  late final _ovals = [Oval(widget.edge, false), Oval(widget.edge, true)];

  @override
  bool get wantKeepAlive => true;

  Json get _set => widget.sheet.tactics['fields'][_phase];
  String get _key => _spin ? 'spin' : 'pace';
  String get _farKey => _spin ? 'farSpin' : 'farPace';
  bool get _split => _set[_farKey] != null;
  List? get _own => widget.sheet.against.where((a) => a['batter'] == _batter).firstOrNull?['fields'][_phase];
  List get _field => _own ?? (_far && _split ? _set[_farKey] : _set[_key]);

  /// Tells the sheet over the page, which is no part of it, to show what was chosen.
  final _news = ValueNotifier(0);

  @override
  void dispose() {
    _news.dispose();
    super.dispose();
  }

  void _show(VoidCallback what) {
    setState(what);
    _news.value++;
  }

  void _change(VoidCallback what) {
    widget.change(what);
    _news.value++;
  }

  void _put(List field) => _change(() {
    if (_batter.isEmpty) {
      _set[_far && _split ? _farKey : _key] = field;
      return;
    }
    final against = widget.sheet.against;
    var own = against.where((a) => a['batter'] == _batter).firstOrNull;
    if (own == null) {
      against.add(
        own = <String, dynamic>{
          'batter': _batter,
          'fields': <dynamic>[null, null, null],
        },
      );
    }
    own['fields'][_phase] = field;
  });

  void _forget() => _change(() {
    final against = widget.sheet.against;
    against.firstWhere((a) => a['batter'] == _batter)['fields'][_phase] = null;
    against.removeWhere((a) => (a['fields'] as List).every((f) => f == null));
  });

  void _style(String powerplay, String spin, String middle, String middleSpin, String death) => _change(() {
    Json both(String pace, String spin) => {
      'pace': [..._presets[pace]!.$3],
      'spin': [..._presets[spin]!.$3],
    };
    widget.sheet.tactics['fields'] = [both(powerplay, spin), both(middle, middleSpin), both(death, death)];
  });

  Oval get _oval => _ovals[_far && _split && _batter.isEmpty ? 1 : 0];

  String? get _preset {
    final field = _field.toSet();
    return _presets.entries.where((e) => field.containsAll(e.value.$3)).lastOrNull?.key;
  }

  /// The ground takes what the two rows of choices leave, so that all of it is in sight. The rest is behind the name of the
  /// field.
  @override
  Widget build(BuildContext context) {
    super.build(context);
    final name = _presets[_preset]?.$1 ?? 'Your own field';
    final whom = _batter.isNotEmpty
        ? 'Against ${context.session.players[_batter]?.name}'
        : [if (_split) _far ? 'Even overs' : 'Odd overs', 'Every batter'].join(', ');
    final chosen = Semantics(
      button: true,
      label: 'This field: $name, $whom',
      excludeSemantics: true,
      onTap: _open,
      child: Material(
        color: Around.of(context).menu,
        // Edged as a field, as it opens what is chosen here.
        shape: Theme.of(context).inputDecorationTheme.enabledBorder! as OutlineInputBorder,
        child: InkWell(
          borderRadius: fieldCorners,
          onTap: _open,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 5, 8, 5),
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(name, style: bold.copyWith(fontSize: 15, color: Shade.ink)),
                      ),
                      Whole(whom, lines: 1, style: sandText.copyWith(fontSize: 13, height: 1.2)),
                    ],
                  ),
                ),
                const Arrow(false),
              ],
            ),
          ),
        ),
      ),
    );
    final kind = Segments(const ['Pace', 'Spin'], {_spin ? 1 : 0}, (i) => setState(() => _spin = i == 1));
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                PhasePick(_phase, (i) => setState(() => _phase = i)),
                // One field for a batter stands for every kind of bowler.
                if (_batter.isNotEmpty)
                  chosen
                else if (largeText(context)) ...[
                  kind,
                  chosen,
                ] else
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        Expanded(flex: 7, child: kind),
                        Expanded(flex: 11, child: chosen),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        SliverLayoutBuilder(
          builder: (context, room) {
            final foot = 8 + MediaQuery.paddingOf(context).bottom, left = room.viewportMainAxisExtent - room.precedingScrollExtent - foot;
            final side = min(room.crossAxisExtent - 24, max(left, 240.0));
            return SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.only(top: max(0, (left - side) / 2), bottom: foot),
                child: Center(
                  child: SizedBox.square(
                    dimension: side,
                    child: _Drawing(field: _field, oval: _oval, put: _put),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  void _open() =>
      openSheet<void>(context, ListenableBuilder(listenable: _news, builder: (context, _) => Sheet('This field', _more(context)))).ignore();

  List<Widget> _more(BuildContext context) {
    final pool = context.session.players, field = _field, oval = _oval, preset = _preset;
    final offered = [
      for (final id in _presets.keys)
        if (_phase > 0 || _forPowerplay.contains(id) || id == preset) id,
    ];
    return [
      Pick<String>(
        preset ?? '',
        {if (preset == null) '': 'Your own field', for (final id in offered) id: _presets[id]!.$1},
        (id) => id.isEmpty ? null : _put([..._presets[id]!.$3]),
        label: 'Ready-made field',
        notes: {for (final id in offered) id: _presets[id]!.$2},
      ),
      Pick<String>(
        _batter,
        {
          '': 'Every batter',
          for (final id in widget.rivals)
            if (pool[id] case final p?) id: p.name,
        },
        (id) => _show(() => _batter = id),
        label: 'Against',
      ),
      if (_batter.isNotEmpty)
        _own == null
            ? const Text('They get the usual field until you change it here.', style: seaText)
            : FilledButton(style: Around.of(context).second, onPressed: _forget, child: const Text('Back to the usual field'))
      else ...[
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Same field at both ends'),
          subtitle: const Text('The rope is not equally far on both sides', style: seaText),
          value: !_split,
          onChanged: (same) => _change(() {
            same ? _set.remove(_farKey) : _set[_farKey] = [..._set[_key]];
            _far = !same;
          }),
        ),
        if (_split) Segments(const ['Odd overs', 'Even overs'], {_far ? 1 : 0}, (i) => _show(() => _far = i == 1)),
      ],
      if (!widget.playing)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Captain may move one fielder an over'),
          subtitle: const Text('Where a batter keeps scoring', style: seaText),
          value: widget.sheet.j['captainMoves'],
          onChanged: (v) => _change(() => widget.sheet.j['captainMoves'] = v),
        ),
      Named(
        'Set every field at once',
        Grid(
          columns: 3,
          children: [
            for (final (name, set) in [
              ('Attacking', () => _style('newBall', 'spinAttack', 'newBall', 'spinAttack', 'squeeze')),
              ('Balanced', () => _style('powerplay', 'powerplay', 'middle', 'middle', 'yorker')),
              ('Defensive', () => _style('powerplaySave', 'powerplaySave', 'protect', 'protect', 'protect')),
            ])
              FilledButton(
                style: Around.of(context).second.copyWith(padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8))),
                onPressed: set,
                child: FittedBox(fit: BoxFit.scaleDown, child: Text(name)),
              ),
          ],
        ),
      ),
      const Text('Drag a fielder on the ground, or tap a name. Seen from behind the bowler, to a right-hander.', style: seaText),
      Wrap(
        spacing: 6,
        children: [
          for (final (i, at) in field.indexed)
            ActionChip(
              materialTapTargetSize: MaterialTapTargetSize.padded,
              label: Text(at is String ? places[at]!.$1 : 'Near ${places[oval.nearest(oval.spot(at))]!.$1.toLowerCase()}'),
              onPressed: () => _choose(field, i),
            ),
        ],
      ),
      Named(
        'How fields work',
        Column(
          children: [
            for (final (icon, title, text) in [
              (Icons.layers_outlined, 'All overs', 'Sets every phase at once. You can then change each of them.'),
              (Icons.person_outline, 'One batter', 'Their field is used whenever they are on strike, for pace and spin.'),
              (Icons.flip, 'Left-handers', 'They get the mirror image of your field.'),
              (
                Icons.swap_vert,
                'Odd and even overs',
                'Bowled from opposite ends. The ground turns round, so the boundary is closer on different sides.',
              ),
              if (widget.sheet.j['captainMoves'] == true)
                (
                  Icons.open_with,
                  'Captain’s move',
                  'Once an over at most, to where a batter keeps scoring. The next over starts from your field again.',
                ),
            ])
              Meaning(Icon(icon, size: 30, color: Shade.gold), title, text, cream: true),
          ],
        ),
      ),
    ];
  }

  Future<void> _choose(List field, int i) async {
    final at = await openSheet<String>(
      context,
      Sheet('Move this fielder', [
        Column(
          children: [
            for (final MapEntry(:key, :value) in places.entries)
              if (!field.contains(key)) Builder(builder: (context) => Way(value.$1, () => Navigator.pop(context, key))),
          ],
        ),
      ]),
    );
    if (at != null) _put([...field]..[i] = at);
  }
}

/// The ground with nine fielders to drag. Only the drawing repaints under the finger.
class _Drawing extends StatefulWidget {
  const _Drawing({required this.field, required this.oval, required this.put});
  final List field;
  final Oval oval;
  final void Function(List field) put;

  @override
  State<_Drawing> createState() => _DrawingState();
}

class _DrawingState extends State<_Drawing> {
  static const _snap = 2.5, _grab = 10.0;

  /// The fielder under the finger, and where it is now.
  final _held = ValueNotifier<(int, Offset)?>(null);
  double _side = 1;

  @override
  void dispose() {
    _held.dispose();
    super.dispose();
  }

  Offset _metres(Offset point) {
    final p = point * (2 * widget.oval.reach / _side) - Offset(widget.oval.reach, widget.oval.reach);
    return Offset(-p.dx, p.dy);
  }

  int? _under(Offset point) {
    final at = _metres(point);
    int? best;
    var least = _grab;
    for (final (i, f) in widget.field.indexed) {
      final away = (widget.oval.spot(f) - at).distance;
      if (away < least) (best, least) = (i, away);
    }
    return best;
  }

  void _move(Offset point) => _held.value = (_held.value!.$1, widget.oval.inside(_metres(point)));

  void _drop() {
    final held = _held.value;
    _held.value = null;
    if (held == null) return;
    final (i, at) = held;
    final name = widget.oval.nearest(at);
    final named = (widget.oval.spot(name) - at).distance <= _snap && (widget.field[i] == name || !widget.field.contains(name));
    double round(double n) => (n * 10).round() / 10;
    widget.put([...widget.field]..[i] = named ? name : {'x': round(at.dx), 'y': round(at.dy)});
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'The field. The names below move the fielders too.',
    child: LayoutBuilder(
      builder: (_, box) {
        _side = box.maxWidth;
        return RawGestureDetector(
          gestures: {
            _Grab: GestureRecognizerFactoryWithHandlers<_Grab>(
              () => _Grab((at) => _under(at) != null),
              (g) => g
                ..dragStartBehavior = DragStartBehavior.down
                ..onStart = (d) {
                  final i = _under(d.localPosition);
                  if (i != null) _held.value = (i, widget.oval.spot(widget.field[i]));
                }
                ..onUpdate = (d) {
                  if (_held.value != null) _move(d.localPosition);
                }
                ..onEnd = ((_) => _drop())
                ..onCancel = _drop,
            ),
          },
          child: RepaintBoundary(
            child: CustomPaint(size: Size.square(_side), painter: _FieldPainter(widget.field, widget.oval, _held)),
          ),
        );
      },
    ),
  );
}

/// Takes the finger at once when it comes down on a fielder; elsewhere the page scrolls.
class _Grab extends PanGestureRecognizer {
  _Grab(this.hits);
  final bool Function(Offset at) hits;

  @override
  bool isPointerAllowed(PointerEvent event) => hits(event.localPosition) && super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

/// A field that is only looked at.
class FieldView extends StatelessWidget {
  const FieldView(this.field, this.oval, {super.key});
  final List field;
  final Oval oval;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'The field: ${field.map((f) => places[f is String ? f : oval.nearest(oval.spot(f))]!.$1).join(', ')}',
    child: AspectRatio(
      aspectRatio: 1,
      child: RepaintBoundary(child: CustomPaint(painter: _FieldPainter(field, oval, ValueNotifier(null)))),
    ),
  );
}

class _FieldPainter extends CustomPainter {
  _FieldPainter(this.field, this.oval, this.held) : super(repaint: held);
  final List field;
  final Oval oval;
  final ValueNotifier<(int, Offset)?> held;

  @override
  void paint(Canvas canvas, Size size) {
    Offset on(Offset p) => oval.on(p, size);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Shade.cream;
    final fill = Paint();
    oval.paint(canvas, size);
    // The keeper and the bowler, who cannot be moved.
    canvas
      ..drawCircle(on(const Offset(0, -11)), 6, line)
      ..drawCircle(on(const Offset(0, 25)), 6, line);
    final now = held.value;
    for (final (i, f) in field.indexed) {
      if (i == now?.$1) continue;
      final p = on(oval.spot(f));
      canvas
        ..drawCircle(p, 8, fill..color = Turf.man)
        ..drawCircle(p, 8, line);
    }
    if (now == null) return;
    final at = on(now.$2);
    canvas
      ..drawCircle(at, 22, fill..color = Shade.gold.withAlpha(110))
      ..drawCircle(at, 10, fill..color = Shade.gold);
    // Above the finger, and never outside the drawing.
    final text = TextPainter(
      text: TextSpan(
        text: places[oval.nearest(now.$2)]!.$1,
        style: big(16, color: Shade.cream),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final box = Rect.fromLTWH(
      (at.dx - text.width / 2 - 8).clamp(0, size.width - text.width - 16),
      at.dy < 80 ? at.dy + 34 : at.dy - 62,
      text.width + 16,
      text.height + 8,
    );
    canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(8)), fill..color = Shade.box);
    text
      ..paint(canvas, box.topLeft + const Offset(8, 4))
      ..dispose();
  }

  @override
  bool shouldRepaint(_FieldPainter old) => old.field != field || old.oval != oval;
}
