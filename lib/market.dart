/// The players of a franchise in Glory: those it has, and those it can buy during the season.
library;

import 'package:material_ui/material_ui.dart';

import 'cup.dart';
import 'game.dart' show lastName;
import 'models.dart';
import 'motion.dart';
import 'players.dart';
import 'scene.dart';
import 'theme.dart';
import 'verse.dart';
import 'widgets.dart';

/// Who is on sale, with the way to bid.
class Market extends StatefulWidget {
  const Market(this.finances, this.verse, {super.key, this.club, this.refresh});
  final GloryClub? club;
  final Future<void> Function()? refresh;
  final Finances finances;
  final Verse verse;

  @override
  State<Market> createState() => _MarketState();
}

class _MarketState extends State<Market> {
  static const _pageSize = 16;
  String _role = '';
  String _search = '';
  String _view = '';
  String _sort = '';
  int _page = 0;
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _filter(VoidCallback change) => setState(() {
    change();
    _page = 0;
  });

  @override
  Widget build(BuildContext context) {
    final Market(:finances, :verse, :club, :refresh) = widget;
    final lots = finances.market, free = club?.available ?? finances.free;
    final roles = <String>{for (final lot in lots) roleText(lot.player)};
    final currentRole = roles.contains(_role) ? _role : '';
    final watchlistAvailable = lots.any((lot) => lot.watching != null);
    final search = _search.trim().toLowerCase();
    final shown =
        lots.where((lot) {
          return (currentRole.isEmpty || roleText(lot.player) == currentRole) &&
              lot.player.name.toLowerCase().contains(search) &&
              (_view != 'watch' || lot.watching == true) &&
              (_view != 'leading' || lot.leading);
        }).toList()..sort((a, b) {
          final closing = a.closes.compareTo(b.closes);
          final name = a.player.name.toLowerCase().compareTo(b.player.name.toLowerCase());
          final preferred = switch (_sort) {
            'price' => a.next.compareTo(b.next),
            'name' => name,
            _ => closing,
          };
          if (preferred != 0) return preferred;
          if (closing != 0) return closing;
          return name != 0 ? name : a.player.id.compareTo(b.player.id);
        });
    final lastPage = shown.isEmpty ? 0 : (shown.length - 1) ~/ _pageSize;
    final currentPage = _page.clamp(0, lastPage);
    final first = currentPage * _pageSize;
    final page = shown.skip(first).take(_pageSize).toList();
    return SandPart('Recruitment market', aside: Text('${shortMoney(free)} available'), [
      if (finances.reserved > 0) Text('${shortMoney(finances.reserved)} reserved in active bids', style: sandText),
      if (club?.played == false) Text('Complete your first Glory match to unlock bidding.', style: sandText),
      if (lots.isEmpty && club?.played != false) Text('No players are listed right now.', style: sandText),
      if (refresh != null) Go('Refresh market', refresh, primary: false),
      if (lots.isNotEmpty) ...[
        Text(count(lots.length, 'active listing'), style: sandText),
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'Find a player', prefixIcon: Icon(Icons.search)),
          onChanged: (value) => _filter(() => _search = value),
        ),
        LayoutBuilder(
          builder: (context, bounds) {
            final fields = [
              Named(
                'Player role',
                Pick(currentRole, {'': 'All roles', for (final role in roles) role: role}, (role) => _filter(() => _role = role)),
              ),
              Named(
                'Listings',
                Pick(_view, {
                  '': 'All listings',
                  if (watchlistAvailable || _view == 'watch') 'watch': 'Watchlist only',
                  'leading': 'Bids I lead',
                }, (view) => _filter(() => _view = view)),
              ),
              Named(
                'Sort by',
                Pick(_sort, {
                  '': 'Closing soonest',
                  'price': 'Lowest next bid',
                  'name': 'Player name',
                }, (sort) => _filter(() => _sort = sort)),
              ),
            ];
            return Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                for (final field in fields)
                  SizedBox(width: bounds.maxWidth >= 660 ? (bounds.maxWidth - 20) / 3 : bounds.maxWidth, child: field),
              ],
            );
          },
        ),
        if (shown.isEmpty) ...[
          Text('No players match these filters.', style: sandText),
          Go(
            'Clear filters',
            () async => setState(() {
              _role = '';
              _view = '';
              _name.clear();
              _search = '';
              _page = 0;
            }),
            primary: false,
          ),
        ],
      ],
      if (page.isNotEmpty) Text('Showing ${first + 1}–${first + page.length} of ${shown.length}', style: sandText),
      for (final lot in page)
        if (lot.player case final p) ...[
          SandRow(
            p.name,
            about: '${roleText(p)}, ${count(p.age, 'year')}\nCloses ${whenMid(context, lot.closes)}',
            lead: RoleDisc(p.kind, size: 36),
            end: Text(shortMoney(lot.price), style: big(20)),
            arrow: false,
            last: true,
            onTap: () => showPlayer(context, p),
          ),
          Go(
            lot.leading ? 'Highest bidder' : 'Bid ${shortMoney(lot.next)}',
            lot.leading || free < lot.next || club?.played == false
                ? null
                : () => verse.act('POST', 'market/bid', {'player': p.id, 'price': lot.next}),
            primary: false,
          ),
          if (lot.closingSoon) Text('Closes soon.', style: sandText),
          if (lot.watching case final watching?)
            Go(
              watching ? 'Remove from watchlist' : 'Add to watchlist',
              () => verse.act('PUT', 'club', {'action': watching ? 'unwatch' : 'watch', 'value': p.id}),
              primary: false,
            ),
          if (lot.wage case final wage?) Text('${shortMoney(wage)} per season at the next bid price', style: sandText),
          if (club?.played == true && lot.maximum != null)
            SandMore(lot.maximum! > 0 ? 'Edit private bid limit' : 'Set a private bid limit', [
              if (lot.maximum! > 0) Text('Current limit ${shortMoney(lot.maximum!)}', style: sandText),
              Go('Set maximum bid', () async {
                await open<void>(
                  context,
                  Fill(
                    'Private bid limit for ${p.name}',
                    [line('maximum', 'Maximum bid in lakh', start: lot.maximum! > 0 ? '${lot.maximum}' : '')],
                    'Save limit',
                    (values) async {
                      final maximum = int.tryParse(values['maximum'] ?? '') ?? -1;
                      await verse.act('PUT', 'market/limit', {'player': p.id, 'maximum': maximum});
                    },
                    about: 'The market bids for you up to this limit while you have room in your budget and squad.',
                  ),
                );
              }, primary: false),
              if (lot.maximum! > 0)
                Go('Turn off private bidding', () => verse.act('PUT', 'market/limit', {'player': p.id, 'maximum': 0}), primary: false),
            ], name: p.id),
          if (!lot.leading && free < lot.next) Text('This bid exceeds your available budget.', style: sandText),
          const SizedBox(height: 10),
        ],
      if (lastPage > 0) ...[
        Text('Page ${currentPage + 1} of ${lastPage + 1}', textAlign: TextAlign.center, style: sandText),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Go('Previous', currentPage == 0 ? null : () async => setState(() => _page = currentPage - 1), primary: false),
            Go('Next', currentPage == lastPage ? null : () async => setState(() => _page = currentPage + 1), primary: false),
          ],
        ),
      ],
    ]);
  }
}

