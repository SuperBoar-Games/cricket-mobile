/// Between trading and the league: every manager signs off the squad, with a slogan and a statement.
library;

import 'package:material_ui/material_ui.dart';

import 'calendar.dart';
import 'cup_teams.dart';
import 'room.dart';
import 'scene.dart';
import 'theme.dart';
import 'widgets.dart';

class SignOff extends StatefulWidget {
  const SignOff(this.room, {super.key});
  final Room room;

  @override
  State<SignOff> createState() => _SignOffState();
}

class _SignOffState extends State<SignOff> {
  // A regional contest is entered with one.
  late final _slogan = TextEditingController(text: widget.room.cup.immortal ? widget.room.own?.slogan : null);
  final _statement = TextEditingController();

  @override
  void dispose() {
    _slogan.dispose();
    _statement.dispose();
    super.dispose();
  }

  Future<void> _sign() async {
    final sure = await confirm(
      context,
      title: 'Sign off ${widget.room.own!.name}?',
      body: 'Your squad, slogan and statement are fixed for the season, and everyone in the cup sees them.',
      yes: 'Sign off',
    );
    if (sure) {
      await widget.room.act('signOff', 'POST', 'team/sign-off', {'slogan': _slogan.text.trim(), 'statement': _statement.text.trim()});
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room, cup = room.cup, own = room.own;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (own != null && !own.signed)
          SandPart('Sign off your squad', [
            SandRow('Check your squad', onTap: () => showSquad(context, room, own.id)),
            const SizedBox(height: 10),
            Named('Season slogan', TextField(controller: _slogan, maxLength: 50, textCapitalization: TextCapitalization.sentences)),
            const SizedBox(height: 4),
            Named(
              'Your aims, if you like',
              TextField(controller: _statement, maxLength: 280, maxLines: null, textCapitalization: TextCapitalization.sentences),
            ),
            const SizedBox(height: 8),
            Go('Sign off', room.you.can('signOff') ? _sign : null),
          ]),
        SeasonCalendar(room),
        Slogans(room, title: 'Teams this season', aside: '${cup.teams.where((t) => t.signed).length} of ${cup.teams.length} signed'),
      ],
    );
  }
}

/// Every team with what it signed.
class Slogans extends StatelessWidget {
  const Slogans(this.room, {super.key, required this.title, this.aside});
  final Room room;
  final String title;
  final String? aside;

  @override
  Widget build(BuildContext context) {
    final teams = [...room.cup.teams.where((t) => !t.removed)];
    return SandPart(title, aside: aside == null ? null : Text(aside!), [
      for (final t in teams)
        SandLine(
          onTap: () => showSquad(context, room, t.id),
          last: t == teams.last,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                spacing: 12,
                children: [
                  Shirt(t.jersey, t.emblem, size: 45, computer: t.computer),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.name, style: bold.copyWith(fontSize: 16, color: Shade.ink)),
                        Text(t.id == room.you.team ? 'You' : t.manager ?? 'Computer', style: sandText),
                      ],
                    ),
                  ),
                  if (t.signed)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Sign('Signed'),
                        if (t.signedAt case final at?) Text(when(context, at), style: sandText.copyWith(fontSize: 13)),
                      ],
                    )
                  else if (room.cup.status == 'signing')
                    const Sign('Not signed yet', gold: true),
                ],
              ),
              if ([t.slogan ?? '', t.statement ?? ''] case final words when words.any((w) => w.isNotEmpty)) _Words(words),
            ],
          ),
        ),
    ]);
  }
}

/// What a team signed, its slogan and its aims, as words that come from the shirt above.
class _Words extends StatelessWidget {
  const _Words(this.words);
  final List<String> words;

  @override
  Widget build(BuildContext context) {
    final [slogan, aims] = words;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 4),
      child: DecoratedBox(
        decoration: ShapeDecoration(color: Shade.field, shape: const _Bubble()),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 15, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              if (slogan.isNotEmpty) Text(slogan, style: big(17, color: Shade.ink)),
              if (aims.isNotEmpty) Text(aims, style: sandText.copyWith(fontSize: 15)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bubble extends OutlinedBorder {
  const _Bubble();
  static const _tail = 8.0;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => Path()
    ..addRRect(RRect.fromLTRBR(rect.left, rect.top + _tail, rect.right, rect.bottom, const Radius.circular(12)))
    ..addPolygon([
      Offset(rect.left + 12, rect.top + _tail),
      Offset(rect.left + 20, rect.top),
      Offset(rect.left + 28, rect.top + _tail),
    ], true);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => getOuterPath(rect);
  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}
  @override
  OutlinedBorder copyWith({BorderSide? side}) => this;
  @override
  ShapeBorder scale(double t) => this;
}
