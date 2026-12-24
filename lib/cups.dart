/// The friendly side: the island of your friends with the list of cups on its shore, and beside it the season, the team kept
/// for it, and the player pool.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'cup.dart';
import 'cup_way.dart';
import 'frame.dart';
import 'map.dart' show Units;
import 'models.dart';
import 'motion.dart';
import 'pages.dart' show Nothing, PoolPart, SeasonPart;
import 'scene.dart';
import 'session.dart';
import 'team_form.dart';
import 'widgets.dart';
import 'world.dart';

/// Asks how the new cup should be, makes it and opens it.
Future<void> createCup(BuildContext context) => _openFrom(context, const _Create());

Future<void> _openFrom(BuildContext context, Widget sheet) async {
  final link = await openSheet<CupLink>(context, sheet);
  if (link != null && context.mounted) await open<void>(context, CupPage(link));
}

/// The friendly side of the game: the cups, and what is there for them.
class FriendlyPage extends StatelessWidget {
  const FriendlyPage({super.key});

  @override
  Widget build(BuildContext context) =>
      const ScenePage.parts({'Cups': _Cups(), 'Season': SeasonPart(), 'My team': KeptTeam(), 'Players': PoolPart()}, title: 'Friendly');
}

class _Cups extends StatefulWidget {
  const _Cups();

  @override
  State<_Cups> createState() => _CupsState();
}

class _CupsState extends State<_Cups> {
  static const _page = 20;
  final _find = TextEditingController();
  late final AppLifecycleListener _life;
  late final _link = context.session.link;
  Timer? _typing;
  List<CupSummary>? _cups;