/// The squad that a franchise keeps from season to season, in its shirts.
class GlorySquadPage extends StatelessWidget {
  const GlorySquadPage(this.career, {super.key});
  final Career career;

  @override
  Widget build(BuildContext context) {
    final f = career.franchise!, squad = [...f.squad]..sort((a, b) => b.price - a.price);
    final season = career.glory;
    return ScenePage(
      title: 'Glory squad',
      about: count(squad.length, 'player'),
      body: SandList('glory squad', [
        const SizedBox(height: 8),
        SandCard([
          Text(
            [
              if (career.why('enterSeason') case final why when why.isNotEmpty) why,
              if (season != null)
                'Open a fixture and go to team selection to train your players.'
              else
                'Join the season to get fixtures. You can train players from team selection once fixtures are available.',
            ].join(' '),
            style: sandText.copyWith(fontSize: 15),
          ),
          if (season != null)
            SandRow(
              'Squad of this season',
              last: true,
              onTap: () => open<void>(context, CupPage(CupLink(season.cup), ownSquad: true)).ignore(),
            ),
        ]),
        if (squad.isEmpty) const Nothing('No players yet', 'Players bought in Glory stay with your franchise when the season ends.'),
        for (final (name, group) in groupsOf(squad, Player.kinds, (p) => p.kind))
          LayoutBuilder(
            builder: (context, bounds) {
              const gap = 8.0;
              final across = largeText(context) ? 1 : ((bounds.maxWidth + gap) / (150 + gap)).floor().clamp(1, 6);
              final width = ((bounds.maxWidth - gap * (across - 1)) / across).clamp(0.0, 270.0);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: gap,
                children: [
                  SandHead(name, aside: Text('${group.length}')),
                  for (var i = 0; i < group.length; i += across)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: gap,
                        children: [for (final p in group.skip(i).take(across)) SizedBox(width: width, child: _Hung(p, f.jersey))],
                      ),
                    ),
                ],
              );
            },
          ),
      ]),
    );
  }
}

/// One player with their shirt, the price and how they are.
class _Hung extends StatelessWidget {
  const _Hung(this.player, this.jersey);
  final Signed player;
  final String jersey;

  @override
  Widget build(BuildContext context) {
    final p = player, soft = sandText.copyWith(fontSize: 13, height: 1.25);
    return Press(
      onTap: () => showPlayer(context, p),
      radius: 18,
      child: DecoratedBox(
        decoration: SandCard.ground,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
          child: Row(
            spacing: 6,
            children: [
              ExcludeSemantics(
                child: ShirtBack(jersey, size: 60, name: lastName(p.name), number: p.shirt),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name, style: bold.copyWith(fontSize: 14.5, height: 1.2, color: Shade.ink)),
                    Text(shortMoney(p.price), style: big(20, color: Shade.ink)),
                    for (final text in [
                      '${p.nation}, ${p.age}',
                      p.contractLeft == 0 ? 'New contract' : '${count(p.contractLeft, 'season')} left',
                      if (p.misses case final n? when n > 0) 'Misses ${count(n, 'match', 'matches')}',
                      for (final MapEntry(:key, :value) in p.gains.entries) '${skillNames[key] ?? key} +$value',
                    ])
                      Text(text, style: soft),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
