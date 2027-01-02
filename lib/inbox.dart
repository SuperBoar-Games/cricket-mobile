/// The messages of the game to this person, newest first.
library;

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'cup.dart';
import 'cup_matches.dart' show StageCard;
import 'frame.dart';
import 'gullyverse.dart';
import 'game.dart';
import 'letters.dart';
import 'match.dart';
import 'mine.dart';
import 'models.dart';
import 'motion.dart';
import 'people.dart';
import 'room.dart';
import 'scene.dart';
import 'scoreboard.dart';
import 'session.dart';
import 'settings.dart';
import 'stumps.dart';
import 'table.dart' show LastResults;
import 'theme.dart';
import 'versus.dart' show BestOfBoth, Feat, Played;
import 'widgets.dart';

/// The way to the inbox, with the live count of what is unread.
class InboxButton extends StatelessWidget {
  const InboxButton({super.key});

  @override
  Widget build(BuildContext context) {
    final link = context.session.link, mine = Frame.around(context)?.mine;
    return ListenableBuilder(
      listenable: Listenable.merge([link.unread, mine]),
      builder: (context, _) {
        final unread = link.unread.value, live = mine?.live ?? 0;
        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            IconButton.filled(
              style: IconButton.styleFrom(backgroundColor: Shade.box, fixedSize: const Size.square(48)),
              tooltip: ['Inbox', if (live > 0) '$live live', if (unread > 0) '$unread unread'].join(', '),
              icon: Badge(
                isLabelVisible: unread > 0,
                backgroundColor: Tone.dangerFill,
                textColor: Tone.onNight,
                label: Text(unread > 99 ? '99+' : '$unread'),
                child: const CustomPaint(size: Size.square(26), painter: Bell()),
              ),
              onPressed: () => open<void>(context, const InboxPage()),
            ),
            if (live > 0)
              const Positioned(
                bottom: -5,
                child: IgnorePointer(child: ExcludeSemantics(child: LiveChip(small: true))),
              ),
          ],
        );
      },
    );
  }
}

