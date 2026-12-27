/// For administrators: how many people play, the accounts that wait for approval, and links for testers. The server decides who
/// is one.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'answers.dart';
import 'api.dart';
import 'models.dart';
import 'scene.dart';
import 'seen.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

const signUpsPath = '/v1/admin/sign-ups', _invitesPath = '/v1/admin/tester-invites';

/// How many wait, where the server has said it already.
int waitingIn(Answers held) => (held.last(signUpsPath)?['signUps'] as List?)?.length ?? 0;

Future<void> approve(BuildContext context, Json signUp) async {
  await context.session.api.call('POST', '$signUpsPath/${signUp['id']}/approve');
  if (context.mounted) say(context, '${signUp['name']} can sign in now');
}

class PeoplePage extends StatefulWidget {
  const PeoplePage({super.key});

  @override
  State<PeoplePage> createState() => _PeoplePageState();
}

class _PeoplePageState extends State<PeoplePage> with Asks {
  late Json? _signUps = session.api.held.last(signUpsPath), _invites = session.api.held.last(_invitesPath);

  /// The link made last: the server tells it only once.
  Json? _latest;
  String? _error;
  bool _gone = false, _busy = false;

  @override
  bool get failed => _error != null;

  @override
  Future<void> load() async {
    try {
      await _ask(again: false);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _gone = e is Refused && e.gone;
        if (_gone) _signUps = _invites = null;
      });
    }
  }

  Future<void> _ask({bool again = true}) async {
    final [signUps, invites] = await Future.wait([
      for (final p in [signUpsPath, _invitesPath]) session.api.get(p, again: again),
    ]);
    if (!mounted) return;
    setState(() {
      _signUps = signUps;
      _invites = invites;
      _error = null;
    });
  }

  /// One at a time, whichever button it was. A refused one may be from an old list.
  Future<void> _do(Future<void> Function() send) async {
    setState(() => _busy = true);
    try {
      await send();
    } finally {
      await load();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refuse(Json signUp) async {
    final name = signUp['name'];
    final sure = await confirm(
      context,
      title: 'Refuse $name?',
      body: 'Their account is deleted. They can sign up again.',
      yes: 'Refuse',
      danger: true,
    );
    if (!sure || !mounted) return;
    await _do(() async {
      await session.api.call('DELETE', '$signUpsPath/${signUp['id']}');
      if (mounted) say(context, '$name was refused');
    });
  }

  Future<void> _make() => _do(() async => _latest = await session.api.call('POST', _invitesPath));

  Future<void> _disable(Json invite) => _do(() async {
    await session.api.call('DELETE', '$_invitesPath/${invite['id']}');
    if (_latest?['id'] == invite['id']) _latest = null;
    if (mounted) say(context, 'Link disabled');
  });

  void _copy(String link) => copy(context, link, 'Link copied');

  Future<void> _share(String link) async {
    if (!await session.share(link) && mounted) _copy(link);
  }

  Widget _go(String label, Future<void> Function() action, {bool primary = true}) => Go(label, _busy ? null : action, primary: primary);

  @override
  Widget build(BuildContext context) {
    final signUps = _signUps, invites = _invites;
    if (signUps == null || invites == null) {
      return ScenePage(
        title: 'Players',
        body: Beach(
          child: _error == null ? const Loading('Loading the players', [Pale.list]) : Blank.failed(_error!, gone: _gone, again: load),
        ),
      );
    }
    final waiting = (signUps['signUps'] as List).cast<Json>(), open = signUps['open'] == true;
    return ScenePage(
      title: 'Players',
      body: SandList('people', refresh: _ask, [
        // A server from before this count says nothing of it.
        if (signUps['players'] case final Json players) _count(players),
        SandPart('Waiting for approval', aside: waiting.isEmpty ? null : Text('${waiting.length}'), [
          if (waiting.isEmpty)
            SandRow(
              open ? 'Nobody has to wait' : 'Nobody is waiting',
              about: open
                  ? 'The game is open: whoever signs up can play at once, with or without a link.'
                  : 'Who signs up without a link stands here until you let them in.',
              last: true,
            ),
          for (final s in waiting) _signUp(s, last: s == waiting.last),
        ]),
        _links((invites['invites'] as List).cast()),
      ]),
    );
  }

  Widget _count(Json players) {
    final int registered = players['registered'];
    return SandPart('How many play', [
      for (final (name, about, int n) in [
        ('Registered', 'Everyone let in', registered),
        ('Active this week', 'Here in the last 7 days', players['activeThisWeek']),
        ('Active today', 'Here in the last 24 hours', players['activeToday']),
        ('New this week', 'Signed up in the last 7 days', players['newThisWeek']),
      ])
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: bold.copyWith(color: Shade.dark)),
                          Text(about, style: sandText),
                        ],
                      ),
                    ),
                    Text('$n', style: big(23, color: Shade.dark)),
                  ],
                ),
                ExcludeSemantics(child: LinearProgressIndicator(value: n / max(registered, 1))),
              ],
            ),
          ),
        ),
    ]);
  }

  Widget _signUp(Json s, {required bool last}) => SandRow(
    s['name'],
    key: ValueKey(s['id']),
    about: when(context, DateTime.parse(s['createdAt']).toLocal()),
    lead: const Disc(Icon(Icons.person_add)),
    last: last,
    more: Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Abreast([_go('Approve', () => _do(() => approve(context, s))), _go('Refuse', () => _refuse(s), primary: false)]),
    ),
  );

  Widget _links(List<Json> invites) => SandPart('Links for testers', [
    Text('Whoever signs up with such a link can sign in at once. A link works for 7 days, for more than one person.', style: sandText),
    if (_latest?['link'] case final String link) ...[
      SandRow('New link, shown only this once', about: link, last: true),
      const SizedBox(height: 6),
      Abreast([Go('Share the link', () => _share(link)), Go('Copy the link', () async => _copy(link), primary: false)]),
      const SizedBox(height: 6),
    ],
    for (final i in invites) _link(i),
    const SizedBox(height: 14),
    _go(invites.isEmpty ? 'Make a link' : 'Make another link', _make, primary: _latest == null),
  ]);

  Widget _link(Json i) {
    final until = DateTime.parse(i['expiresAt']).toLocal(), by = i['madeBy'], large = largeText(context);
    final disable = _go('Disable', () => _disable(i), primary: false);
    return SandRow(
      'Link ${i['id']}',
      key: ValueKey(i['id']),
      about: 'Works until ${dayMid(context, until)}${by == null ? '' : ', made by $by'}',
      lead: Column(
        children: [
          Text('${i['uses']}', style: big(23, color: Shade.dark)),
          Text('signed up', style: sandText.copyWith(fontSize: 12)),
        ],
      ),
      end: large ? null : disable,
      more: large ? disable : null,
      last: true,
    );
  }
}
