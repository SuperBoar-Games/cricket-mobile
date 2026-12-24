/// Choosing the unsold players who are offered again at the end of an auction. The bar of the auction sends them.
library;

import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'players.dart';
import 'room.dart';
import 'scene.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

class Nominate extends StatelessWidget {
  const Nominate(this.room, {super.key});
  final Room room;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: room.nominees, builder: (context, _, _) => _list(context));

  Widget _list(BuildContext context) {
    final lot = room.cup.auction!, you = room.you, pool = context.session.players;
    final least = you.nominateLeast, most = you.nominateMost;
    final players = [for (final id in lot.unsold) ?pool[id]]
      ..sort((a, b) => a.basePrice != b.basePrice ? b.basePrice - a.basePrice : a.name.compareTo(b.name));
    final chosen = room.chosen(lot), full = chosen.length >= most;
    Widget row(Player p) {
      final on = chosen.contains(p.id);
      return PlayerRow.price(
        p,
        p.basePrice,
        after: [
          IconButton(
            style: IconButton.styleFrom(backgroundColor: Colors.transparent, fixedSize: const Size.square(48)),
            isSelected: on,
            tooltip: on ? 'Take ${p.name} off' : 'Choose ${p.name}',
            icon: Icon(
              on ? Icons.check_circle : Icons.add_circle_outline,
              color: full && !on ? Shade.onSand.withValues(alpha: 0.4) : Shade.dark,
            ),
            onPressed: on || !full ? () => room.nominees.value = (lot.round, on ? chosen.difference({p.id}) : {...chosen, p.id}) : null,
          ),
        ],
      );
    }

    return PinnedLists(
      bottom: 24 + MediaQuery.paddingOf(context).bottom,
      above: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            Text('Nominate unsold players', style: big(27)),
            Text('$least to $most of them, offered again at their starting price.', style: sandText),
            if (lot.problem != null) Notice(lot.problem!, warn: true),
          ],
        ),
      ),
      [
        for (final (name, group) in groupsOf(players, Player.kinds, (p) => p.kind))
          (FigureHead(name, priced, count: group.length, after: 48), group.length, (i) => row(group[i])),
      ],
    );
  }
}