/// Above the messages: everything this person takes part in that is on now, each with the way back to it.
class _LiveNow extends StatelessWidget {
  const _LiveNow(this.mine);
  final Mine mine;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([mine, mine.bids]),
    builder: (context, _) {
      final Mine(:playing, :auctions, :watching, :scores) = mine;
      if (mine.live == 0) return const SizedBox.shrink();
      return KeepScores(
        mine,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SandHead('Live now'),
            for (final m in playing) _item('Go to the match', () => openMatch(context, m['id']), OwnScore(m, mine)),
            for (final a in auctions)
              _item(
                'Go to the auction',
                () => open<void>(context, CupPage(CupLink(a.id), room: mine.rooms[a.id], part: Part.auction)).ignore(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    const Row(
                      spacing: 8,
                      children: [
                        LiveChip(),
                        Text('Auction', style: seaText),
                      ],
                    ),
                    Text(a.name, style: big(20, color: Shade.cream)),
                    if (_lotOf(context, mine.rooms[a.id]) case final lot?) Text(lot, style: seaText),
                  ],
                ),
              ),
            if (watching case final match?)
              _item(
                'Go to the match',
                () => openMatch(context, match),
                Scoreboard('You were watching', scores[match]?.names ?? const ['', ''], scores[match]),
              ),
          ],
        ),
      );
    },
  );

  static Widget _item(String label, VoidCallback go, Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: OnSea(
      child: DecoratedBox(
        decoration: BoxDecoration(color: Shade.box, borderRadius: const BorderRadius.all(Radius.circular(18))),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              child,
              Give(
                FilledButton(
                  onPressed: go,
                  child: Text(label, textAlign: TextAlign.center),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  /// Who is under the hammer, and for how much.
  static String? _lotOf(BuildContext context, Room? room) {
    final lot = room != null && room.loaded ? room.cup.auction : null;
    if (lot == null) return null;
    if (lot.paused) return 'Paused';
    final player = lot.phase == 'bidding' ? context.session.players[lot.player] : null;
    if (player == null) return 'Between two players';
    final price = lot.price ?? lot.nextBid;
    return price == null ? player.name : '${player.name}, ${shortMoney(price)}';
  }
}

class InboxPage extends StatefulWidget {
  const InboxPage({super.key});

  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  late final Session _session = context.session;
  var _messages = <Message>[];
  bool _loaded = false, _more = false;
  String? _error;

  /// The entry that is open, or null for the newest. An empty one: none.
  String? _chosen;

  @override
  void initState() {
    super.initState();
    _session.link.unread.addListener(_fresh);
    if (_session.api.held.last('/v1/inbox') case final Json known) _take(known);
    _load();
  }

  @override
  void dispose() {
    _session.link.unread.removeListener(_fresh);
    super.dispose();
  }

  // A new message counts one more; reading them here counts down to none.
  void _fresh() => _session.link.unread.value > 0 ? _load() : null;

  Future<void> _load({bool older = false}) async {
    try {
      await _ask(older: older, again: false);
    } on Exception catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _take(Json answer, {bool older = false}) {
    final got = [for (final m in answer['messages'] as List) Message(m)];
    _messages = older ? [..._messages, ...got] : got;
    _more = answer['more'];
    _loaded = true;
    _error = null;
  }

  Future<void> _ask({bool older = false, bool again = true}) async {
    final Json answer = await _session.api.get('/v1/inbox${older ? '?before=${_messages.last.id}' : ''}', again: again);
    if (!mounted) return;
    setState(() => _take(answer, older: older));
    if (answer['unread'] > 0) {
      await _session.api.call('PUT', '/v1/inbox/read', body: {});
      _session.link.unread.value = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = entriesOf(_messages), days = <String, List<Entry>>{};
    final shown = entries.any((e) => e.key == _chosen) || _chosen == '' ? _chosen : entries.firstOrNull?.key;
    for (final e in entries) {
      (days[dayText(context, e.last.at)] ??= []).add(e);
    }
    return ScenePage(
      title: 'Inbox',
      actions: [
        if (_messages.isNotEmpty) ...[
          IconButton.filled(
            style: IconButton.styleFrom(backgroundColor: Shade.box, foregroundColor: Shade.cream, fixedSize: const Size.square(48)),
            tooltip: 'Notifications',
            icon: const Icon(Icons.tune),
            onPressed: () => open<void>(context, const SettingsPage()).ignore(),
          ),
          IconButton.filled(
            style: IconButton.styleFrom(backgroundColor: Shade.box, foregroundColor: Shade.cream, fixedSize: const Size.square(48)),
            tooltip: 'Clear read',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: () => attempt(context, () async {
              await _session.api.call('DELETE', '/v1/inbox');
              await _load();
            }),
          ),
        ],
      ],
      body: Coast(
        'inbox',
        refresh: _ask,
        high: _Washed.height - 20,
        scene: (_, _) => const RepaintBoundary(
          child: SizedBox(
            height: _Washed.height,
            child: CustomPaint(painter: FarShore(Offset(92, 34), 22), foregroundPainter: _Washed()),
          ),
        ),
        // Room for the foot of the bottle.
        sand: const [SizedBox(height: 8)],
        rest: [
          if (Frame.around(context)?.mine case final mine?) _LiveNow(mine),
          if (!_loaded)
            _error == null ? const Loading.part('Loading your inbox', [Pale.match, Pale.list]) : Nothing.failed(_error!, again: _load)
          else if (_messages.isEmpty)
            Nothing(
              'No messages yet',
              'Invitations, trades and matches will show up here.',
              button: 'Notifications',
              go: () => open<void>(context, const SettingsPage()),
            ),
          for (final MapEntry(key: day, value: some) in days.entries)
            SandPart(day, [
              for (final e in some) ...[
                _Row(e, open: e.key == shown, last: e == some.last, () => setState(() => _chosen = e.key == shown ? '' : e.key)),
                if (e.key == shown) _Letter(e, key: ValueKey(e.key)),
              ],
            ]),
          if (_more)
            Padding(padding: const EdgeInsets.only(top: 16), child: Go('Show older messages', () => _load(older: true), primary: false)),
        ],
      ),
    );
  }
}

/// The way to the match, the cup or the people that an entry is about.
VoidCallback? _wayOf(BuildContext context, Entry e) {
  final Widget? page = switch ((e.match, e.cup)) {
    _ when e.last.kind == 'signUp' => const PeoplePage(),
    _ when e.last.kind == 'gloryClub' || e.last.kind == 'gloryMarket' => const GullyversePage(),
    (final match?, _) => MatchPage(match),
    (_, final cup?) => CupPage(CupLink(cup, e.of((m) => m.code))),
    _ => null,
  };
  return page == null ? null : () => open<void>(context, page).ignore();
}

IconData _iconOf(String kind) => switch (kind) {
  'signUp' || 'managerRemoved' || 'organiser' => Icons.groups,
  'matchTimes' || 'matchMoveAsked' || 'matchMoved' || 'matchMoveDeclined' || 'auctionPlanned' => Icons.timer,
  'outbid' => Icons.gavel,
  'signSquad' => Icons.edit,
  'leagueStarted' => Icons.flag,
  _ when kind.startsWith('match') => Icons.sports_cricket,
  _ when kind.startsWith('trade') => Icons.swap_horiz,
  _ when kind.startsWith('auction') => Icons.gavel,
  _ => Icons.emoji_events,
};

/// An entry that is open, below its row: the shirts it is about, how that stands now, and what to do. The words are there at
/// once, the rest when the match or the cup has answered.
class _Letter extends StatefulWidget {
  const _Letter(this.entry, {super.key});
  final Entry entry;

  @override
  State<_Letter> createState() => _LetterState();
}

typedef _Shown = ({String name, String jersey, String? emblem, String? score, String about});

class _LetterState extends State<_Letter> {
  var _shown = const <_Shown>[];

  /// The best of both sides of a match that is played or was.
  List<List<Feat>>? _best;

  /// What both teams of a trade give.
  List<(String, List<String>)>? _deal;
  List<(String, String)> _facts = const [];
  bool _waits = false, _gone = false, _night = false;

  static const _do = {
    'gloryClub': 'Open Glory',
    'gloryMarket': 'Open Glory',
    'matchInvite': 'Answer the invitation',
    'matchTurn': 'Take your turn',
    'matchResult': 'See the scorecard',
    'matchClosed': 'See the match',
    'matchTimes': 'See the times',
    'matchMoveAsked': 'Answer the request',
    'matchMoved': 'See the new time',
    'matchMoveDeclined': 'See your matches',
    'matchUnplayed': 'See your matches',
    'matchStuck': 'See the matches',
    'playoffMatch': 'See your match',
    'tradeOffered': 'Answer the offer',
    'tradeChanged': 'Answer the offer',
    'signSquad': 'Sign off your squad',
    'auctionStarted': 'Go to the auction',
    'auctionWaiting': 'Go to the auction',
    'outbid': 'Go to the auction',
    'auctionPlanned': 'Say if you can be there',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_Letter old) {
    super.didUpdateWidget(old);
    if (old.entry.last.id != widget.entry.last.id) _load();
  }

  Future<void> _load() async {
    final e = widget.entry, api = context.session.api, code = e.of((m) => m.code);
    if (e.match == null && e.cup == null) return;
    final path = e.match != null
        ? '/v1/matches/${e.match}'
        : '/v1/cups/${e.cup}${code == null ? '' : '?code=${Uri.encodeQueryComponent(code)}'}';
    List<_Shown> read(Json answer) => e.match != null ? _teams(Game(answer)) : _sides(answer);
    final Json? known = api.held.last(path);
    if (known != null) _shown = read(known);
    _waits = known == null;
    try {
      final shown = read(await api.get(path));
      if (mounted) setState(() => _shown = shown);
    } on Refused catch (refused) {
      _gone = refused.gone;
    } on NoAnswer {
      // The words tell enough.
    } finally {
      if (mounted) setState(() => _waits = false);
    }
  }

  List<_Shown> _teams(Game game) {
    final cards = (game.play?.cards ?? const <Innings>[]).take(2);
    _best = cards.isEmpty || game.teams.length < 2
        ? null
        : [
            for (final i in const [0, 1]) Played.bestOf(cards, i, most: 1),
          ];
    return [
      for (final (side, t) in game.teams.indexed)
        (
          name: t.name.isEmpty ? t.runner : t.name,
          about: [
            if (t.name.isNotEmpty) t.runner,
            if (cards.where((c) => c.batting == side).firstOrNull case final card?) '${oversText(card.balls)} overs',
          ].join(', '),
          jersey: t.jersey,
          emblem: null,
          score: switch (game.play?.cards.where((c) => c.batting == side).firstOrNull) {
            final card? => card.at(card.runs, card.wickets, tight: true),
            _ => null,
          },
        ),
    ];
  }

  /// The two of the match or of the trade, the champion, or your own team.
  List<_Shown> _sides(Json answer) {
    final e = widget.entry, cup = Cup(answer['state']);
    final int? own = answer['you']['team'];
    int? named(String? name) => cup.teams.where((t) => t.name == name).firstOrNull?.id;
    final fixture = cup.fixtures.where((f) => f.id == e.of((m) => m.fixture)).firstOrNull;
    final teams = fixture != null
        ? [fixture.home, fixture.away]
        : e.last.kind.startsWith('trade')
        ? [named(e.last.team), named(e.last.otherTeam) ?? own]
        : [e.last.kind == 'cupFinished' ? cup.champion ?? own : own];
    _night = fixture != null && !fixture.day;
    String timeOf(DateTime at) => when(context, at);
    _deal = e.last.kind.startsWith('trade') ? _dealOf(cup, You(answer['you']), named) : null;
    _facts = [
      ('Cup', cup.name),
      if (stageOf[cup.status] case (final stage, _)) ('Stage', stage),
      ('Teams', '${cup.teams.length} of ${cup.size}'),
      if (cup.organiser case final who?) ('Organiser', who.name),
      if (fixture?.startsAt case final at?) ('Match time', timeOf(at)),
      if (fixture?.askedFor case final at?) ('Asked for', timeOf(at)),
      if (cup.auctionAt case final at? when cup.status == 'open') ('Auction', timeOf(at)),
      if (cup.tradingEndsAt case final at? when cup.status == 'trading') ('Trading ends', timeOf(at)),
    ];
    return [
      for (final id in teams)
        if (cup.teams.where((t) => t.id == id).firstOrNull case final t?)
          (name: t.name, about: t.manager ?? 'Computer', jersey: t.jersey, emblem: t.emblem, score: null),
    ];
  }

  /// Of the last exchange of the two teams, or of the last offer between the reader and the team that wrote.
  List<(String, List<String>)>? _dealOf(Cup cup, You you, int? Function(String? name) named) {
    final m = widget.entry.last, team = named(m.team);
    if (team == null) return null;
    String head(int id) => id == you.team ? 'You give' : '${cup.team(id)?.name} give';
    if (m.kind == 'tradeDone') {
      final pair = {team, named(m.otherTeam)};
      final done = cup.trades.where((t) => pair.containsAll([t.from, t.to])).lastOrNull;
      return done == null ? null : [(head(done.from), done.gave), (head(done.to), done.got)];
    }
    final offers = [...you.trades.where((t) => t.from == team || t.to == team)]..sort((a, b) => b.id - a.id);
    final offer = offers.firstOrNull, terms = offer?.terms.lastOrNull;
    return offer == null || terms == null ? null : [(head(offer.from), terms.from), (head(offer.to), terms.to)];
  }

  Widget _fact(String name, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Text(name, style: seaText),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: seaText.copyWith(color: Shade.cream, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    ),
  );

  /// How what it is about stands now, and what came before it.
  List<Widget> _more(Entry e) => [
    if (_best case final best? when _shown.length == 2) ...[
      const SizedBox(height: 14),
      OnSand(
        child: BestOfBoth(null, [
          for (final s in _shown) (team: Team({'name': s.name}), jersey: s.jersey),
        ], best),
      ),
    ],
    if (_deal case final deal?)
      for (final (head, players) in deal) ...[
        const SizedBox(height: 14),
        Text(head, style: big(18, color: Shade.cream)),
        if (players.isEmpty) const Text('No players', style: seaText),
        for (final id in players)
          if (context.session.players[id] case final p?) _fact(p.name, '${roleText(p)}, ${p.nation}'),
      ],
    if (_facts.isNotEmpty) ...[const SizedBox(height: 12), for (final (name, value) in _facts) _fact(name, value)],
    if (e.letters.length > 1) ...[
      const SizedBox(height: 12),
      for (final m in e.letters.reversed)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(66),
                child: Text(timeText(context, m.at), style: seaText),
              ),
              Expanded(
                child: Text(m.title, style: seaText.copyWith(color: Shade.cream)),
              ),
            ],
          ),
        ),
    ],
  ];

  /// Lets whoever waits in at once, unless somebody has answered them already.
  Widget _signUp(String? name, VoidCallback all) {
    final others = FilledButton(
      style: second,
      onPressed: all,
      child: const Text('All sign-ups', textAlign: TextAlign.center),
    );
    Widget words(String text) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(text, style: seaText),
        others,
      ],
    );
    return Fetch(signUpsPath, instead: (_, error) => words(error ?? 'Loading the sign-up'), (context, answer, _) {
      final found = (answer['signUps'] as List).cast<Json>().where((s) => s['name'] == name).firstOrNull;
      return found == null
          ? words('Already answered')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _fact('Name', found['name']),
                if (DateTime.tryParse(found['createdAt'] ?? '')?.toLocal() case final at?) _fact('Signed up', when(context, at)),
                const SizedBox(height: 10),
                Abreast([
                  // By the card's own context: this part is another one as soon as it is done.
                  Go('Approve', () => approve(this.context, found)),
                  others,
                ]),
              ],
            );
    });
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry, m = e.last, result = m.kind == 'matchResult', way = _gone ? null : _wayOf(context, e);
    final two = _shown.length == 2, large = largeText(context);
    final pair = two || _waits && (e.match ?? e.of((m) => m.fixture)) != null;
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 10),
      child: StageCard(
        [for (final s in _shown) (s.jersey, s.emblem)],
        _night,
        [
          if (pair)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  for (var i = 0; i < 2; i++)
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            two ? _shown[i].name : '',
                            textAlign: TextAlign.center,
                            style: big(large ? 15 : 18, color: Shade.cream),
                          ),
                          Text(two ? _shown[i].about : '', textAlign: TextAlign.center, style: seaText),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          Text(result ? m.body : m.title, style: big(large ? 22 : 26, color: Shade.cream)),
          const SizedBox(height: 4),
          if (!result) Text(inLocal(context, m.body, m.named), style: seaText.copyWith(fontSize: 16)),
          Text(when(context, m.at), style: seaText),
          if (_gone) const Text('There is nothing more to see of it.', style: seaText),
          if (way != null) ...[
            const SizedBox(height: 12),
            if (m.kind == 'signUp')
              _signUp(m.who, way)
            else
              Give(
                FilledButton(
                  onPressed: way,
                  child: Text(_do[m.kind] ?? (e.match != null ? 'Go to the match' : 'See the cup'), textAlign: TextAlign.center),
                ),
              ),
          ],
          if (!_gone) ..._more(e),
        ],
        size: 0.74,
        wicket: _shown.isEmpty && !_waits ? Wicket(Shade.night ? Shade.sand : Shade.gold, down: _gone) : null,
        signs: [
          if (_shown.any((s) => s.score != null))
            for (final s in _shown) s.score == null ? null : Sign(s.score!),
        ],
      ),
    );
  }
}