  /// Those of your teams, for the island. A search does not change them.
  List<Worn> _worn = const [];
  String? _error;
  bool _more = false;
  int _most = _page, _asked = 0, _visit = -1;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onResume: _load);
    _link.addListener(_back);
    // A message is often about a cup: an invitation, or an auction that started.
    _link.unread.addListener(_load);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visit = Visit.of(context);
    if (visit == _visit) return;
    _visit = visit;
    _load();
  }

  @override
  void dispose() {
    _life.dispose();
    _link.removeListener(_back);
    _link.unread.removeListener(_load);
    _typing?.cancel();
    _find.dispose();
    super.dispose();
  }

  /// The connection is there again, so what failed can be asked for again.
  void _back() {
    if (_error != null && !_link.offline) _load();
  }

  Future<void> _load() async {
    try {
      await _ask();
    } on Exception catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _ask() async {
    final asked = ++_asked, find = _find.text.trim();
    final query = Uri(queryParameters: {'find': find, 'limit': '$_most'}).query;
    final Json answer = await context.session.api.call('GET', '/v1/cups?$query');
    if (!mounted || asked != _asked) return;
    setState(() {
      final cups = _cups = [for (final c in answer['cups'] as List) CupSummary(c)];
      if (find.isEmpty) _worn = [for (final c in cups.where((c) => c.team != null).take(3)) (c.team!['jersey'], c.team!['emblem'])];
      _more = answer['more'];
      _error = null;
    });
  }

  void _type(String _) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 300), _load);
  }

  void _open(CupLink link) => _after(open<void>(context, CupPage(link)));

  void _after(Future<void> gone) => gone.then((_) => mounted ? _load() : null).ignore();

  Future<void> _quickJoin() async {
    final id = (await context.session.api.call('GET', '/v1/cups/quick-join'))['cup'];
    if (!mounted) return;
    if (id == null) throw const Refused(0, '', 'No cup is open to join right now. Create one instead.');
    _open(CupLink(id));
  }

  Widget _island(BuildContext context, Size room) {
    final k = unitOf(room.width, 1.4);
    return SizedBox(
      height: 134 * k,
      child: Units(k, child: Center(child: FriendlyIsland(_worn.isEmpty ? sampleTeams : _worn))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final find = _find.text.trim(), all = _cups;
    // An auction is on now and stands first, a cup that is over last.
    final cups = all == null
        ? null
        : [
            ...all.where((c) => c.status == 'auction'),
            ...all.where((c) => !const {'auction', 'finished'}.contains(c.status)),
            ...all.where((c) => c.status == 'finished'),
          ];
    final yours = [...?cups?.where((c) => c.yours && find.isEmpty)];
    final others = [...?cups?.where((c) => !yours.contains(c))];
    return Coast(
      'cups',
      refresh: _ask,
      afloat: true,
      scene: _island,
      sand: [
        const SizedBox(height: 12),
        Give(FilledButton(onPressed: () => _after(createCup(context)), child: const Text('Create a Gully Cup'))),
        const SizedBox(height: 8),
        Abreast([
          Go('Quick join', _quickJoin, primary: false),
          Give(
            FilledButton(
              style: secondOnSand,
              onPressed: () => _after(_openFrom(context, const _Join())),
              child: const Text('Link or code', textAlign: TextAlign.center),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        TextField(
          controller: _find,
          onChanged: _type,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: 'Cup or organiser',
            prefixIcon: Icon(Icons.search, color: Shade.onSand),
          ),
        ),
        if (_error != null && cups != null) Padding(padding: const EdgeInsets.only(top: 16), child: Notice(_error!, warn: true)),
      ],
      rest: [
        if (cups == null)
          _error == null ? const Blank.loading() : Blank(_error!, retry: _load)
        else if (cups.isEmpty)
          find.isEmpty
              ? const Nothing('No Gully Cup yet', 'Create one, and send your friends its link.', trophy: true)
              : const Nothing('No Gully Cup found', 'Check the name or code.', trophy: true),
        for (final (title, list) in [('Your cups', yours), (find.isEmpty ? 'All Gully Cups' : 'Found Gully Cups', others)])
          if (list.isNotEmpty) ...[
            SandHead(title),
            for (final (i, cup) in list.indexed)
              Arrive('cups', i, child: _Cup(cup, () => _open(CupLink(cup.id, cup.private && !cup.yours ? find : null)))),
          ],
        if (_more)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Go('Show more', () {
              _most += _page;
              return _load();
            }, primary: false),
          ),
      ],
    );
  }
}

/// A cup with your shirt there, or else the disc of a cup.
class _Cup extends StatelessWidget {
  const _Cup(this.cup, this.open);
  final CupSummary cup;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final team = cup.team;
    return CupRow(
      cup.name,
      cup.status,
      about: [
        if (team != null) '${team['name']}',
        if (cup.organising) 'You organise it' else if (team == null) 'Organised by ${cup.organiser ?? 'nobody'}',
        if (cup.private) 'Invite only',
      ].join('\n'),
      teams: (taken: cup.managers, places: cup.size),
      lead: SizedBox(
        width: 50,
        child: team == null
            ? Center(child: Disc(Icon(cup.private ? Icons.lock_outline : Icons.emoji_events_outlined)))
            : Shirt(team['jersey'], team['emblem'], size: 50),
      ),
      onTap: open,
    );
  }
}

class _Create extends StatefulWidget {
  const _Create();

  @override
  State<_Create> createState() => _CreateState();
}

class _CreateState extends State<_Create> {
  bool _private = false, _computers = true;

  @override
  Widget build(BuildContext context) => Sheet('Create a Gully Cup', [
    Named(
      _private ? 'Who can join, with your link or code' : 'Who can join',
      SegmentedButton(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: false, label: Text('Anyone')),
          ButtonSegment(value: true, label: Text('Invite only')),
        ],
        selected: {_private},
        onSelectionChanged: (s) => setState(() => _private = s.first),
      ),
    ),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Computer teams in the free places'),
      value: _computers,
      onChanged: (v) => setState(() => _computers = v),
    ),
    Go('Create cup', () async {
      final Json cup = await context.session.api.call('POST', '/v1/cups', body: {'private': _private, 'fillComputers': _computers});
      if (context.mounted) Navigator.pop(context, CupLink(cup['id']));
    }, inline: true),
  ]);
}

class _Join extends StatefulWidget {
  const _Join();

  @override
  State<_Join> createState() => _JoinState();
}

class _JoinState extends State<_Join> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final text = _text.text.trim();
    var link = CupLink.read(text);
    if (link == null && text.isNotEmpty) {
      final Json answer = await context.session.api.call('GET', '/v1/cups?${Uri(queryParameters: {'find': text}).query}');
      final cups = [for (final c in answer['cups'] as List) CupSummary(c)];
      if (cups.length == 1) link = CupLink(cups.single.id, text);
    }
    if (link == null) throw const Refused(0, '', 'No cup has that link or code.');
    if (mounted) Navigator.pop(context, link);
  }

  @override
  Widget build(BuildContext context) => Sheet('Join with a link or code', [
    TextField(
      controller: _text,
      autofocus: true,
      autocorrect: false,
      decoration: const InputDecoration(hintText: 'Paste the link, or type ABC123'),
    ),
    Go('Find', _go, inline: true),
  ]);
}
