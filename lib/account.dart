/// The person's account: what they have won, name, email, password, where they are signed in, and which messages they want.
library;

import 'package:material_ui/material_ui.dart';

import 'gullyverse.dart';
import 'legacy.dart' show Crown;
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
    final session = SessionScope.of(context), api = session.api;
    final password = line('currentPassword', 'Your password', secret: true);
    void ask(Widget sheet) => openSheet<void>(context, sheet).ignore();
    return Fetch(
      '/v1/me',
      loading: const Loading('Loading your account', [Pale.list]),
      around: (blank) => ScenePage(
        title: _title,
        actions: const [],
        body: Beach(child: blank),
      ),
      (context, me, again) {
        final String name = session.user?.name ?? '', email = me['email'];
        final since = DateTime.tryParse(me['createdAt'] ?? '')?.toLocal();
        return ScenePage(
          title: _title,
          about: since == null ? null : 'Playing since ${MaterialLocalizations.of(context).formatShortDate(since)}',
          actions: const [],
          body: SandList('account', [
            const _Won(),
            SandPart('Your details', [
              SandRow(
                'Username',
                about: name,
                onTap: () => ask(
                  Fill('Change your username', [line('username', 'New username', start: name), password], 'Save', (v) async {
                    final Json answer = await api.call('PATCH', '/v1/me', body: v);
                    await session.rename(answer['user'] ?? answer);
                  }),
                ),
              ),
              SandRow(
                'Email',
                about: email,
                onTap: () => ask(
                  Fill('Change your email', [line('email', 'New email'), password], 'Send the link', (v) async {
                    await api.call('PUT', '/v1/me/email', body: v);
                    if (context.mounted) say(context, 'Open the link in the email we sent to ${v['email']}.');
                  }, about: 'It changes once you open the link that we send to the new address.'),
                ),
              ),
              SandRow(
                'Password',
                onTap: () => ask(
                  Fill(
                    'Change your password',
                    [password, line('newPassword', 'New password, 8 or more characters', secret: true)],
                    'Save',
                    (v) async {
                      await api.call('PUT', '/v1/me/password', body: v);
                      if (context.mounted) say(context, 'Password changed.');
                    },
                    about: 'You stay signed in here and are signed out everywhere else.',
                  ),
                ),
              ),
              SandRow(
                'Delete your account',
                last: true,
                onTap: () => ask(
                  Fill(
                    'Delete your account',
                    [password],
                    'Delete it',
                    (v) async {
                      final navigator = Navigator.of(context);
                      await api.call('POST', '/v1/me/delete', body: v);
                      navigator.popUntil((r) => r.isFirst);
                      await session.signOut();
                    },
                    about:
                        'Your name goes, and the computer takes over your teams. It cannot be undone. '
                        'Messages already sent to others may still show your name for up to 90 days.',
                    danger: true,
                  ),
                ),
              ),
            ]),
            const _Sessions(),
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

  Widget _board(BuildContext context, World world, Career career) {
    final f = career.franchise, titles = career.tournaments.where((t) => t.champion && t.j['mode'] == 'glory').length;
    void go() => open<void>(context, GullyversePage(part: f == null ? 0 : 2)).ignore();
    Widget fact(Widget sign, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        sign,
        Flexible(
          child: Text(text, style: big(17, color: Shade.cream)),
        ),
      ],
    );
    final crowns = LayoutBuilder(
      builder: (_, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [for (final r in world.regions) Crown(career.crowns.contains(r.id), size: box.maxWidth / world.regions.length - 4)],
          ),
          const DecoratedBox(
            decoration: BoxDecoration(color: Color(0xffb96f35), borderRadius: BorderRadius.all(Radius.circular(2))),
            child: SizedBox(height: 4),
          ),
        ],
      ),
    );
    final card = Padding(
      padding: const EdgeInsets.all(14),
      child: OnSea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            ExcludeSemantics(child: crowns),
            if (f == null) ...[
              Text('No franchise yet', style: big(23, color: Shade.cream)),
              const Text('In the Gullyverse you climb ten divisions and win a crown on each island.', style: seaText),
              Give(
                FilledButton(
                  onPressed: go,
                  child: const Text('See the Gullyverse', textAlign: TextAlign.center),
                ),
              ),
            ] else
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text('${career.crowns.length} of ${world.regions.length} crowns', style: big(17, color: Shade.cream)),
                  fact(const Icon(Icons.emoji_events, size: 24, color: Shade.gold), count(titles, 'trophy', 'trophies')),
                  fact(Shirt(f.jersey, f.emblem, size: 28), 'Division ${f.division}'),
                ],
              ),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: f == null
          ? Night(padding: EdgeInsets.zero, child: card)
          : Press(onTap: go, radius: 18, label: 'What you have won', child: card),
    );
  }
}