/// An entry of the list, with the rival's shirt and how it ended where the messages tell it.
class _Row extends StatelessWidget {
  const _Row(this.entry, this.tap, {required this.open, required this.last});
  final Entry entry;

  /// Opens it below the row, or closes it.
  final VoidCallback tap;
  final bool open, last;

  @override
  Widget build(BuildContext context) {
    final e = entry, m = e.last;
    final title = Text(e.title, style: bold.copyWith(fontSize: 16, fontWeight: e.read ? FontWeight.w600 : FontWeight.w700));
    final time = Text(timeText(context, m.at), style: TextStyle(fontSize: 13, color: Shade.ink));
    return SandLine(
      onTap: tap,
      fresh: !e.read,
      last: last || open,
      child: Semantics(
        expanded: open,
        label: e.read ? null : 'New',
        child: Row(
          spacing: 12,
          children: [
            _lead(e),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  if (largeText(context)) ...[
                    title,
                    time,
                  ] else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      spacing: 8,
                      children: [
                        Expanded(child: title),
                        time,
                      ],
                    ),
                  Text(e.about == m.body ? inLocal(context, m.body, m.named) : e.about, style: sandText),
                ],
              ),
            ),
            Icon(open ? Icons.expand_less : Icons.expand_more, color: Shade.onSand),
          ],
        ),
      ),
    );
  }

  Widget _lead(Entry e) {
    final jersey = e.of((m) => m.jersey), won = e.of((m) => m.won);
    if (jersey == null) return Disc(Icon(_iconOf(e.last.kind)));
    return ExcludeSemantics(
      child: SizedBox(
        width: 36,
        height: 44,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Shirt(jersey, null, size: 42),
            if (won != null) Positioned(right: -4, bottom: 0, child: LastResults([won ? 'W' : 'L'])),
          ],
        ),
      ),
    );
  }
}

