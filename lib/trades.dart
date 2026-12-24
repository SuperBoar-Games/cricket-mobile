/// Trading after the auction: your offers and their answers, making one, and what was traded.
library;

import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'players.dart';
import 'room.dart';
import 'scene.dart';
import 'sections.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

int _price(Cup cup, String player) {
  for (final t in cup.teams) {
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
        if (large) make,
        if (offers.isEmpty) Text(you.why('offerTrade') ?? 'No open offers', style: sandText),
        for (final o in offers.reversed) _Offered(room, o),
      ],
      const SandHead('Completed trades'),
      DoneTrades(room),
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
        if (cup.trades.isEmpty) const Text('No trades yet', style: sandText),
        for (final t in cup.trades.reversed)
          _Swap(room, [
            for (final (id, players) in [(t.from, t.gave), (t.to, t.got)]) (cup.team(id), '${cup.team(id)?.name ?? ''} gave', players),
          ], prices: false),
      ],
    );
  }
}

/// A team, what it does, and the players.
typedef _Side = (Team?, String, List<String>);

/// The two sides of a trade beside each other.
class _Swap extends StatelessWidget {
  const _Swap(this.room, this.sides, {this.prices = true});
  final Room room;
  final List<_Side> sides;
  final bool prices;

  @override
  Widget build(BuildContext context) {
    final [left, right] = [for (final s in sides) _side(context, s)];
    return DecoratedBox(
      decoration: nameGround,
      child: Padding(
        padding: const EdgeInsets.all(12),
        // Large words would break in half a row.
        child: largeText(context)
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  left,
                  const Icon(Icons.swap_vert, size: 36, color: Shade.dark),
                  right,
                ],
              )
            : IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    Expanded(child: left),
                    const Icon(Icons.swap_horiz, color: Shade.dark),
                    Expanded(child: right),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _side(BuildContext context, _Side side) {
    final pool = context.session.players;
    final (team, title, ids) = side;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (team != null) Shirt(team.jersey, team.emblem, size: 52),
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 2),
              child: Text(title, style: big(18, color: Shade.dark)),
            ),
            for (final id in ids)
              if (pool[id] case final p?)
                SandLine(
                  onTap: () => showPlayer(context, p),
                  last: id == ids.last,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.name, style: bold.copyWith(fontSize: 16)),
                      Text(prices ? '${roleText(p)}, ${shortMoney(_price(room.cup, id))}' : roleText(p), style: sandText),
                    ],
                  ),
                ),
          ],
        ),
        if (prices) Text(shortMoney(ids.fold(0, (sum, id) => sum + _price(room.cup, id))), style: big(22, color: Shade.dark)),
      ],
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
    final other = room.cup.team(mine ? o.to : o.from), refusal = o.why('accept');
    Widget swap(Terms t) => _Swap(room, [(room.own, 'You give', mine ? t.from : t.to), (other, 'You get', mine ? t.to : t.from)]);
    final yours = o.can('accept') || o.can('reject');
    Future<void> answer(String a) => room.act('trade${o.id}', 'POST', 'trades/${o.id}/answer', {'version': o.version, 'answer': a});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(other?.name ?? '', style: bold.copyWith(fontSize: 17)),
              if (yours) const Sign('Your answer') else const Text('Waiting for them', style: sandText),
            ],
          ),
        ),
        swap(now),
        if (now.message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('“${now.message}”', style: sandText.copyWith(fontSize: 16, color: Shade.dark)),
          ),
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
              yes: 'Accept',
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
            [for (final t in o.terms.reversed.skip(1)) Padding(padding: const EdgeInsets.only(bottom: 12), child: swap(t))],
            name: 'terms ${o.id}',
            last: true,
          ),
      ],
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
      int sum(Set<String> ids) => ids.fold(0, (s, id) => s + _price(cup, id));
      return DefaultTabController(
        length: 2,
        child: ScenePage(
          title: widget.offer == null ? 'Make an offer' : 'New terms',
          about: widget.offer == null ? null : other?.name,
          body: other == null || own == null
              ? const OpenSky(child: Blank('There is no other manager to trade with.'))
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
                              _give.isEmpty ? 'You give' : 'You give ${_give.length}, ${shortMoney(sum(_give))}',
                              _take.isEmpty ? 'You get' : 'You get ${_take.length}, ${shortMoney(sum(_take))}',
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
    return ListView.builder(
      key: PageStorageKey(team.id),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      itemCount: team.squad.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) return const FigureHead('Squad', priced, after: 48);
        final bought = team.squad[i - 1], p = pool[bought.player];
        if (p == null) return const SizedBox();
        final on = picked.contains(p.id);
        void toggle() => setState(() => on ? picked.remove(p.id) : picked.add(p.id));
        return PlayerRow.price(p, bought.price, onTap: toggle, after: [Tick(on, toggle, label: p.name)]);
      },
    );
  }
}
