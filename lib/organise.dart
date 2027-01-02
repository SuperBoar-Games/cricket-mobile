/// What the organisers arrange: who helps, when the auction starts, who runs a team, the watch link, and cancelling.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'cup.dart';
import 'frame.dart';
import 'immortal.dart' show leaveContest;
import 'models.dart';
import 'recruitment.dart' show regionOf;
import 'room.dart';
import 'scene.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

class OrganisePage extends StatelessWidget {
  const OrganisePage(this.room, {super.key});
  final Room room;

  @override
  Widget build(BuildContext context) => ScenePage(
    title: 'Running the cup',
    actions: const [],
    body: ListenableBuilder(
      listenable: room,
      builder: (context, _) {
        if (!room.loaded) return const Beach(child: Loading('Loading the cup', [Pale.cards]));
        return SandList('organise ${room.id}', [
          if (room.you.code != null) CupCode(room),
          if (room.cup.status == 'open') AuctionTime(room),
          _helper(),
          _teams(context),
          _watch(context),
          if (room.you.can('cancel')) ...[const SizedBox(height: 28), _cancel(context)],
        ]);
      },
    ),
  );

  /// What a part is about, and below that what can be done.
  static List<Widget> card(String about, Widget? action) => [
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(about, style: sandText),
    ),
    if (action != null) Padding(padding: const EdgeInsets.only(top: 6, bottom: 4), child: action),
  ];

  Widget _helper() {
    final helper = room.cup.coOrganiser;
    Future<void> choose(String? name) => room.act('coOrganiser', 'PUT', 'co-organiser', {'username': name});
    return SandPart(
      'Co-organiser',
      aside: Text(helper?.name ?? 'Nobody'),
      card(
        'They can do everything you can, except choose the co-organiser. They do not need a team.',
        !room.you.can('coOrganiser')
            ? null
            : helper == null
            ? PersonField(room, 'Choose', choose)
            : Go('Remove ${helper.name}', () => choose(null), primary: false),
      ),
    );
  }

  Widget _teams(BuildContext context) {
    final teams = [...room.cup.teams.where((t) => !t.removed)];
    return SandPart('Teams and managers', [
      if (teams.isEmpty) SandLine(last: true, child: Text('Nobody has registered yet.', style: sandText)),
      for (final t in teams)
        SandRow(
          t.name,
          about: [t.runner, if (room.you.managed(t.id).handoverCode != null) 'hand-over link open'].join(', '),
          lead: Shirt(t.jersey, t.emblem, size: 45),
          onTap: () => openSheet<void>(context, _Manage(room, t.id)),
          last: t == teams.last,
        ),
    ]);
  }

  Widget _watch(BuildContext context) {
    final code = room.you.watchCode;
    return SandPart(
      'Watch link',
      card(
        'Anyone with it can follow the matches and see the results, without an account.',
        Abreast([
          FilledButton(
            style: second,
            onPressed: code == null ? null : () => shareLink(context, address(context, '/watch/$code'), 'Watch link copied.'),
            child: const Text('Share watch link', textAlign: TextAlign.center),
          ),
          Go('Make a new link', () async {
            final sure = await confirm(
              context,
              title: 'Make a new watch link?',
              body: 'The link you shared stops working. Send the new one to everyone who should watch.',
              yes: 'Make a new link',
            );
            if (sure) await room.act('resetWatchLink', 'POST', 'watch-link');
          }, primary: false),
        ]),
      ),
    );
  }

  Widget _cancel(BuildContext context) => Go(room.cup.number > 1 ? 'Cancel the season' : 'Cancel the cup', () async {
    final navigator = Navigator.of(context), frame = Frame.around(context), cup = room.cup;
    final region = cup.immortal ? regionOf(context, room.id) : null;
    final mode = room.cup.ownerOnly ? Contest.conquest : Contest.dominion;
    final later = cup.number > 1;
    final sure = await confirm(
      context,
      title: later ? 'Cancel season ${cup.number}?' : 'Cancel ${cup.name}?',
      body: later
          ? 'This season is over for everyone. The seasons before it stay. It cannot be undone.'
          : 'All teams, players and matches of this cup are over for everyone. It cannot be undone.',
      yes: later ? 'Cancel the season' : 'Cancel the cup',
      no: later ? 'Keep the season' : 'Keep the cup',
      danger: true,
    );
    if (!sure) return;
    await room.act('cancel', 'POST', 'cancel');
    if (cup.friendly && frame != null && frame.mounted) return frame.go(Place.friendly);
    if (!navigator.mounted) return;
    if (!cup.immortal) return navigator.popUntil((r) => r.isFirst);
    leaveContest(navigator, mode, region);
  }, danger: true);
}