/// A message in a bottle, half in the sand.
class _Washed extends CustomPainter {
  const _Washed();

  static const height = 84.0;

  static final _glass = Path()
    ..moveTo(-22, -34)
    ..quadraticBezierTo(-22, -46, -9, -52)
    ..lineTo(-9, -72)
    ..lineTo(9, -72)
    ..lineTo(9, -52)
    ..quadraticBezierTo(22, -46, 22, -34)
    ..lineTo(22, 34)
    ..quadraticBezierTo(22, 42, 14, 42)
    ..lineTo(-14, 42)
    ..quadraticBezierTo(-22, 42, -22, 34)
    ..close();
  static final _words = Path()
    ..moveTo(-6, -20)
    ..lineTo(6, -20)
    ..moveTo(-6, -11)
    ..lineTo(6, -11)
    ..moveTo(-6, -2)
    ..lineTo(3, -2);

  @override
  void paint(Canvas canvas, Size size) {
    Paint line(Color color, double wide) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = wide
      ..strokeCap = StrokeCap.round;
    canvas
      ..translate(size.width * 290 / 390, size.height - 16)
      ..save()
      ..scale(0.74)
      ..rotate(0.42)
      ..drawPath(_glass, Paint()..color = const Color(0xb8cdeef0))
      ..drawRRect(RRect.fromLTRBR(-10, -84, 10, -69, const Radius.circular(3)), Paint()..color = const Color(0xff7a3a55))
      ..drawRRect(RRect.fromLTRBR(-11, -30, 11, 28, const Radius.circular(4)), Paint()..color = Shade.cream)
      ..drawPath(_words, line(Shade.dark, 2.4))
      ..drawLine(const Offset(-16, -30), const Offset(-16, 24), line(const Color(0xccffffff), 3))
      ..restore();
  }

  @override
  bool shouldRepaint(_Washed old) => false;
}
