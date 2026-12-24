/// The person's account: name, email, password, where they are signed in, and which messages they want.
library;

import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'scene.dart';
import 'session.dart';
import 'widgets.dart';

class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context), api = session.api;
    final password = line('currentPassword', 'Your password', secret: true);
    void ask(Widget sheet) => openSheet<void>(context, sheet).ignore();
    return ScenePage(
      title: 'Your account',
      actions: const [],
      body: Fetch('/v1/me', around: (blank) => Beach(child: blank), (context, me, again) {
        final String name = session.user?.name ?? '', email = me['email'];
        return SandList('account', [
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
            last: true,
            onTap: () => ask(
              Fill('Change your password', [password, line('newPassword', 'New password', secret: true)], 'Save', (v) async {
                await api.call('PUT', '/v1/me/password', body: v);
                if (context.mounted) say(context, 'Password changed.');
              }, about: 'You stay signed in here and are signed out everywhere else.'),
            ),
          ),
          const _Sessions(),
          const SizedBox(height: 20),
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
        ]);
      }),
    );
  }
}

class _Sessions extends StatelessWidget {
  const _Sessions();

  static String _device(String agent) {
    for (final (part, name) in const [
      ('Dart', 'The app on a phone'),
      ('iPhone', 'iPhone'),
      ('iPad', 'iPad'),
      ('Android', 'Android, in a browser'),
      ('Windows', 'Windows'),
      ('Mac OS', 'Mac'),
      ('Linux', 'Linux'),
    ]) {
      if (agent.contains(part)) return name;
    }
    return 'Another device';
  }

  @override
  Widget build(BuildContext context) => Fetch('/v1/me/sessions', (context, answer, again) {
    final api = context.session.api;
    final all = (answer['sessions'] as List).cast<Json>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SandHead('Signed in on'),
        for (final s in all)
          SandRow(
            _device(s['userAgent']),
            about: s['current'] ? 'This phone' : 'Last seen ${whenMid(context, DateTime.parse(s['lastSeenAt']).toLocal())}',
            end: s['current']
                ? null
                : IconButton(
                    tooltip: 'Sign out there',
                    icon: const Icon(Icons.logout),
                    onPressed: () => attempt(context, () async {
                      await api.call('DELETE', '/v1/me/sessions/${s['id']}');
                      await again();
                    }),
                  ),
            last: s == all.last,
          ),
        if (all.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Go('Sign out everywhere', () async {
              final session = context.session, navigator = Navigator.of(context);
              if (!await confirm(
                context,
                title: 'Sign out everywhere?',
                body: 'This device is signed out too.',
                yes: 'Sign out everywhere',
              )) {
                return;
              }
              await api.call('DELETE', '/v1/me/sessions');
              navigator.popUntil((route) => route.isFirst);
              await session.signOut();
            }, primary: false),
          ),
      ],
    );
  });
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
    return SandCard([
      const SandTitle('Notifications', about: 'Your inbox keeps every message.'),
      Fetch('/v1/push', (context, answer, again) {
        final groups = (answer['groups'] as List).cast<Json>();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (final g in groups) _group(g, g == groups.last, again)],
        );
      }),
    ]);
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