/// When the auction starts by itself, for whoever may plan it.
class AuctionTime extends StatelessWidget {
  const AuctionTime(this.room, {super.key});
  final Room room;

  @override
  Widget build(BuildContext context) {
    final at = room.cup.auctionAt;
    Future<void> plan(DateTime? to) => room.act('planAuction', 'PUT', 'auction-time', {'at': to?.toUtc().toIso8601String()});
    return SandPart(
      'Auction time',
      aside: at == null ? null : Text(when(context, at)),
      OrganisePage.card(
        room.cup.recruitment == null
            ? 'With a planned time it starts by itself once every manager is ready and has agreed.'
            : 'Schedule a start time or start the auction when you are ready.',
        Abreast([
          Go(at == null ? 'Plan the auction' : 'Change the time', () async {
            final to = await pickWhen(context, at);
            if (to != null) await plan(to);
          }, primary: false),
          if (at != null) Go('No planned time', () => plan(null), primary: false),
        ]),
      ),
    );
  }
}

/// Somebody from the list of people, and what to do with them. The server gives the list to the organiser alone: anybody
/// else types the username.
class PersonField extends StatefulWidget {
  const PersonField(this.room, this.yes, this.action, {super.key, this.guests = false});
  final Room room;
  final String yes;
  final Future<void> Function(String name)? action;

  /// Only those who can be invited.
  final bool guests;

  @override
  State<PersonField> createState() => _PersonFieldState();
}

class _PersonFieldState extends State<PersonField> {
  final _typed = TextEditingController();
  List<Json>? _people;
  String _name = '';

  @override
  void initState() {
    super.initState();
    if (widget.room.api.held.last(_path) case final Json known) _people = (known['people'] as List).cast();
    _load();
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  String get _path => '/v1/cups/${widget.room.id}/people';

  Future<void> _load({bool again = false}) async {
    try {
      final Json answer = await widget.room.api.get(_path, again: again);
      if (mounted) setState(() => _people = (answer['people'] as List).cast());
    } on Exception catch (_) {}
  }

  Future<void> _go() async {
    await widget.action!(_people == null ? _typed.text.trim() : _name);
    if (!mounted) return;
    _typed.clear();
    setState(() => _name = '');
    await _load(again: true);
  }

  @override
  Widget build(BuildContext context) {
    final names = {
      '': 'Choose a person',
      for (final p in _people ?? const <Json>[])
        if (!widget.guests || p['mayInvite']) p['name'] as String: p['name'] as String,
    };
    if (_people != null && names.length == 1) {
      return Text('There is nobody to choose now.', style: small.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant));
    }
    final who = _people == null
        ? TextField(
            controller: _typed,
            autocorrect: false,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(hintText: 'Username'),
          )
        : Pick<String>(names.containsKey(_name) ? _name : '', names, (name) => setState(() => _name = name));
    final go = Go(widget.yes, widget.action == null || (_people == null ? _typed.text.trim() : _name).isEmpty ? null : _go, primary: false);
    return largeText(context)
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [who, go])
        : Row(
            spacing: 8,
            children: [
              Expanded(child: who),
              go,
            ],
          );
  }
}

/// What can be done about one team.
class _Manage extends StatefulWidget {
  const _Manage(this.room, this.id);
  final Room room;
  final int id;

  @override
  State<_Manage> createState() => _ManageState();
}

class _ManageState extends State<_Manage> {
  late final room = widget.room, id = widget.id;

  // Nothing tells the page that a manager left, so it asks while this is open.
  late final Timer _asking;

  @override
  void initState() {
    super.initState();
    _asking = Timer.periodic(const Duration(seconds: 10), (_) {
      final may = room.you.managed(id);
      if (may.codeOf('handOver') == 'manager_here' || may.codeOf('removeManager') == 'team_playing') room.ask().ignore();
    });
  }

