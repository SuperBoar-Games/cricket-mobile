/// Trading after the auction: your offers and their answers, making one, and what was traded.
library;

import 'package:material_ui/material_ui.dart';

import 'grades.dart';
import 'models.dart';
import 'players.dart';
import 'room.dart';
import 'scene.dart';
import 'sections.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

/// What [team] paid. Another squad can have the same player, and says it only when a trade took the player there.
int _price(Cup cup, Team? team, String player) {
  for (final t in [?team, ...cup.teams]) {
    for (final p in t.squad) {
      if (p.player == player) return p.price;
    }
  }
  return 0;
}

class TradesPage extends StatelessWidget {
  const TradesPage(this.room, {super.key});
  final Room room;

  @override
  Widget build(BuildContext context) {
    final cup = room.cup, you = room.you, own = room.own, ends = cup.tradingEndsAt;
    final offers = [
      for (final o in you.trades)
        if (o.status == 'open') o,
    ];
    final done = own?.doneBuying ?? false;
    final finished = cup.teams.where((t) => t.manager != null && t.doneBuying).length,
        managers = cup.teams.where((t) => t.manager != null).length;
    final large = largeText(context);
    final make = FilledButton.icon(
      onPressed: you.can('offerTrade') ? () => open<void>(context, OfferPage(room)) : null,
      icon: const Icon(Icons.add),
      label: const Text('Make an offer'),
    );
    return SandList('trades', refresh: room.ask, [
      const SandHead('Trading'),
      Text(
        [if (ends != null) 'Until ${whenMid(context, ends)}', '$finished of $managers managers have finished'].join('\n'),
        style: sandText,
      ),
      if (own != null) ...[
        const SizedBox(height: 12),
        Go(
          done ? 'Trade again' : 'I have finished trading',
          you.can('finishTrading') ? () => room.act('finishTrading', 'PUT', 'team/finish-trading', {'done': !done}) : null,
          primary: false,
        ),
        SandHead('Your offers', aside: large ? null : make),
        if (large) ...[make, const SizedBox(height: 8)],
        if (offers.isEmpty) SandCard([Text(you.why('offerTrade') ?? 'No open offers', style: sandText)]),
        for (final o in offers.reversed) _Offered(room, o),
      ],
      const SandHead('Completed trades'),
      DoneTrades(room),
      SquadGrades(room),
    ]);
  }
}

/// The trades that were made, for everyone.
class DoneTrades extends StatelessWidget {
  const DoneTrades(this.room, {super.key});
  final Room room;

  @override
  Widget build(BuildContext context) {
    final cup = room.cup;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (cup.trades.isEmpty) SandCard([Text('No trades yet', style: sandText)]),
        for (final t in cup.trades.reversed)
          SandCard([
            const SizedBox(height: 2),
            _Exchange(room, [
              for (final (team, players) in [(cup.team(t.from), t.gave), (cup.team(t.to), t.got)])
                (team, '${team?.name ?? ''} gave', team?.manager ?? '', players),
            ]),
            const SizedBox(height: 2),
          ]),
      ],
    );
  }
}

/// A team, what it does, who that is, and the players.
typedef _Side = (Team?, String, String, List<String>);

/// What each team hands over, in a panel of its own with its shirt above, and the sign of the swap on the seam between them.
class _Exchange extends StatelessWidget {
  const _Exchange(this.room, this.sides);
  final Room room;
  final List<_Side> sides;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, side) in sides.indexed)
        if (i == 0)
          _panel(context, side)
        else
          // Above both panels, so the second one does not cover it.
          Stack(
            alignment: Alignment.topCenter,
            clipBehavior: Clip.none,
            children: [
              Padding(padding: const EdgeInsets.only(top: 10), child: _panel(context, side)),
              Positioned(
                top: -11,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: Shade.box, shape: BoxShape.circle),
                  child: const SizedBox.square(dimension: 32, child: Icon(Icons.swap_vert, size: 20, color: Shade.cream)),
                ),
              ),
            ],
          ),
    ],
  );

  Widget _panel(BuildContext context, _Side side) {
    final pool = context.session.players;
    final (team, title, about, ids) = side;
    return DecoratedBox(
      decoration: BoxDecoration(color: Shade.field, borderRadius: const BorderRadius.all(Radius.circular(14))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              spacing: 10,
              children: [
                if (team != null) Shirt(team.jersey, team.emblem, size: 46, computer: team.computer),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: big(17, color: Shade.ink)),
                      if (about.isNotEmpty) Text(about, style: sandText),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (final id in ids)
              if (pool[id] case final p?)
                LastRow(ids.length == 1, child: PlayerRow.price(p, _price(room.cup, team, id), onTap: () => showPlayer(context, p))),
            if (ids.length > 1)
              FigureRow('Together', priced, [shortMoney(ids.fold(0, (sum, id) => sum + _price(room.cup, team, id)))], last: true),
          ],
        ),
      ),
    );
  }
}

class _Offered extends StatelessWidget {
  const _Offered(this.room, this.offer);
  final Room room;
  final Offer offer;

