/// A new match outside a cup, against the computer or a person.
library;

import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'cup.dart';
import 'match.dart';
import 'models.dart';
import 'motion.dart';
import 'scene.dart';
import 'sea_chart.dart' show PitchMark;
import 'sections.dart' show Segments;
import 'session.dart';
import 'team_sheet.dart';
import 'theme.dart';
import 'widgets.dart';

class QuickPage extends StatelessWidget {
  const QuickPage({super.key});

  @override
  Widget build(BuildContext context) => ScenePage(
    title: 'Quick match',
    body: Fetch(
      '/v1/matches/squads',
      loading: Loading('Loading the teams', const [Pale.cards], scene: MediaQuery.sizeOf(context).height < 700 ? 0 : 124),
      around: (blank) => Beach(child: blank),
      // Inside the page the height of the keyboard is gone.
      (_, answer, again) {
        final squads = (answer['squads'] as List).cast<Json>();
        if (squads.length >= 2) return _New(squads, typing: MediaQuery.viewInsetsOf(context).bottom > 0);
        return Beach(
          child: Nothing(
            'Quick matches are unavailable',
            'At least two squads are needed to start a quick match.',
            button: 'Try again',
            go: () => attempt(context, again),
          ),
        );
      },
    ),
  );
}

class _New extends StatefulWidget {
  const _New(this.squads, {required this.typing});
  final List<Json> squads;

  /// The keyboard takes half of the page, so only the button that starts stays below the field.
  final bool typing;

  @override
  State<_New> createState() => _NewState();
}

class _NewState extends State<_New> {
  late String _own = widget.squads[0]['id'], _rival = widget.squads[1]['id'];
  String _pitch = '';
  bool _person = false;

  /// Whose team the shirts choose.
  bool _forRival = false;
  final _name = TextEditingController();

  /// The other side takes the squad that is given up, so that both never have the same.
  void _pick(String id) => setState(() {
    if (_forRival && !_person) {
      if (id == _own) _own = _rival;
      _rival = id;
    } else {
      if (id == _rival) _rival = _own;
      _own = id;
    }
  });

  /// The teams that were changed here, by squad. Any other plays as its squad usually does.
  final _changed = <String, Json>{};

  /// The ground is not known before the match begins, so fields are set on a plain round one.
  static final _edge = List.filled(40, 70);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final Json? sheet = _changed[_own];
    // Set while another team was across the pitch; the server refuses fields for batters who do not play.
    final List rivals = _person ? const [] : _squad(_rival)['players'];
    final Json made = await context.session.api.call(
      'POST',
      '/v1/matches',
      body: {
        'squad': _own,
        if (_person) 'against': _name.text.trim() else 'opponent': _rival,
        if (_pitch.isNotEmpty) 'pitch': _pitch,
        if (sheet != null)
          'sheet': {
            ...sheet,
            if (sheet['against'] case final List against)
              'against': [
                for (final a in against)
                  if (rivals.contains(a['batter'])) a,
              ],
          },
      },
    );
    // Not awaited: the button is free again as soon as the match is open.
    if (mounted) open<void>(context, MatchPage(made['id'])).ignore();
  }

  Json _squad(String id) => widget.squads.firstWhere((s) => s['id'] == id);

  void _setUp() {
    final own = _squad(_own), players = (own['players'] as List).cast<String>();
    final Json usual = own['sheet'];
    open<void>(
      context,
      TeamSheetPage(
        rival: !_person
            ? _squad(_rival)['name']
            : _name.text.trim().isEmpty
            ? 'another manager'
            : _name.text.trim(),
        players: players,
        edge: _edge,
        from: _changed[_own] ?? usual,
        previous: usual,
        again: 'Your usual eleven',
        rivals: _person ? const [] : (_squad(_rival)['players'] as List).cast(),
        impact: true,
        surge: true,
        save: (context, sheet) async {
          if ((sheet['xi'] as List).length < Sheet11.most) {
            say(context, 'Pick 11 players first.');
            return false;
          }
          final same = jsonEncode(sheet) == jsonEncode(Sheet11.of(usual, players).j);
          setState(() => same ? _changed.remove(_own) : _changed[_own] = sheet);
          return true;
        },
      ),
    ).ignore();
  }

  @override
  Widget build(BuildContext context) {
    final own = _squad(_own), rival = _squad(_rival);
    const gap = SizedBox(height: 12);
    final start = Go(_person ? 'Send invitation' : 'Start match', _person && _name.text.trim().isEmpty ? null : _start);
    return Footed(
      foot: widget.typing ? start : _YourTeam(_changed[_own] ?? own['sheet'], _changed.containsKey(_own), _setUp, start),
      child: Coast(
        'quick',
        refresh: null,
        // On a small phone the room goes to the way to your team.
        scene: (context, room) => room.height < 600
            ? const SizedBox(height: 18)
            : bay(124, sun: const Offset(195, 38), _Sides(own['jersey'], _person ? null : rival['jersey'], _pitch))(context, room),
        sand: [
          Segments(const ['Computer', 'Person'], {_person ? 1 : 0}, (i) => setState(() => _person = i == 1)),
          const SizedBox(height: 10),
          if (_person) ...[
            Named('Their username', TextField(controller: _name, autocorrect: false, onChanged: (_) => setState(() {}))),
            const SizedBox(height: 10),
          ],
          _Whose(own['name'], _person ? null : rival['name'], _forRival && !_person, (rival) => setState(() => _forRival = rival)),
          const SizedBox(height: 8),
          SquadShirts(widget.squads, _forRival && !_person ? _rival : _own, _pick),
          gap,
          _Pitches(_pitch, (p) => setState(() => _pitch = p)),
        ],
      ),
    );
  }
}