  @override
  void dispose() {
    _asking.cancel();
    super.dispose();
  }

  static const _leaves = {
    'open': 'The place is free again.',
    'auction': 'Its players go back among the unsold, for the nominated rounds.',
    'trading': 'Its players are released and its open trade offers are cancelled.',
    'signing': 'Its players are released.',
    'league': 'It keeps its results and stays at the foot of the table, and every match it has not started is awarded to its opponent.',
    'playoffs': 'Every match it has not started is awarded to its opponent.',
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: room,
    builder: (context, _) {
      final team = room.cup.team(id), may = room.you.managed(id), code = may.handoverCode;
      if (team == null) return const SizedBox();
      final started = room.cup.status != 'open';
      Future<void> sure(String title, String body, String yes, String path) async {
        final navigator = Navigator.of(context);
        if (!await confirm(context, title: title, body: body, yes: yes, danger: true)) return;
        await room.act('team$id', 'DELETE', path);
        navigator.pop();
      }

      return Sheet(team.name, [
        if (code != null || may.can('handOver')) ...[
          const Text(
            'Whoever opens a hand-over link signed in takes over this team, with its players and money. It works once.',
            style: seaText,
          ),
          if (code == null)
            Go('Make a hand-over link', () => room.act('team$id', 'PUT', 'teams/$id/handover'), primary: false, inline: true)
          else ...[
            FilledButton(
              onPressed: () {
                shareLink(context, address(context, '/cups/${room.id}/takeover', code), 'Hand-over link copied.');
              },
              child: const Text('Share the link'),
            ),
            Go('Cancel the link', () => room.act('team$id', 'DELETE', 'teams/$id/handover'), primary: false, inline: true),
          ],
        ],
        if (!may.can('handOver'))
          if (may.why('handOver') case final why?) Text(why, style: seaText),
        if (may.can('handOver') && may.codeOf('removeManager') == 'team_playing') Text(may.why('removeManager')!, style: seaText),
        if (may.can('removeManager'))
          Go(
            started ? 'Hand to the computer' : 'Remove from the cup',
            () => sure(
              'Remove ${team.manager}?',
              started
                  ? 'The computer takes over ${team.name} with its players and money. You can give it to somebody again with a hand-over link.'
                  : '${team.name} leaves the cup, and the place is free again.',
              'Remove manager',
              'teams/$id/manager',
            ),
            primary: false,
            inline: true,
          ),
        if (may.can('removeTeam'))
          Go(
            'Remove team',
            () => sure(
              'Remove ${team.name}?',
              '${team.name} leaves${team.manager == null ? '' : ', and ${team.manager} with it'}. ${_leaves[room.cup.status] ?? ''} This cannot be undone.',
              'Remove team',
              'teams/$id',
            ),
            danger: true,
            inline: true,
          ),
      ]);
    },
  );
}

/// What a hand-over link opens: the team, and taking it.
class TakeOverPage extends StatelessWidget {
  const TakeOverPage(this.cup, this.code, {super.key});
  final int cup;
  final String code;

  @override
  Widget build(BuildContext context) => ScenePage(
    title: 'Take over a team',
    actions: const [],
    body: Fetch(
      '/v1/cups/$cup/takeover?${Uri(queryParameters: {'code': code}).query}',
      loading: const Loading('Loading the team', [Pale.list], scene: 200),
      around: (blank) => Beach(child: blank),
      (context, answer, _) {
        final Json team = answer['team'];
        return Footed(
          foot: Go('Take over the team', () async {
            await context.session.api.call('POST', '/v1/cups/$cup/takeover', body: {'code': code});
            if (context.mounted) {
              await Navigator.pushReplacement(context, MaterialPageRoute<void>(builder: (_) => CupPage(CupLink(cup))));
            }
          }),
          child: Coast(
            'takeover',
            refresh: null,
            scene: bay(
              200,
              Align(alignment: Alignment.bottomCenter, child: Shirt(team['jersey'], team['emblem'], size: 180)),
              sun: const Offset(70, 40),
            ),
            sand: [
              SandPart(team['name'], [SandRow(answer['cupName'], about: 'You take over the team with its players and money.', last: true)]),
            ],
          ),
        );
      },
    ),
  );
}
