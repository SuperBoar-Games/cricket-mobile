/// The friendly side: the island of your friends with the list of cups on its shore, and beside it the season, the team kept
/// for it, and the player pool.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'cup.dart';
import 'cup_way.dart';
import 'map.dart' show Units;
import 'models.dart';
import 'motion.dart';
import 'pages.dart' show PoolPart, SeasonPart;
import 'scene.dart';
import 'sections.dart' show Segments;
import 'seen.dart';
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
      const ScenePage.parts({'Cups': _Cups(), 'Tournament': SeasonPart(), 'My team': KeptTeam(), 'Players': PoolPart()}, title: 'Friendly');
}

class _Cups extends StatefulWidget {
  const _Cups();

  @override
  State<_Cups> createState() => _CupsState();
}

class _CupsState extends State<_Cups> with Asks {
  // The first page is the answer that the home page has already. The server gives no more than 100.
  static const _page = 50, _all = 100;
  final _find = TextEditingController();
  Timer? _typing;
  List<CupSummary>? _cups;

  /// Three different shirts for the island: those of your teams, then others. A search does not change them.
  List<Worn> _worn = sampleTeams;
  String? _error;
  bool _more = false;
  int _most = _page, _asked = 0;

  @override
  void initState() {
    super.initState();
    if (session.api.held.last(_path) case final Json known) _take(known);
  }

  @override
  void dispose() {
    _typing?.cancel();
    _find.dispose();
    super.dispose();
  }

  @override
  bool get failed => _error != null;

  @override
  Future<void> load() async {
    try {
      await _ask(again: false);
    } on Exception catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  String get _path {
    final find = _find.text.trim();
    return '/v1/cups?${Uri(queryParameters: {if (find.isNotEmpty) 'find': find, 'limit': '$_most'}).query}';
  }

  Future<void> _ask({bool again = true}) async {
    final asked = ++_asked;
    final Json answer = await session.api.get(_path, again: again);
    if (!mounted || asked != _asked) return;
    setState(() => _take(answer));
  }

  void _take(Json answer) {
    // A tournament has its own page.
    final cups = _cups = [
      for (final c in answer['cups'] as List)
        if (c['season'] == null) CupSummary(c),
    ];
    if (_find.text.trim().isEmpty) {
      final own = <String, Worn>{};
      for (final Worn team in [
        for (final c in cups)
          if (c.team case final Json t?) (t['jersey'], t['emblem']),
        ...sampleTeams,
      ]) {
        own.putIfAbsent(team.$1, () => team);
      }
      _worn = own.values.take(3).toList();
    }
    _more = answer['more'] && _most < _all;
    _error = null;
  }

  void _type(String _) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 300), load);
  }

  void _open(CupLink link) => _after(open<void>(context, CupPage(link)));

  void _after(Future<void> gone) => gone.then((_) => mounted ? load() : null).ignore();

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
      child: Units(k, child: Center(child: FriendlyIsland(_worn))),
    );
  }

  Widget _row(CupSummary cup, String find) => _Cup(cup, () => _open(CupLink(cup.id, cup.private && !cup.yours ? find : null)));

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
    bool free(CupSummary c) => c.status == 'open' && !c.private && c.managers < c.size;
    final rest = [...?cups?.where((c) => !yours.contains(c))];
    // What can still be joined comes first.
    final others = [...rest.where(free), ...rest.where((c) => !free(c))];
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
          decoration: InputDecoration(
            hintText: 'Cup or organiser',
            prefixIcon: Icon(Icons.search, color: Shade.onSand),
          ),
        ),
        if (_error != null && cups != null) Padding(padding: const EdgeInsets.only(top: 16), child: Notice(_error!, warn: true)),
      ],
      rest: [
        if (cups == null)
          _error == null ? const Loading.part('Loading the cups', [Pale.list]) : Nothing.failed(_error!, again: load)
        else if (cups.isEmpty)
          find.isEmpty
              ? const Nothing('No Gully Cup yet', 'Create one, and send your friends its link.', trophy: true)
              : const Nothing('No Gully Cup found', 'Check the name or code.', trophy: true),
        for (final (title, list) in [('Your cups', yours), (find.isEmpty ? 'All Gully Cups' : 'Found Gully Cups', others)])
          if (list.isNotEmpty) ...[
            SandHead(title),
            RowCard([for (final (i, cup) in list.indexed) Arrive('cups', i, child: _row(cup, find))]),
          ],
        if (_more)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Go('Show more', () {
              _most += _page;
              return load();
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
      cup.title,
      cup.status,
      part: cup.part,
      about: [
        if (team != null) '${team['name']}',
        if (cup.organising)
          'You organise it'
        else if (team == null)
          cup.organiser == null ? 'No organiser' : 'Organised by ${cup.organiser}',
        if (cup.private) 'Invite only',
      ].join(' · '),
      teams: (taken: cup.managers, places: cup.size),
      lead: SizedBox(
        width: 44,
        child: team == null
            ? Center(child: Disc(Icon(cup.private ? Icons.lock_outline : Icons.emoji_events_outlined)))
            : Shirt(team['jersey'], team['emblem'], size: 46),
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
  final _name = TextEditingController();
  bool _private = false, _computers = true;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Sheet('Create a Gully Cup', [
    Named('Name of the cup', CupNameField(_name, hint: 'Leave empty, we pick one')),
    Named(
      'Who can join',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Segments(const ['Anyone', 'Invite only'], {_private ? 1 : 0}, (i) => setState(() => _private = i == 1)),
          Text(whoFinds(private: _private), style: seaText),
        ],
      ),
    ),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Fill up with computer teams'),
      subtitle: Text(whenFull(computers: _computers), style: seaText),
      value: _computers,
      onChanged: (v) => setState(() => _computers = v),
    ),
    Go('Create cup', () async {
      final Json cup = await context.session.api.call(
        'POST',
        '/v1/cups',
        body: {'name': _name.text.trim(), 'private': _private, 'fillComputers': _computers},
      );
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
