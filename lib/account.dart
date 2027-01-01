/// The person's account: what they have won, their name, leaving the game, and which messages they want. Their email, password
/// and devices are known to Accounts alone, where the name is changed too.
library;

import 'package:material_ui/material_ui.dart';

import 'gullyverse.dart';
import 'career.dart' show ShareBar;
import 'cup_matches.dart' show StageCard;
import 'ground.dart' show Numbers;
import 'legacy.dart';
import 'models.dart';
import 'motion.dart';
import 'scene.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return Fetch(
      '/v1/me',
      loading: const Loading('Loading your account', [Pale.list]),
      around: (blank) => ScenePage(
        title: _title,
        actions: const [],
        body: Beach(child: blank),
      ),
      (context, me, again) {
        final String name = session.user?.name ?? '';
        final since = DateTime.tryParse(me['createdAt'] ?? '')?.toLocal();
        return ScenePage(
          title: _title,
          actions: const [],
          body: SandList('account', [
            _Hung(name, since),
            const _Won(),
            SandPart('Your details', [
              SandRow('Username', about: name),
              SandRow(
                'Your Superboar account',
                about: 'Manage your name, email, password and devices. Username changes appear in the game after you sign in again.',
                onTap: () => session.browse(me['accountPage']),
              ),
              SandRow(
                'Delete your game',
                about: 'Your teams and your name in it',
                last: true,
                onTap: () => openSheet<void>(
                  context,
                  Fill(
                    'Delete your game',
                    [line('username', 'Type your username, $name')],
                    'Delete it',
                    (v) async {
                      final navigator = Navigator.of(context);
                      await session.api.call('POST', '/v1/me/delete', body: v);
                      navigator.popUntil((r) => r.isFirst);
                      await session.signOut();
                    },
                    about:
                        'Your name goes, and the computer takes over your teams. It cannot be undone. '
                        'Messages already sent to others may still show your name for up to 90 days. '
                        'Your Superboar account stays. Deleting that one, on its own page, deletes your game here too.',
                    danger: true,
                  ),
                ),
              ),
            ]),
          ]),
        );
      },
    );
  }

  static const _title = 'Your account';
}

/// The part called [name] while [what] is on the way, or once it did not come.
Widget _missing(String name, String what, String? error) => error == null
    ? SandPart(name, [SizedBox(height: 120, child: Loading.rows('Loading $what'))])
    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [SandHead(name), Notice(error, warn: true)]);

/// The crowns on their board, dark until they are won, and the trophies and the division of the franchise.
class _Won extends StatelessWidget {
  const _Won();

  /// Also while it loads, so that nothing moves when it comes.
  static const _least = 104.0;

  @override
  Widget build(BuildContext context) => Fetch(
    '/v1/gullyverse/world',
    instead: _instead,
    (_, world, _) => Fetch('/v1/gullyverse', instead: _instead, (context, career, _) => _board(context, World(world), Career(career))),
  );

  static Widget _instead(BuildContext _, String? error) => error == null
      ? const Padding(
          padding: EdgeInsets.only(top: 12),
          child: Night(
            padding: EdgeInsets.fromLTRB(14, 22, 14, 14),
            child: SizedBox(height: _least - 36, child: Loading.rows('Loading what you have won')),
          ),
        )
      : _missing('What you have won', 'what you have won', error);