  @override
  Widget build(BuildContext context) {
    final o = offer, mine = o.from == room.you.team, now = o.terms.last;
    final other = room.cup.team(mine ? o.to : o.from), refusal = o.why('accept'), who = other?.manager ?? '';
    Widget swap(Terms t) => _Exchange(room, [
      (room.own, 'You give', room.own?.name ?? '', mine ? t.from : t.to),
      (other, 'You get', other?.name ?? '', mine ? t.to : t.from),
    ]);
    final yours = o.can('accept') || o.can('reject');
    Future<void> answer(String a) => room.act('trade${o.id}', 'POST', 'trades/${o.id}/answer', {'version': o.version, 'answer': a});
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SandCard([
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 4,
          children: [
            Text(yours ? 'Offer from $who' : 'Your offer to $who', style: big(18, color: Shade.ink)),
            yours ? const Sign('Your answer', gold: true) : Text('Waiting for the answer', style: sandText),
          ],
        ),
        if (now.message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('“${now.message}”', style: sandText.copyWith(fontSize: 16)),
          ),
        const SizedBox(height: 10),
        swap(now),
        if (yours && !o.can('accept') && refusal != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(refusal, style: sandText),
          ),
        const SizedBox(height: 12),
        if (o.can('accept')) ...[
          Go('Accept', () async {
            final sure = await confirm(
              context,
              title: 'Accept this trade?',
              body: 'You and ${other?.name} exchange these players now. It cannot be undone.',
              yes: 'Accept trade',
            );
            if (sure) await answer('accept');
          }),
          const SizedBox(height: 8),
        ],
        Abreast([
          FilledButton(
            style: secondOnSand,
            onPressed: o.can('counter') ? () => open<void>(context, OfferPage(room, offer: o)) : null,
            child: Text(yours ? 'Counteroffer' : 'Change offer', textAlign: TextAlign.center),
          ),
          Go(yours ? 'Reject' : 'Withdraw', () => answer(yours ? 'reject' : 'withdraw'), primary: false),
        ]),
        if (o.terms.length > 1)
          SandMore(
            'Earlier terms (${o.terms.length - 1})',
            [for (final t in o.terms.reversed.skip(1)) swap(t)],
            name: 'terms ${o.id}',
            last: true,
          )
        else
          const SizedBox(height: 4),
      ]),
    );
  }
}

/// A new offer, or new terms for one.
class OfferPage extends StatefulWidget {
  const OfferPage(this.room, {super.key, this.offer});
  final Room room;
  final Offer? offer;

  @override
  State<OfferPage> createState() => _OfferPageState();
}

class _OfferPageState extends State<OfferPage> {
  final _message = TextEditingController();
  final _give = <String>{}, _take = <String>{};
  int? _team;

  @override
  void initState() {
    super.initState();
    final o = widget.offer;
    if (o == null) {
      _team = _others.firstOrNull?.id;
      return;
    }
    final mine = o.from == widget.room.you.team, last = o.terms.last;
    _team = mine ? o.to : o.from;
    _give.addAll(mine ? last.from : last.to);
    _take.addAll(mine ? last.to : last.from);
  }

  List<Team> get _others => [
    for (final t in widget.room.cup.teams)
      if (t.manager != null && !t.removed && t.id != widget.room.you.team) t,
  ];

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final o = widget.offer;
    final terms = {
      'give': [..._give],
      'take': [..._take],
      'message': _message.text.trim(),
    };
    await (o == null
        ? widget.room.act('offerTrade', 'POST', 'trades', {'team': _team, ...terms})
        : widget.room.act('trade${o.id}', 'POST', 'trades/${o.id}/counter', {'version': o.version, ...terms}));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.room,
    builder: (context, _) {
      final cup = widget.room.cup, other = cup.team(_team), own = widget.room.own;
      int sum(Team? team, Set<String> ids) => ids.fold(0, (s, id) => s + _price(cup, team, id));
      return DefaultTabController(
        length: 2,
        child: ScenePage(
          title: widget.offer == null ? 'Make an offer' : 'New terms for ${other?.name}',
          body: other == null || own == null
              ? const SandList('nobody', [Nothing('There is no other manager to trade with', 'Computer teams do not trade.')])
              : Beach(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 8,
                          children: [
                            if (widget.offer == null)
                              Pick<int?>(
                                _team,
                                {for (final t in _others) t.id: t.name},
                                (t) => setState(() {
                                  _team = t;
                                  _take.clear();
                                }),
                              ),
                            NameBar([
                              _give.isEmpty ? 'You give' : 'You give ${_give.length}, ${shortMoney(sum(own, _give))}',
                              _take.isEmpty ? 'You get' : 'You get ${_take.length}, ${shortMoney(sum(other, _take))}',
                            ], ground: nameGround),
                          ],
                        ),
                      ),
                      Expanded(child: TabBarView(children: [_list(own, _give), _list(other, _take)])),
                    ],
                  ),
                ),
          bar: Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
            child: Night(
              floats: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  TextField(
                    controller: _message,
                    maxLength: 200,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(hintText: 'Message', counterText: ''),
                  ),
                  Go(widget.offer == null ? 'Send offer' : 'Send new terms', _give.isEmpty || _take.isEmpty ? null : _send),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _list(Team team, Set<String> picked) {
    final pool = context.session.players;
    final squad = [
      for (final bought in team.squad)
        if (pool[bought.player] case final p?) (p, bought.price),
    ];
    return PinnedLists(key: PageStorageKey(team.id), [
      (
        const FigureHead('', priced, after: 48, above: 4),
        squad.length,
        (i) {
          final (p, price) = squad[i];
          final on = picked.contains(p.id);
          void toggle() => setState(() => on ? picked.remove(p.id) : picked.add(p.id));
          return PlayerRow.price(
            p,
            price,
            onTap: toggle,
            after: [Tick(on, toggle, label: p.name)],
          );
        },
      ),
    ]);
  }
}