/// Something to choose by its picture. The chosen one is dark.
class _Card extends StatelessWidget {
  const _Card(this.label, this.on, this.pick, this.child);
  final String label;
  final bool on;
  final VoidCallback pick;
  final Widget child;

  static const _round = BorderRadius.all(Radius.circular(12));

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    inMutuallyExclusiveGroup: true,
    label: label,
    excludeSemantics: true,
    onTap: pick,
    child: Material(
      color: on ? Shade.dark : Around.of(context).menu,
      borderRadius: _round,
      child: InkWell(borderRadius: _round, onTap: pick, child: child),
    ),
  );
}

/// Whose team is chosen below: both sides with the team they have, or only yours against a person.
class _Whose extends StatelessWidget {
  const _Whose(this.own, this.rival, this.forRival, this.pick);
  final String own;
  final String? rival;
  final bool forRival;
  final void Function(bool rival) pick;

  @override
  Widget build(BuildContext context) {
    Widget words(String label, String name, bool on) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, style: sandText.copyWith(fontSize: 13, height: 1.25, color: on ? Shade.onSea : Shade.onSand)),
          Text(name, style: bold.copyWith(fontSize: 15, color: on ? Shade.cream : Shade.dark)),
        ],
      ),
    );
    final sides = [
      for (final (label, name, side) in [('You manage', own, false), if (rival case final name?) ('Computer manages', name, true)])
        rival == null
            ? Text.rich(
                TextSpan(
                  text: '$label  ',
                  style: sandText,
                  children: [
                    TextSpan(
                      text: name,
                      style: bold.copyWith(fontSize: 16, color: Shade.dark),
                    ),
                  ],
                ),
              )
            : _Card('$label $name', side == forRival, () => pick(side), words(label, name, side == forRival)),
    ];
    if (rival == null) return sides.single;
    return largeText(context)
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 6, children: sides)
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [for (final side in sides) Expanded(child: side)],
            ),
          );
  }
}

/// Give names more room as the phone's text grows.
class SquadShirts extends StatelessWidget {
  const SquadShirts(this.squads, this.value, this.pick, {super.key});
  final String value;
  final List<Json> squads;
  final void Function(String id) pick;

  @override
  Widget build(BuildContext context) {
    const gap = 6.0;
    final cards = [
      for (final s in squads)
        _Card(
          s['name'],
          s['id'] == value,
          () => pick(s['id']),
          Padding(
            padding: const EdgeInsets.fromLTRB(3, 6, 3, 5),
            child: Column(
              spacing: 3,
              children: [
                Shirt(s['jersey'], null, size: 50),
                Text(
                  s['name'],
                  textAlign: TextAlign.center,
                  style: tiny.copyWith(fontWeight: FontWeight.w600, color: s['id'] == value ? Shade.cream : Shade.dark),
                ),
              ],
            ),
          ),
        ),
    ];
    return LayoutBuilder(
      builder: (context, bounds) {
        final width = MediaQuery.textScalerOf(context).scale(tiny.fontSize!) * 5.5;
        final columns = ((bounds.maxWidth + gap) / (width + gap)).clamp(1, 4).floor();
        return Grid(columns: columns, gap: gap, children: cards);
      },
    );
  }
}

class _Pitches extends StatelessWidget {
  const _Pitches(this.value, this.pick);
  final String value;
  final void Function(String pitch) pick;