/// Where the person is signed in. Last on the page, so that nothing moves when it comes.
class _Sessions extends StatefulWidget {
  const _Sessions();

  @override
  State<_Sessions> createState() => _SessionsState();
}

class _SessionsState extends State<_Sessions> {
  static const _first = 3;
  bool _all = false;

  static (IconData, String) _device(String agent) {
    for (final (part, icon, name) in const [
      ('Dart', Icons.smartphone, 'The app on a phone'),
      ('iPhone', Icons.smartphone, 'iPhone'),
      ('iPad', Icons.tablet_mac, 'iPad'),
      ('Android', Icons.smartphone, 'Android, in a browser'),
      ('Windows', Icons.computer, 'Windows'),
      ('Mac OS', Icons.computer, 'Mac'),
      ('Linux', Icons.computer, 'Linux'),
    ]) {
      if (agent.contains(part)) return (icon, name);
    }
    return (Icons.devices, 'Another device');
  }

  @override
  Widget build(BuildContext context) =>
      Fetch('/v1/me/sessions', instead: (_, error) => _missing('Signed in on', 'your devices', error), (context, answer, again) {
        final all = (answer['sessions'] as List).cast<Json>(), here = [...all.where((s) => s['current'])];
        final rows = [...here, ...all.where((s) => !s['current'])], shown = [...rows.take(_all ? rows.length : _first)];
        return SandPart('Signed in on', aside: Text(count(rows.length, 'device')), [
          for (final s in shown) _row(context, s, again, last: s == shown.last),
          if (rows.length > _first)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: FilledButton(
                style: secondOnSand,
                onPressed: () => setState(() => _all = !_all),
                child: Text(_all ? 'Show fewer' : 'Show all ${rows.length}', textAlign: TextAlign.center),
              ),
            ),
          if (rows.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 6),
              child: Go('Sign out everywhere', () => _everywhere(context), primary: false),
            ),
        ]);
      });

  Widget _row(BuildContext context, Json s, Future<void> Function() again, {required bool last}) {
    final (icon, name) = _device(s['userAgent']);
    final seen = DateTime.parse(s['lastSeenAt']).toLocal(), day = dayMid(context, seen);
    final leave = s['current']
        ? null
        : FilledButton(
            style: secondOnSand,
            onPressed: () => attempt(context, () async {
              await context.session.api.call('DELETE', '/v1/me/sessions/${s['id']}');
              await again();
            }),
            child: Text('Sign out', semanticsLabel: 'Sign out: $name'),
          );
    final below = largeText(context);
    return SandRow(
      name,
      about: s['current'] ? 'This phone' : 'Last seen ${day == 'today' ? 'at ${timeText(context, seen)}' : day}',
      lead: Disc(Icon(icon)),
      more: below && leave != null ? Padding(padding: const EdgeInsets.only(top: 8), child: leave) : null,
      end: below ? null : leave,
      last: last,
    );
  }

  Future<void> _everywhere(BuildContext context) async {
    final session = context.session, navigator = Navigator.of(context);
    if (!await confirm(context, title: 'Sign out everywhere?', body: 'This device is signed out too.', yes: 'Sign out everywhere')) return;
    await session.api.call('DELETE', '/v1/me/sessions');
    navigator.popUntil((route) => route.isFirst);
    await session.signOut();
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
      return SandPart('Notifications', aside: const Text('All are in your inbox'), [
        for (final g in groups) _group(g, g == groups.last, again),
      ]);
    });
  }

  Widget _group(Json group, bool last, Future<void> Function() again) {
    final String label = group['label'];
    final kinds = (group['kinds'] as List).cast<Json>(), on = kinds.where(_on).length;
    return SandMore(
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
      last: last,
      [
        for (final k in kinds) SandSwitch(k['label'], _on(k), (v) => _choose([k], v, again), last: k == kinds.last),
      ],
    );
  }
}
