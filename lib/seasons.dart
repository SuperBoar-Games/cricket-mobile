/// The seasons of a cup: the one that is open, those before it with their champions, and the start of the next.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'cup.dart';
import 'models.dart';
import 'motion.dart';
import 'room.dart';
import 'scene.dart';
import 'session.dart';
import 'statistics.dart';
import 'theme.dart';
import 'widgets.dart';

/// From one season to another, in place of the page that is open.
void _turn(BuildContext context, int cup) =>
    Navigator.pushReplacement(context, MaterialPageRoute<void>(builder: (_) => CupPage(CupLink(cup)))).ignore();

/// Beside the name of the cup: which season is open, and the way to the others.
class SeasonPick extends StatelessWidget {
  const SeasonPick(this.cup, {super.key});
  final Cup cup;

  @override
  Widget build(BuildContext context) => OnSand(
    child: Pick<int>(
      cup.id,
      {for (final s in cup.seasons.reversed) s.id: 'Season ${s.number}'},
      (id) => id == cup.id ? null : _turn(context, id),
      label: 'Season',
      sign: true,
    ),
  );
}

/// The shirts of the champions on a line, the latest season first. Only for a cup that has more than one season.
class Seasons extends StatelessWidget {
  const Seasons(this.room, {super.key});
  final Room room;

  static const _least = 136.0;

  @override
  Widget build(BuildContext context) {
    final cup = room.cup, large = largeText(context);
    return SandPart('Champions', [
      LayoutBuilder(
        builder: (context, box) {
          final wide = max(large ? _least * 1.5 : _least, box.maxWidth / cup.seasons.length);
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final s in cup.seasons.reversed) SizedBox(width: wide, child: _season(context, s))],
            ),
          );
        },
      ),
      const SizedBox(height: 12),
      Give(
        FilledButton(
          style: secondOnSand,
          onPressed: () => open<void>(context, CupStatistics(room, all: true)),
          child: const Text('Statistics of all seasons'),
        ),
      ),
      const SizedBox(height: 4),
    ]);
  }

  Widget _season(BuildContext context, CupSeason s) {
    final won = s.champion;
    return Semantics(
      button: s.id != room.cup.id,
      selected: s.id == room.cup.id,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: s.id == room.cup.id ? null : () => _turn(context, s.id),
        child: CustomPaint(
          painter: _Rope(Shade.onSand),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 7, 6, 4),
            child: Column(
              children: [
                if (won == null)
                  Opacity(opacity: 0.55, child: ShirtBack(null, size: 100))
                else
                  Shirt(won['jersey'], won['emblem'], size: 100),
                const SizedBox(height: 8),
                Text(
                  won?['name'] ?? (s.status == 'finished' ? 'No champion' : 'Still to be won'),
                  textAlign: TextAlign.center,
                  style: bold.copyWith(color: Shade.ink),
                ),
                Text('Season ${s.number}', textAlign: TextAlign.center, style: sandText),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The piece of the line above one shirt. The next one goes on where it ends.
class _Rope extends CustomPainter {
  const _Rope(this.colour);
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..moveTo(0, 2)
      ..quadraticBezierTo(size.width / 2, 22, size.width, 2),
    Paint()
      ..color = colour
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2,
  );

  @override
  bool shouldRepaint(_Rope old) => old.colour != colour;
}

/// On a season that is no longer the newest: the way to that one.
class Earlier extends StatelessWidget {
  const Earlier(this.cup, {super.key});
  final Cup cup;

  static bool of(Cup cup) => !cup.lastSeason && cup.seasons.isNotEmpty;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: RowCard([
      SandRow(
        'This is season ${cup.number}',
        about: 'Go to season ${cup.seasons.last.number}, the newest',
        last: true,
        onTap: () => _turn(context, cup.seasons.last.id),
      ),
    ]),
  );
}

/// After the final the same people can play again.
class NextSeason extends StatelessWidget {
  const NextSeason(this.room, {super.key});
  final Room room;

  /// A server without seasons says nothing about the next one.
  static bool of(Room room) => room.cup.friendly && room.cup.status == 'finished' && room.cup.lastSeason && room.cup.seasons.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final cup = room.cup, next = cup.number + 1;
    Future<void> start([String? name]) async {
      final Json made = await context.session.api.call('POST', '/v1/cups/${room.id}/seasons', body: {'name': ?name});
      if (context.mounted) _turn(context, made['id']);
    }

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Night(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            Text('Play again', style: big(20)),
            Text('Season $next has the same people and teams. A new auction makes new squads. The code and the chat stay.', style: seaText),
            const SizedBox(height: 6),
            if (room.you.can('nextSeason'))
              Go('Start season $next', () async {
                try {
                  await start();
                } on Refused catch (e) {
                  if (e.code != 'cup_name_taken' || !context.mounted) rethrow;
                  await openSheet<void>(context, _Rename(e.message, next, start));
                }
              })
            else
              Text('${cup.organiser?.name ?? 'The organiser'} can start it.', style: seaText),
          ],
        ),
      ),
    );
  }
}

/// Another cup took the name in the meantime.
class _Rename extends StatefulWidget {
  const _Rename(this.taken, this.next, this.start);
  final String taken;
  final int next;
  final Future<void> Function(String name) start;

  @override
  State<_Rename> createState() => _RenameState();
}

class _RenameState extends State<_Rename> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Sheet('Choose another name', [
    Text(widget.taken, style: seaText),
    Named('Name of the cup', CupNameField(_name, hint: '')),
    ListenableBuilder(
      listenable: _name,
      builder: (context, _) => Go(
        'Start season ${widget.next}',
        _name.text.trim().isEmpty
            ? null
            : () async {
                final sheet = Navigator.of(context);
                final name = _name.text.trim();
                // The new season takes the place of the page below, so the sheet goes first once the name is free.
                await widget.start(name);
                if (sheet.mounted && sheet.canPop() && context.mounted) sheet.pop();
              },
        inline: true,
      ),
    ),
  ]);
}
