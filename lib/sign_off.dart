/// Between trading and the league: every manager signs off the squad, with a slogan and a statement.
library;

import 'package:material_ui/material_ui.dart';

import 'players.dart';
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
  final _slogan = TextEditingController(), _statement = TextEditingController();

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
      body: 'Your squad, slogan and statement are fixed for the season. Everyone in the tournament can see them.',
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
        if (own != null && !own.signed) ...[
          const SandHead('Sign off your squad'),
          FilledButton(style: secondOnSand, onPressed: () => showSquad(context, room, own.id), child: const Text('Check your squad')),
          const SizedBox(height: 12),
          TextField(
            controller: _slogan,
            maxLength: 50,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Season slogan'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _statement,
            maxLength: 280,
            maxLines: null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Your aims, if you like'),
          ),
          const SizedBox(height: 8),
          Go('Sign off', room.you.can('signOff') ? _sign : null),
        ],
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
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SandHead(title, aside: aside == null ? null : Text(aside!)),
      for (final t in room.cup.teams)
        if (!t.removed)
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
          ),
    ],
  );
}
