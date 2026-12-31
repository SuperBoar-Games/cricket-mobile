/// How the squads of a regional contest are found: the choice between an auction and a draft, the draft itself with its pool and
/// the shortlist for when the time is up, and what the manager can decide in such an auction.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'compare.dart';
import 'countdown.dart';
import 'cup.dart' show Choice;
import 'frame.dart';
import 'immortal.dart' show leaveContest;
import 'models.dart';
import 'motion.dart';
import 'organise.dart' show AuctionTime;
import 'players.dart';
import 'room.dart';
import 'scene.dart';
import 'sections.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

/// Five players in peace, then fifteen by turns.
const _foundation = 5, _rounds = 15, _squad = _foundation + _rounds;

/// The first page of such a cup, until its squads are there.
class RecruitmentPage extends StatefulWidget {
  const RecruitmentPage(this.room, {super.key, this.about});
  final Room room;

  /// The row that leads to what the cup is part of.
  final Widget? about;

  @override
  State<RecruitmentPage> createState() => _RecruitmentPageState();
}

class _RecruitmentPageState extends State<RecruitmentPage> {
  late String _method = widget.room.cup.recruitment!.selected ?? 'auction';

  Future<void> _draft() async {
    final sure = await confirm(
      context,
      title: 'Start the Foundation Draft?',
      body: 'You will select five players before the timed snake rounds. This campaign will use the draft.',
      yes: 'Start Foundation Draft',
      no: 'Keep scouting',
    );
    if (sure) await widget.room.act('draft', 'POST', 'draft');
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room, cup = room.cup, you = room.you, state = cup.recruitment!;
    final others = [...cup.teams.where((t) => t.computer)];
    return SandList('recruitment ${room.id}', refresh: room.ask, [
      if (state.draft)
        ..._drafting(context, room)
      else ...[
        SandPart('Recruit your squad', [
          if (state.selected == null) ...[
            const SizedBox(height: 4),
            Segments(
              const ['Auction', 'Player Draft'],
              {_method == 'auction' ? 0 : 1},
              (i) => setState(() => _method = i == 0 ? 'auction' : 'draft'),
            ),
            const SizedBox(height: 10),
          ],
          if (_method == 'auction')
            Text(
              'Build an 18–25 player squad with ₹100 crore. ${cup.onDemand ? 'Start whenever you are ready.' : 'Start now or schedule a time.'}',
              style: sandText,
            )
          else ...[
            const Text('Choose five foundation players, then complete a 20-player squad in 15 snake rounds.', style: sandText),
            if (you.organiser) ...[const SizedBox(height: 12), Go('Start Foundation Draft', _draft)],
          ],
          const SizedBox(height: 4),
        ]),
        if (_method == 'auction' && you.organiser) ...[if (!cup.onDemand) AuctionTime(room), StartAuction(room, first: 2)],
      ],
      _Ways(room, widget.about),
      if (!state.draft && others.isNotEmpty)
        SandPart('Opponents', [
          for (final t in others)
            SandMore(t.name, name: 'kept ${t.id}', about: t.runner, lead: Shirt(t.jersey, t.emblem, size: 45), last: t == others.last, [
              const Text('Retained players', style: bold),
              if (t.squad.isEmpty) const Text('None', style: sandText),
              for (final s in t.squad)
                if (context.session.players[s.player] case final p?)
                  SandRow(p.name, about: roleText(p), last: s == t.squad.last, onTap: () => showPlayer(context, p)),
            ]),
        ]),
    ]);
  }
}

/// The pool, the shortlist and what the cup is.
class _Ways extends StatelessWidget {
  const _Ways(this.room, this.about);
  final Room room;
  final Widget? about;

  @override
  Widget build(BuildContext context) {
    final list = _listOf(room);
    return SandPart('More', [
      SandRow(
        'Available players',
        about: 'By role, rating and form',
        lead: const Icon(Icons.groups_outlined),
        onTap: () => open<void>(context, DraftPool(room)).ignore(),
        last: !_drafts(room) && about == null && !room.you.can('cancel'),
      ),
      if (_drafts(room))
        SandRow(
          'Auto-pick shortlist',
          about: list.isEmpty ? 'Nobody yet' : count(list.length, 'player'),
          lead: const Icon(Icons.format_list_numbered),
          onTap: () => open<void>(context, _ShortlistPage(room)).ignore(),
          last: about == null && !room.you.can('cancel'),
        ),
      ?about,
      if (room.you.can('cancel')) ...[const SizedBox(height: 10), CancelContest(room), const SizedBox(height: 6)],
    ]);
  }
}