  @override
  Widget build(BuildContext context) {
    const cards = [
      ('', 'Left to chance', 'Seen at the toss'),
      ('sporting', 'Sporting', 'Fair to both'),
      ('flat', 'Flat', 'Good for batters'),
      ('green', 'Green', 'Helps pace'),
      ('dry', 'Crumbling', 'Helps spin'),
    ];
    Widget card(String pitch, String name, String text) {
      final on = pitch == value;
      return _Card(
        'Pitch: $name. $text',
        on,
        () => pick(pitch),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 6, 2, 6),
          child: Column(
            children: [
              DecoratedBox(
                decoration: const BoxDecoration(color: Shade.sand, borderRadius: BorderRadius.all(Radius.circular(8))),
                child: SizedBox.square(
                  dimension: 36,
                  child: Center(
                    child: pitch.isEmpty
                        ? Text(
                            '?',
                            textScaler: TextScaler.noScaling,
                            style: big(25, color: Shade.dark),
                          )
                        : CustomPaint(size: const Size.square(28), painter: PitchMark(pitch)),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  name.replaceFirst(' to ', ' to\n'),
                  textAlign: TextAlign.center,
                  style: bold.copyWith(fontSize: 12, height: 1.15, color: on ? Shade.cream : Shade.dark),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                text,
                textAlign: TextAlign.center,
                style: sandText.copyWith(fontSize: 12, height: 1.15, color: on ? Shade.onSea : Shade.onSand),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        ExcludeSemantics(
          child: Text.rich(
            TextSpan(
              text: 'Pitch  ',
              style: sandText,
              children: [
                TextSpan(
                  text: pitches[value]?.$1 ?? 'Left to chance',
                  style: bold.copyWith(fontSize: 16, color: Shade.dark),
                ),
              ],
            ),
          ),
        ),
        LayoutBuilder(
          builder: (context, bounds) {
            final scaledSize = MediaQuery.textScalerOf(context).scale(12);
            final columns = bounds.maxWidth >= 368 && scaledSize <= 14 ? 5 : 3;
            return Grid(columns: columns, gap: 5, children: [for (final (pitch, name, text) in cards) card(pitch, name, text)]);
          },
        ),
      ],
    );
  }
}

/// Whether the team is the usual one and who leads it, the way to change it before the match, and the button that starts.
class _YourTeam extends StatelessWidget {
  const _YourTeam(this.sheet, this.changed, this.change, this.start);
  final Json sheet;
  final bool changed;
  final VoidCallback change;
  final Widget start;

  @override
  Widget build(BuildContext context) {
    final pool = context.session.players, leaders = sheet['leaders'] as Map? ?? const {};
    String who(String role) => pool[leaders[role]]?.name ?? 'nobody yet';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        FootWords(changed ? 'Changed by you' : 'Your usual eleven', 'Captain ${who('captain')}, keeper ${who('keeper')}'),
        Abreast([
          FilledButton(
            style: Around.of(context).second,
            onPressed: change,
            child: const Text('Set up your team', textAlign: TextAlign.center),
          ),
          start,
        ]),
      ],
    );
  }
}

/// What the buttons below it are about, in the bar at the foot.
class FootWords extends StatelessWidget {
  const FootWords(this.title, this.text, {super.key});
  final String title, text;

  @override
  Widget build(BuildContext context) =>
      // The page above needs the room when the letters are large.
      MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: big(20, color: Shade.cream)),
              Text(text, style: seaText.copyWith(fontSize: 14)),
            ],
          ),
        ),
      );
}

/// The two shirts on the shore, and between them the pitch once it is chosen.
class _Sides extends StatelessWidget {
  const _Sides(this.own, this.rival, this.pitch);
  final String own, pitch;

  /// Null for a person, whose squad is not known yet.
  final String? rival;

  static const _high = 100.0;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: Center(heightFactor: 1, child: _shirt(own))),
        SizedBox(
          width: 44,
          height: 74,
          child: Center(
            child: pitch.isEmpty
                ? Text('v', style: big(30, color: Shade.dark))
                : CustomPaint(size: const Size.square(44), painter: PitchMark(pitch)),
          ),
        ),
        Expanded(
          child: Center(
            heightFactor: 1,
            child: rival == null
                ? Image.asset('assets/shirts/pines.webp', key: const ValueKey('?'), height: _high, color: Shade.dark)
                : _shirt(rival!, computer: true),
          ),
        ),
      ],
    ),
  );

  Widget _shirt(String jersey, {bool computer = false}) => AnimatedSwitcher(
    duration: Motion.still ? Duration.zero : Motion.long,
    layoutBuilder: stacked,
    child: Shirt(jersey, null, key: ValueKey(jersey), size: _high, computer: computer),
  );
}
