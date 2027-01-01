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
class Market extends StatelessWidget {
  const Market(this.finances, this.verse, {super.key});
  final Finances finances;
  final Verse verse;

  @override
  Widget build(BuildContext context) {
    final lots = finances.market, free = finances.free;
    return SandPart('Franchise market', aside: Text('${shortMoney(free)} available'), [
      Text('${shortMoney(finances.reserved)} reserved in active bids', style: sandText),
      const SizedBox(height: 4),
      if (lots.isEmpty) const Text('Nobody is on sale now.', style: sandText),
      for (final lot in lots)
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
            lot.leading || free < lot.next ? null : () => verse.act('POST', 'market/bid', {'player': p.id, 'price': lot.next}),
            primary: false,
          ),
          if (!lot.leading && free < lot.next) const Text('Not enough available to bid.', style: sandText),
          const SizedBox(height: 10),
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
    final f = career.franchise!, squad = [...f.squad]..sort((a, b) => b.price - a.price), across = largeText(context) ? 1 : 2;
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
                'Join Glory to get fixtures. Once your season starts, you can train from team selection.',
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
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              SandHead(name, aside: Text('${group.length}')),
              for (var i = 0; i < group.length; i += across)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [
                      for (final p in group.skip(i).take(across)) Expanded(child: _Hung(p, f.jersey)),
                      if (group.length - i < across) const Spacer(),
                    ],
                  ),
                ),
            ],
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
                    Text(p.name, style: bold.copyWith(fontSize: 14.5, height: 1.2, color: Shade.dark)),
                    Text(shortMoney(p.price), style: big(20, color: Shade.dark)),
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