// ---------- The draft ----------

/// Whether this person picks in this draft at all.
bool _drafts(Room room) {
  final d = room.cup.recruitment;
  return d != null && d.draft && (d.shared ? room.you.team != null : room.you.organiser);
}

List<String> _listOf(Room room) => room.you.draftShortlist ?? room.cup.recruitment!.shortlist;

/// Whose turn it is. In a draft of one manager that follows from the picks so far: five of their own, then to and fro.
({int? team, bool foundation, int round, List<int> order}) _turn(Recruitment d) {
  final made = d.picks.length, order = d.order;
  if (d.shared) return (team: d.nextTeam, foundation: false, round: 0, order: order);
  if (made < _foundation || order.isEmpty) return (team: d.challenger, foundation: true, round: 0, order: order);
  final round = (made - _foundation) ~/ order.length, now = round.isOdd ? [...order.reversed] : order;
  return (team: now[(made - _foundation) % order.length], foundation: false, round: round, order: now);
}

List<Widget> _drafting(BuildContext context, Room room) {
  final cup = room.cup, d = cup.recruitment!, own = room.own, turn = _turn(d), mine = turn.team != null && turn.team == own?.id;
  final squad = [for (final s in own?.squad ?? const <Purchase>[]) ?context.session.players[s.player]];
  return [
    const SizedBox(height: 12),
    Night(
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  d.shared
                      ? 'Shared snake draft'
                      : turn.foundation
                      ? 'Foundation Draft'
                      : 'Snake draft · Round ${min(turn.round + 1, _rounds)} of $_rounds',
                  style: big(21, color: Shade.cream),
                ),
                Text(
                  turn.foundation
                      ? 'Foundation pick ${d.picks.length + 1} of $_foundation. Take your time.'
                      : mine
                      ? 'Your pick'
                      : cup.team(turn.team)?.name ?? 'Picking',
                  style: seaText,
                ),
              ],
            ),
          ),
          if (d.deadline case final end?) Countdown(link: room.link, end: end, whole: 30000, size: 56),
        ],
      ),
    ),
    if (mine && _drafts(room)) ...[
      const SizedBox(height: 12),
      Give(FilledButton(onPressed: () => open<void>(context, DraftPool(room)).ignore(), child: const Text('Pick a player'))),
    ],
    if (!turn.foundation && turn.order.isNotEmpty) ...[
      const SizedBox(height: 14),
      SandCard([
        SandMore('Pick order', last: true, [
          for (final id in turn.order)
            if (cup.team(id) case final t?)
              SandRow(
                t.name,
                own: t.id == own?.id,
                lead: Shirt(t.jersey, t.emblem, size: 36),
                end: id == turn.team ? const Text('Picking') : null,
                last: id == turn.order.last,
              ),
        ]),
      ]),
    ],
    if (own != null)
      SandPart('Your squad', aside: Text('${squad.length} of $_squad'), [
        Text('${count(max(0, _squad - squad.length), 'pick')} left', style: sandText),
        const SizedBox(height: 8),
        RoleCounts(squad),
        if (squad.isNotEmpty)
          SandMore('Players', last: true, [
            for (final p in squad) SandRow(p.name, about: roleText(p), last: p == squad.last, onTap: () => showPlayer(context, p)),
          ]),
      ]),
    DraftPicks(cup),
  ];
}

/// Who was picked, the latest first.
class DraftPicks extends StatelessWidget {
  const DraftPicks(this.cup, {super.key});
  final Cup cup;