  Widget _board(BuildContext context, World world, Career career) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 16),
      if (career.franchise case final own?) ...[
        Shelf(world, career),
        _Matches(world, own.season),
      ] else
        Night(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              ExcludeSemantics(
                child: LayoutBuilder(
                  builder: (_, box) => Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final r in world.regions) Crown(false, key: ValueKey(r.id), size: box.maxWidth / world.regions.length - 4),
                    ],
                  ),
                ),
              ),
              Text('No franchise yet', style: big(23, color: Shade.cream)),
              const Text('In the Gullyverse you climb ten divisions and win a crown on each island.', style: seaText),
              Give(
                FilledButton(
                  onPressed: () => open<void>(context, const GullyversePage()).ignore(),
                  child: const Text('See the Gullyverse', textAlign: TextAlign.center),
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

/// The matches in Glory and on each level of Immortal, and the place among all franchises.
class _Matches extends StatelessWidget {
  const _Matches(this.world, this.season);
  final World world;
  final int season;

  static const Columns _won = [('Won', 72)];

  @override
  Widget build(BuildContext context) =>
      Fetch('/v1/gullyverse/franchises', instead: (_, error) => _missing('Your matches', 'your matches', error), (context, answer, _) {
        final all = (answer['franchises'] as List).cast<Json>(), own = all.where((f) => f['you'] == true).firstOrNull;
        final rows = <(String, int, int)>[
          if (own != null && own['played'] > 0) ('Glory', own['won'], own['played']),
          for (final t in (own?['tiers'] as List? ?? const []).cast<Json>())
            if (t['played'] > 0) ('Immortal, ${t['difficulty']}', t['won'], t['played']),
        ];
        return SandPart('Your matches', aside: rows.isEmpty ? null : const Text('Won'), [
          if (rows.isEmpty) Text('None in the Gullyverse yet.', style: sandText),
          for (final (name, won, played) in rows)
            FigureRow(name, _won, ['$won of $played'], more: ShareBar(won / played), last: name == rows.last.$1),
          if (own != null) ...[
            const SizedBox(height: 12),
            Numbers(columns: 2, [
              ('Division', '${own['division']}'),
              ('Best division', '${own['bestDivision']}'),
              ('Season', '$season'),
              if (own['rank'] case final int rank) ('Hall of fame', '${placeText(rank)} of ${all.length}'),
            ]),
          ],
          const SizedBox(height: 14),
          Abreast([
            Give(
              FilledButton(
                style: second,
                onPressed: () => open<void>(context, HallOfFamePage(world)).ignore(),
                child: const Text('Hall of fame', textAlign: TextAlign.center),
              ),
            ),
            Give(
              FilledButton(
                style: second,
                onPressed: () => open<void>(context, const GullyversePage(part: 2)).ignore(),
                child: const Text('Your legacy', textAlign: TextAlign.center),
              ),
            ),
          ]),
        ]);
      });
}

/// The shirt of the franchise on its line, whose it is, and since when they play.
class _Hung extends StatelessWidget {
  const _Hung(this.name, this.since);
  final String name;
  final DateTime? since;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Fetch(
      '/v1/gullyverse',
      instead: (context, _) => _card(context, null),
      (context, answer, _) => _card(context, Career(answer).franchise),
    ),
  );

  Widget _card(BuildContext context, Franchise? own) {
    Widget line(String text) => Text(text, textAlign: TextAlign.center, style: seaText.copyWith(fontSize: 15));
    return StageCard(
      [if (own != null) (own.jersey, own.emblem)],
      false,
      size: 0.74,
      wicket: own == null ? const Wicket(Shade.gold) : null,
      [
        Text(
          name,
          textAlign: TextAlign.center,
          style: big(26, color: Shade.cream),
        ),
        if (own != null) line('${own.name}, Division ${own.division}'),
        if (since case final day?) line('Playing since ${MaterialLocalizations.of(context).formatShortDate(day)}'),
      ],
    );
  }
}

/// Which messages may come to the phone, in the server's groups; all of them are in the inbox.
class Notices extends StatefulWidget {
  const Notices({super.key});

  @override
  State<Notices> createState() => _NoticesState();
}

class _NoticesState extends State<Notices> with AutomaticKeepAliveClientMixin {
  /// Else the server is asked again whenever the card comes back into view.
  @override
  bool get wantKeepAlive => true;

  /// What was just chosen, by kind, until the server has answered.
  final _chosen = <String, bool>{};

  static const _signs = {
    'Your matches': Icons.flag,
    'Match times': Icons.timer,
    'Auctions': Icons.gavel,
    'Trades': Icons.swap_horiz,
    'Cups and seasons': Icons.emoji_events,
    'Running a cup': Icons.tune,
  };

  bool _on(Json kind) => _chosen[kind['kind']] ?? kind['push'];

  void _choose(List<Json> kinds, bool on, Future<void> Function() again) {
    final api = context.session.api;
    final changed = [
      for (final k in kinds)
        if (_on(k) != on) k['kind'] as String,
    ];
    setState(() => _chosen.addAll({for (final kind in changed) kind: on}));
    attempt(context, () async {
      try {
        await Future.wait([
          for (final kind in changed) api.call('PUT', '/v1/push/kinds/$kind', body: {'push': on}),
        ]);
        await again();
      } finally {
        if (mounted) setState(() => changed.forEach(_chosen.remove));
      }
    }).ignore();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Fetch('/v1/push', instead: (_, error) => _missing('Notifications', 'your notifications', error), (context, answer, again) {
      final groups = (answer['groups'] as List).cast<Json>();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SandHead('Notifications', aside: Text('All are in your inbox')),
          for (final (i, g) in groups.indexed) ...[if (i > 0) const SizedBox(height: 10), _group(g, again)],
        ],
      );
    });
  }

  Widget _group(Json group, Future<void> Function() again) {
    final String label = group['label'];
    final kinds = (group['kinds'] as List).cast<Json>(), on = kinds.where(_on).length;
    return SandCard([
      SandRow(
        label,
        about: on == kinds.length
            ? 'All'
            : on == 0
            ? 'None'
            : '$on of ${kinds.length}',
        lead: Disc(Icon(_signs[label] ?? Icons.groups)),
        end: MergeSemantics(
          child: Semantics(
            label: 'All of $label',
            child: Switch(value: on > 0, onChanged: (v) => _choose(kinds, v, again)),
          ),
        ),
      ),
      for (final k in kinds) SandSwitch(k['label'], _on(k), (v) => _choose([k], v, again), last: k == kinds.last),
    ]);
  }
}
