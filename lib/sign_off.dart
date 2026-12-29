/// Between trading and the league: every manager signs off the squad, with a slogan and a statement.
library;

import 'package:material_ui/material_ui.dart';

import 'calendar.dart';
import 'cup_teams.dart';
import 'room.dart';
import 'scene.dart';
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
        SandRow(
          t.name,
          own: t.id == room.you.team,
          lead: Shirt(t.jersey, t.emblem, size: 45),
          about: !t.signed
              ? 'Not signed yet'
              : [
                  if (t.slogan case final slogan? when slogan.isNotEmpty) slogan,
                  if (t.statement case final statement? when statement.isNotEmpty) statement,
                  if (t.signedAt case final at?) 'Signed by ${t.manager ?? 'the computer'}, ${whenMid(context, at)}',
                ].join('\n'),
          onTap: () => showSquad(context, room, t.id),
          last: t == teams.last,
        ),
    ]);
  }
}