  @override
  Widget build(BuildContext context) {
    final picks = cup.recruitment?.picks ?? const [], pool = context.session.players;
    return SandPart('Draft picks', [
      if (picks.isEmpty) const Text('No picks yet.', style: sandText),
      for (final (i, p) in picks.indexed.toList().reversed)
        SandRow(
          pool[p.player]?.name ?? 'Unknown player',
          about: cup.team(p.team)?.name,
          lead: switch (cup.team(p.team)) {
            null => null,
            final t => Shirt(t.jersey, t.emblem, size: 36),
          },
          end: Text('${i + 1}', style: big(18)),
          last: i == 0,
          arrow: false,
          onTap: switch (pool[p.player]) {
            null => null,
            final player => () => showPlayer(context, player),
          },
        ),
    ]);
  }
}

/// Everybody who can still be picked or bought, to compare, to put on the shortlist and to pick.
class DraftPool extends StatefulWidget {
  const DraftPool(this.room, {super.key});
  final Room room;

  @override
  State<DraftPool> createState() => _DraftPoolState();
}

class _DraftPoolState extends State<DraftPool> {
  static const _most = 30;
  final _finder = Finder('Overall', also: const ['Overall', 'Age', 'Experience']);

  Future<void> _pick(Player p) async {
    final room = widget.room, pick = room.cup.recruitment!.picks.length;
    final sure = await confirm(
      context,
      title: 'Select ${p.name}?',
      body: 'A confirmed pick cannot be undone.',
      yes: 'Confirm pick',
      no: 'Keep scouting',
    );
    if (sure && mounted) await attempt(context, () => room.act('pick', 'POST', 'draft/picks', {'player': p.id, 'pick': pick}));
  }

  @override
  Widget build(BuildContext context) => ScenePage(
    title: 'Available players',
    body: Beach(
      child: ListenableBuilder(
        listenable: widget.room,
        builder: (context, _) {
          final room = widget.room;
          if (!room.loaded) return const Loading('Loading players…', [Pale.list]);
          final cup = room.cup, gone = {for (final t in cup.teams) ...t.squad.map((s) => s.player)};
          final drafts = _drafts(room), list = drafts ? _listOf(room) : const <String>[];
          final picking = drafts && cup.status == 'open' && _turn(cup.recruitment!).team == room.own?.id;
          final players = [
            for (final p in context.session.poolOf(cup))
              if (!gone.contains(p.id) && _finder.fits(p)) p,
          ]..sort(_finder.order);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FinderBar(_finder, () => setState(() {})),
              Expanded(
                child: players.isEmpty
                    ? EmptyList(
                        const Nothing('No players match your search.', null),
                        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
                      )
                    : PinnedLists(bottom: 24 + MediaQuery.paddingOf(context).bottom, [
                        for (final (name, group) in groupsOf(players, Player.kinds, (p) => p.kind))
                          if (figuresFor(group.map((p) => p.kind), _finder.by).where((n) => n != 'Price').take(drafts ? 2 : 3).toList()
                              case final names)
                            (
                              FigureHead(
                                name,
                                columnsOf(names),
                                count: group.length,
                                after: drafts ? (picking ? 96 : 48) : 0,
                                size: 20,
                                above: 12,
                              ),
                              group.length,
                              (i) => _row(group[i], names, drafts, picking, list),
                            ),
                      ]),
              ),
            ],
          );
        },
      ),
    ),
  );

  Widget _row(Player p, List<String> names, bool drafts, bool picking, List<String> list) {
    final room = widget.room, on = list.contains(p.id), busy = room.busy;
    return PlayerRow(
      p,
      columns: columnsOf(names),
      cells: [for (final n in names) measured(n, p)],
      main: names.indexOf(_finder.by),
      after: [
        if (drafts)
          IconButton(
            tooltip: on ? 'Remove ${p.name}' : 'Shortlist ${p.name}',
            icon: Icon(on ? Icons.bookmark : Icons.bookmark_outline, color: Shade.dark),
            onPressed: busy.contains('shortlist') || !on && list.length >= _most
                ? null
                : () => _save(context, room, on ? [...list.where((id) => id != p.id)] : [...list, p.id]),
          ),
        if (picking)
          IconButton(
            tooltip: 'Pick ${p.name}',
            icon: const Icon(Icons.add_circle, color: Shade.dark),
            onPressed: busy.contains('pick') ? null : () => _pick(p),
          ),
      ],
    );
  }
}

void _save(BuildContext context, Room room, List<String> players) =>
    attempt(context, () => room.act('shortlist', 'PUT', 'draft/shortlist', {'players': players})).ignore();

/// Whom the draft takes when the time is up.
class _ShortlistPage extends StatelessWidget {
  const _ShortlistPage(this.room);
  final Room room;

  @override
  Widget build(BuildContext context) => ScenePage(
    title: 'Auto-pick shortlist',
    body: ListenableBuilder(
      listenable: room,
      builder: (context, _) {
        final list = room.loaded && room.cup.recruitment != null ? _listOf(room) : const <String>[], pool = context.session.players;
        void change(List<String> next) => _save(context, room, next);
        return SandList('shortlist ${room.id}', [
          const SizedBox(height: 8),
          const Text('On a timeout, the draft tries these players in order.', style: sandText),
          const SizedBox(height: 10),
          if (list.isEmpty)
            const Nothing('Nobody yet', 'Put players on it from the list of those available.')
          else
            SandCard([
              for (final (i, id) in list.indexed)
                SandRow(
                  pool[id]?.name ?? 'Unknown player',
                  about: switch (pool[id]) {
                    null => null,
                    final p => roleText(p),
                  },
                  lead: Text('${i + 1}', style: big(20)),
                  last: i == list.length - 1,
                  end: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (i > 0)
                        IconButton(
                          tooltip: 'Move up',
                          icon: const Icon(Icons.arrow_upward, color: Shade.dark),
                          onPressed: room.busy.contains('shortlist')
                              ? null
                              : () => change([...list.take(i - 1), id, list[i - 1], ...list.skip(i + 1)]),
                        ),
                      IconButton(
                        tooltip: 'Remove',
                        icon: const Icon(Icons.close, color: Shade.dark),
                        onPressed: room.busy.contains('shortlist') ? null : () => change([...list.where((other) => other != id)]),
                      ),
                    ],
                  ),
                ),
            ]),
        ]);
      },
    ),
  );
}

// ---------- The auction ----------

/// The break after each set of an auction that waits for its owner alone.
class BreakPick extends StatelessWidget {
  const BreakPick(this.minutes, this.pick, {super.key});
  final int minutes;
  final void Function(int minutes) pick;

  static const _most = 30;

  @override
  Widget build(BuildContext context) => Pick(
    minutes.clamp(0, _most),
    {
      for (var n = 0; n <= _most; n++)
        n: n == 0
            ? 'No break'
            : n == 1
            ? '1 minute'
            : '$n minutes',
    },
    pick,
    label: 'Break between sets',
  );
}

/// What starts the auction of a cup, with the break after each set. [first] is the break it begins with.
class StartAuction extends StatefulWidget {
  const StartAuction(this.room, {super.key, this.first = 1});
  final Room room;
  final int first;

  @override
  State<StartAuction> createState() => _StartAuctionState();
}

class _StartAuctionState extends State<StartAuction> {
  late int _break = widget.first;

  Future<void> _start([bool automatic = false]) =>
      widget.room.act('startAuction', 'POST', 'auction', {'breakMinutes': _break, if (automatic) 'automatic': true});

  Future<void> _complete() async {
    final sure = await confirm(
      context,
      title: 'Complete auction?',
      body:
          'Play all lots immediately. Your buyer aims for a balanced squad around the regional average and follows the same budget and '
          'squad rules.',
      yes: 'Complete auction',
    );
    if (sure) await _start(true);
  }

  @override
  Widget build(BuildContext context) {
    final you = widget.room.you, may = you.can('startAuction');
    void pick(int n) => setState(() => _break = n);
    return SandPart('Start the auction', [
      if (you.why('startAuction') case final why? when why.isNotEmpty) ...[Text(why, style: sandText), const SizedBox(height: 10)],
      if (widget.room.cup.onDemand)
        BreakPick(_break, pick)
      else ...[
        const Text('Minutes of break after each set', style: sandText),
        const SizedBox(height: 6),
        Choice(const [1, 2, 3, 5, 10], _break, pick),
      ],
      const SizedBox(height: 14),
      Go('Start auction', may ? _start : null),
      if (widget.room.cup.onDemand) ...[const SizedBox(height: 8), Go('Complete auction', may ? _complete : null, primary: false)],
      const SizedBox(height: 4),
    ]);
  }
}

/// What a manager decides in the auction of a regional contest besides the bids. Nothing where the server allows none of it.
class ContestControls extends StatelessWidget {
  const ContestControls(this.room, {super.key, this.inline = false});
  final Room room;

  /// In a sheet, as in [Go].
  final bool inline;

  static bool any(Room room) =>
      room.cup.friendly && (room.you.can('autoRecruit') || _offersCompletion(room)) ||
      room.cup.immortal &&
          (room.you.can('autoRecruit') || room.you.can('completeConquest') || room.cup.ownerOnly && room.you.can('cancel'));

  static bool _offersCompletion(Room room) =>
      room.you.can('completeFriendly') || room.you.organiser && room.you.codeOf('completeFriendly') == 'auto_recruit_required';

  Future<void> _complete(BuildContext context) async {
    final sure = await confirm(
      context,
      title: 'Complete this auction?',
      body: room.cup.friendly
          ? 'Play the remaining lots now with the automatic buyers. Current purchases stand, then trading opens.'
          : 'Keep your purchases and play the remaining lots immediately. Your buyer aims for a balanced squad around the regional '
                'average, within your remaining purse.',
      yes: 'Complete auction',
      no: 'Keep bidding',
    );
    if (sure) {
      final action = room.cup.friendly ? 'completeFriendly' : 'completeConquest';
      await room.act('endAuction', 'POST', 'auction/end', {action: true});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!any(room)) return const SizedBox();
    final you = room.you,
        friendly = room.cup.friendly,
        auto = you.can('autoRecruit'),
        complete = friendly ? you.can('completeFriendly') : you.can('completeConquest'),
        on = you.autoRecruit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (auto)
          Go(
            on ? 'Turn off auto auction' : 'Enable auto auction',
            () => room.act('autoRecruit', 'PUT', 'auction/auto-recruit', {'enabled': !on}),
            primary: false,
            inline: inline,
          ),
        if (auto && (!complete || friendly))
          Text(
            friendly
                ? 'Your buyer bids for a balanced squad within your remaining budget.'
                : 'Your buyer bids live for a balanced squad around the regional average.',
            style: sandText.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        if (complete || friendly && _offersCompletion(room))
          Go('Complete auction', complete ? () => _complete(context) : null, primary: false, inline: inline),
        if (friendly && !complete && _offersCompletion(room))
          if (you.why('completeFriendly') case final reason?) Text(reason, style: sandText),
        if (room.cup.immortal && room.cup.ownerOnly && you.can('cancel')) CancelContest(room, inline: inline),
      ],
    );
  }
}

/// Ends a contest for good and leads back to its region.
class CancelContest extends StatelessWidget {
  const CancelContest(this.room, {super.key, this.inline = false});
  final Room room;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final cup = room.cup, bids = cup.auction != null;
    return Go(
      bids
          ? 'Cancel auction'
          : cup.ownerOnly
          ? 'Cancel the campaign'
          : 'Cancel the cup',
      () async {
        final navigator = Navigator.of(context), region = regionOf(context, cup.id);
        final sure = await confirm(
          context,
          title: bids ? 'Cancel this Conquest auction?' : 'Cancel ${cup.name}?',
          body: bids
              ? 'This ends the current campaign and its auction purchases. You can start a fresh attempt from the region page.'
              : 'All teams, players and matches of this cup are over for everyone. It cannot be undone.',
          yes: bids ? 'Cancel auction' : 'Cancel the cup',
          no: bids ? 'Keep bidding' : 'Keep the cup',
          danger: true,
        );
        if (!sure) return;
        final mode = cup.ownerOnly ? Contest.conquest : Contest.dominion;
        await room.act('cancel', 'POST', 'cancel');
        leaveContest(navigator, mode, region);
      },
      danger: true,
      inline: inline,
    );
  }
}

/// The region a contest of this person is played for, or null for the last tournament and where it is not known.
String? regionOf(BuildContext context, int cup) =>
    (Frame.around(context)?.mine.career ?? (context.session.api.held.last('/v1/gullyverse') as Json?) as Career?)?.tournaments
        .where((t) => t.cup == cup)
        .firstOrNull
        ?.region;
