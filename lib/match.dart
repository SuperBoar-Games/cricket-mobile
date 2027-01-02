/// One match from the invitation to the report: waiting, toss, teams, play and result, as the server has it.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'api.dart' show newId;
import 'compare.dart';
import 'countdown.dart';
import 'cup.dart' show pitches;
import 'friendly.dart';
import 'game.dart';
import 'ground.dart';
import 'highlights.dart';
import 'inbox.dart';
import 'kept_team.dart';
import 'link.dart';
import 'live.dart';
import 'live_facts.dart';
import 'match_room.dart';
import 'models.dart';
import 'motion.dart';
import 'orders.dart';
import 'report.dart';
import 'scene.dart';
import 'scorecard.dart';
import 'sections.dart';
import 'seen.dart';
import 'session.dart';
import 'stumps.dart';
import 'team_sheet.dart';
import 'theme.dart';
import 'versus.dart' show BestOfBoth, Played;
import 'widgets.dart';

class MatchPage extends StatefulWidget {
  const MatchPage(this.match, {super.key, this.link, this.code, this.cup, this.invite});
  final int match;

  /// The connection, code and cup of a watch link.
  final Link? link;
  final String? code;
  final int? cup;

  /// The code of an invitation by link.
  final String? invite;

  @override
  State<MatchPage> createState() => _MatchPageState();
}

/// Hands on the address of the match on the website.
class _Share extends StatelessWidget {
  const _Share(this.room);
  final MatchRoom room;

  @override
  Widget build(BuildContext context) => ShareButton(
    '${room.api.base.resolve(room.code == null ? '/matches/${room.id}' : '/watch/${room.code}?match=${room.id}')}',
    'Match link copied.',
  );
}

class _MatchPageState extends State<MatchPage> {
  late final _session = context.session;
  late final _room = _plain ? _session.matches.enter('${widget.match}', _make) : _make();
  MatchRoom _make() =>
      MatchRoom(_session.api, widget.link ?? _session.link, widget.match, code: widget.code, cup: widget.cup, invite: widget.invite);

  /// Without any link, so that others who show this match share what is known of it.
  bool get _plain => widget.link == null && widget.code == null && widget.invite == null;

  /// The players of a cup may come later than the match.
  late final _news = Listenable.merge([_room, _session]);
  late final _awards = awardsOf(_room, () => mounted);

  /// The squad chosen while the invitation is open: its name, its jersey and its players.
  Json? _squad;

  /// Whether an invitation was accepted, so that the teams are to choose from.
  bool _choosing = false;

  /// The team the host set up while their link waits.
  Json? _sheet;

  /// Whoever saw the last ball stays on the ground until they ask for the report.
  bool _stays = false;

  @override
  void initState() {
    super.initState();
    _session.keepAwake(this, true);
    readKeptTeams().ignore();
    _room.moment.addListener(_ended);
  }

  void _ended() {
    final result = _room.moment.value?.part('result'), winner = result?['winner'], own = _room.game.own;
    if (result == null) return;
    _stays = mounted && seenNow(context);
    if (winner != null && own != null) _session.play(winner == own ? 'win' : 'loss');
  }

  @override
  void dispose() {
    _session.keepAwake(this, false);
    _room.moment.removeListener(_ended);
    _plain ? _session.matches.leave(_room) : _room.dispose();
    super.dispose();
  }

  /// While it is played the parts of the page listen for themselves.
  Object _frame() {
    if (!_room.loaded || _room.gone) return Object();
    final g = _room.game, over = g.status == 'finished';
    if (g.status != 'playing' && !(over && _stays && g.play != null)) return Object();
    return (g.status, g.j['teams'], _session.players, battingIn(g), g.you == null, g.play == null, _away(g), over ? _room.figures : null);
  }

  /// The sides that the assistant leads because their manager is away.
  static String _away(Game g) => [
    for (final (i, on) in g.assistant.indexed)
      if (on && !(i == g.own && g.you!.may('back'))) g.name(i),
  ].join(' and ');

  @override
  Widget build(BuildContext context) => Told(_news, _frame, (context) {
    Widget only(Widget blank) => ScenePage(
      title: 'Match',
      body: Beach(child: blank),
    );
    if (_room.error case final error? when _room.gone) {
      return only(Blank.broken(widget.invite == null ? error : 'This link no longer works. Ask for a new one.'));
    }
    if (_room.error case final error? when !_room.loaded) return only(Blank(error, retry: () => _session.link.catchUp(_room)));
    if (!_room.loaded) return only(const Loading('Loading the match', [Pale.table], scene: Meeting.height));
    final g = _room.game, known = _session.players;
    if (g.cup case final cup? when widget.code == null && known.isNotEmpty && !g.teams.every((t) => t.squad.every(known.containsKey))) {
      _session.meet(cup).ignore();
    }
    _session.called = callNames({
      for (final t in g.teams)
        for (final id in t.squad) id: ?known[id]?.name,
    });
    return switch (g.status) {
      'playing' => _play(g),
      'finished' => _stays && g.play != null ? _play(g) : _over(g),
      _ => _before(g),
    };
  });

  /// Nobody else may see an invitation, or a match that was closed.
  List<Widget> _actions(Game g) => [
    if (const {'toss', 'teams', 'playing', 'finished'}.contains(g.status)) _Share(_room),
    const InboxButton(),
  ];

  Widget _over(Game g) => ScenePage.parts(
    {
      'Scorecard': CardTab(
        _room,
        scene: ResultScene(g, highlights: _highlights(g)),
        said: [_Offline(_room.link), Verdict(g, _awards), ?_best(g), if (_best(g) != null) HowItWent(_room)],
      ),
      'Analysis': ReportTab(_room, _awards),
      'Commentary': CommentaryTab(_room),
      'Shots': ShotsTab(_room),
    },
    key: const ValueKey('over'),
    actions: _actions(g),
  );

  VoidCallback? _highlights(Game game) => !(game.play?.cards.any((card) => card.deliveries > 0) ?? false)
      ? null
      : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MatchHighlights(_room)));

  void _report() {
    _room.replay();
    setState(() => _stays = false);
  }

  Widget? _best(Game g) {
    final cards = (g.play?.cards ?? const <Innings>[]).take(2).where((c) => c.deliveries > 0);
    if (cards.isEmpty) return null;
    final order = [cards.first.batting, 1 - cards.first.batting];
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: BestOfBoth(
        'Best of both sides',
        [
          for (final side in order) (team: Team({'name': g.name(side)}), jersey: g.teams[side].jersey),
        ],
        [for (final side in order) Played.bestOf(cards, side)],
      ),
    );
  }

  // ---------- While it is played ----------

  Widget _play(Game g) {
    final batting = battingIn(g);
    final parts = <String, Widget>{
      for (final (i, (name, part)) in [
        ('Live', LiveTab(_room)),
        ('Scorecard', _told(() => CardTab(_room))),
        ('Commentary', _told(() => CommentaryTab(_room))),
        ('Shots', _told(() => ShotsTab(_room))),
      ].indexed)
        name: Kept(_InFront(i, part)),
    };
    return DefaultTabController(
      key: const ValueKey('play'),
      length: parts.length,
      child: ScenePage(
        title: g.name(batting),
        about: g.own == null
            ? 'Against ${g.name(1 - batting)}'
            : g.own == batting
            ? 'You bat against ${g.name(1 - batting)}'
            : 'You bowl for ${g.name(1 - batting)}',
        actions: _actions(g),
        bar: g.status == 'finished'
            ? NightBar(
                g.play?.result?.text(g) ?? 'The match is over',
                '${g.play!.cards.last.score}, ${countOvers(g.play!.cards.last.balls)}',
                button: 'Match report',
                onTap: _report,
              )
            : g.you == null || g.play == null
            ? null
            : Told(_room, () => (_room.figures, _room.game.j, _room.sending.length), (_) => Orders(_room)),
        foot: ColoredBox(color: Shade.sand),
        body: Builder(builder: (context) => _live(context, g, parts)),
      ),
    );
  }

  Widget _told(Widget Function() part) => Told(_room, () => _room.figures, (_) => part());

  /// The score and the names stay where they are, on the sky and at the edge of the sea, whatever is shown below them.
  Widget _live(BuildContext context, Game g, Map<String, Widget> parts) {
    final top = MediaQuery.paddingOf(context).top,
        score = scoreHeight(context),
        carded = g.status == 'finished' || g.you != null && g.play != null,
        away = _away(g);
    return Stack(
      fit: StackFit.expand,
      children: [
        // On a small phone the hills would stand behind the words of the score.
        RepaintBoundary(
          child: CustomPaint(painter: Sky(top + score, far: MediaQuery.sizeOf(context).height > 700)),
        ),
        Padding(
          padding: EdgeInsets.only(top: top),
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: score,
                  child: Align(alignment: Alignment.topCenter, child: _told(() => ScoreLine(_room))),
                ),
                OnSea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Offline(_room.link),
                      if (away.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                          child: Text(
                            'Manager away, the assistant leads $away',
                            textAlign: TextAlign.center,
                            style: seaText.copyWith(fontSize: 13),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                        child: NameBar(
                          [...parts.keys],
                          height: 46,
                          ground: BoxDecoration(color: Shade.box, borderRadius: BorderRadius.all(Radius.circular(14))),
                        ),
                      ),
                    ],
                  ),
                ),
                // The parts end above the card at the foot, so that all of what they show can be reached.
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: carded ? MediaQuery.paddingOf(context).bottom : 0),
                    child: MediaQuery.removePadding(
                      context: context,
                      removeTop: true,
                      removeBottom: carded,
                      child: TabBarView(children: [...parts.values]),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ---------- Before it ----------

  Widget _before(Game g) {
    final may = g.you?.may ?? (_) => false;
    return ScenePage(
      title: g.cup == null ? 'Quick match' : 'Match',
      actions: _actions(g),
      bar: _next(g),
      body: Coast(
        'before',
        refresh: null,
        high: Meeting.height - 20,
        scene: (_, _) => Meeting(
          [for (final (i, t) in g.teams.indexed) ((i == g.own ? _squad : null)?['jersey'] ?? t.jersey, t.computer)],
          clock: g.endsAt == null
              ? null
              : Countdown(
                  link: _room.link,
                  end: g.endsAt,
                  size: 144,
                  face: Face.sunset,
                  onSecond: (s) => s > 0 && s <= 3 ? _session.play('tick') : null,
                ),
        ),
        sand: [
          _Offline(_room.link),
          Opponents([
            for (final (i, t) in g.teams.indexed)
              (
                name: i == g.own && _squad != null
                    ? _squad!['name']
                    : t.name.isNotEmpty
                    ? t.name
                    : i == g.own
                    ? ''
                    : t.manager ?? 'Nobody yet',
                about: i == g.own ? 'You' : (t.name.isEmpty ? '' : t.runner),
                mark: g.ready.length > i && g.ready[i] ? const Judged('Ready', good: true) : null,
              ),
          ], between: g.status == 'toss' ? _Coin(heads: g.tossWinner == null || g.tossWinner == g.own) : null),
          const SizedBox(height: 18),
          AnimatedSwitcher(
            duration: Motion.still ? Duration.zero : Motion.long,
            child: Column(
              key: ValueKey(g.status),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: switch (g.status) {
                'invited' => _invited(g),
                'toss' => _toss(g),
                'teams' => _teams(g),
                _ => const <Widget>[],
              },
            ),
          ),
          if (g.day case final day? when const {'invited', 'toss', 'teams'}.contains(g.status)) ...[
            MatchFacts(g),
            SandPart(skyText(day['forecast']), [
              MatchGround(Ground({'name': 'The ground', 'shape': day['ground'], 'strips': const <Json>[]}), day['forecast'], const []),
            ]),
          ],
          if (may('withdraw') && g.status != 'invited') ...[const SizedBox(height: 18), Go('Cancel match', _leave, primary: false)],
          if (!const {'invited', 'toss', 'teams'}.contains(g.status))
            Nothing(
              'This match was closed',
              g.reason,
              button: g.cup == null ? 'New quick match' : null,
              go: () => Navigator.pushReplacement(context, Turn<void>((_) => const QuickPage())),
            ),
        ],
      ),
    );
  }

  Future<void> _leave() async {
    await _session.api.call('DELETE', '/v1/matches/${_room.id}');
    if (mounted) Navigator.pop(context);
  }

  /// What has to be done before the time is up, in reach of the thumb.
  Widget? _next(Game g) {
    final you = g.you;
    final buttons = switch (g.status) {
      'toss' when you?.may('toss') ?? false => [
        Go('Bat first', () => _room.act('toss', {'choice': 'bat'})),
        Go('Bowl first', () => _room.act('toss', {'choice': 'field'})),
      ],
      'teams' when you?.may('sheet') ?? false => [
        Go('I am ready', () => _room.act('sheet', {'sheet': you!.sheet})),
      ],
      _ => null,
    };
    return buttons == null
        ? null
        : Night(
            floats: true,
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [if (g.status == 'toss') const FootWords('Bat or bowl?', 'Without an answer your plan decides.'), Abreast(buttons)],
            ),
          );
  }

  void _change(Game g, Own you) => open<void>(
    context,
    TeamSheetPage(
      rival: g.name(1 - you.side),
      players: g.teams[you.side].squad,
      edge: g.edge,
      from: you.sheet,
      rivals: g.teams[1 - you.side].squad,
      impact: true,
      surge: true,
      clock: Countdown(link: _room.link, end: g.endsAt, size: 48, face: Face.disc),
      save: (context, sheet) async {
        await _room.act('sheet', {'sheet': sheet});
        if (context.mounted) say(context, 'Team saved');
        return true;
      },
    ),
  ).ignore();

  /// The team of the host, while nobody has opened their link yet.
  void _setUp(Game g, Own you) => open<void>(
    context,
    TeamSheetPage(
      rival: 'another manager',
      players: g.teams[you.side].squad,
      edge: g.edge,
      from: _sheet ?? you.sheet,
      done: 'Done',
      impact: true,
      surge: true,
      save: (context, sheet) async {
        if (!elevenReady(context, sheet)) return false;
        await _session.api.surely('/v1/matches/${_room.id}/actions', {
          'id': newId(),
          'turn': 0,
          'kind': 'sheet',
          'sheet': sheet,
        }, () => mounted);
        _sheet = sheet;
        if (context.mounted) say(context, 'Team saved');
        return true;
      },
    ),
  ).ignore();

  /// Whoever was invited sets up their eleven without a clock, and the match starts last.
  Future<void> _join(Game g, Json squad, Side rival) async {
    final players = (squad['players'] as List).cast<String>(), navigator = Navigator.of(context);
    final Json usual = squad['sheet'];
    var joined = false;
    await open<void>(
      context,
      TeamSheetPage(
        rival: rival.name,
        players: players,
        edge: g.edge,
        from: keptTeam(squad['id'], players) ?? usual,
        previous: usual,
        again: 'Back to usual',
        done: 'Start match',
        rivals: rival.squad,
        impact: true,
        surge: true,
        save: (context, sheet) async {
          if (!elevenReady(context, sheet)) return false;
          keepTeam(squad['id'], sheet);
          await _session.api.call(
            'POST',
            '/v1/matches/${_room.id}/accept',
            body: {'squad': squad['id'], 'sheet': sheetAgainst(sheet, rival.squad), 'code': ?widget.invite},
          );
          return joined = true;
        },
      ),
    );
    // The link is used up: from here on it is a match like any other.
    if (joined && widget.invite != null && mounted) {
      navigator.pushReplacement(Turn<void>((_) => MatchPage(widget.match))).ignore();
    }
  }

  List<Widget> _invited(Game g) {
    final own = g.own;
    final rival = g.teams[own == null ? 1 : 1 - own], who = rival.manager ?? rival.name;
    if (g.you?.may('accept') ?? false) {
      if (g.cup case final cup?) {
        return [
          _Say('$who is waiting for you', 'You play with the team you saved for this match.'),
          Go('Play this match', () => _session.api.call('POST', '/v1/cups/$cup/fixtures/${g.fixture}/match')),
        ];
      }
      if (own == 0) {
        return [
          _Say('$who is here', 'They accepted your invitation.'),
          Go('Start match', () => _session.api.call('POST', '/v1/matches/${_room.id}/accept', body: const {})),
          Go('Withdraw invitation', _leave, primary: false),
        ];
      }
      if (!_choosing) {
        return [
          _Say('$who invited you', 'Accept, then choose your team.'),
          Go('Accept', () async => setState(() => _choosing = true)),
          if (g.you!.may('withdraw')) Go('Decline', _leave, primary: false),
        ];
      }
      return [
        const _Say('Choose your team', 'Then set up your eleven.'),
        Fetch('/v1/matches/squads', loading: const Loading.part('Loading the teams', [Pale.cards]), (_, answer, _) {
          final free = [
            for (final s in (answer['squads'] as List).cast<Json>())
              if (s['name'] != rival.name) s,
          ];
          final chosen = _squad ?? free.first;
          if (_squad == null) {
            WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() => _squad ??= free.first) : null);
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              SquadShirts(free, chosen['id'], (id) => setState(() => _squad = free.firstWhere((s) => s['id'] == id))),
              Go('Set up your team', () => _join(g, chosen, rival)),
            ],
          );
        }),
      ];
    }
    if (g.you?.j['code'] case final String code) {
      final url = '${_session.api.base.resolve('/join/${_room.id}?code=$code')}';
      return [
        const _Say('Send this link', 'Whoever opens it first plays you. It works once, for one day.'),
        SandCard([SelectableText(url, maxLines: 1, style: sandText.copyWith(color: Shade.ink))]),
        Go('Share link', () async {
          if (!await _session.share(url) && mounted) copy(context, url, 'Link copied. Send it to your friend.');
        }),
        Go('Set up your team', () async => _setUp(g, g.you!), primary: false),
        if (g.you!.may('withdraw')) Go('Withdraw invitation', _leave, primary: false),
      ];
    }
    return [
      Nothing('Waiting for $who', 'They were told. The match begins when they join.'),
      if (g.you?.may('withdraw') ?? false) Go('Withdraw invitation', _leave, primary: false),
    ];
  }

  /// What rain took before the first ball.
  static String _late(Game g) {
    final num seconds = g.day?['delay']?['seconds'] ?? 0, overs = g.day?['delay']?['overs'] ?? 20;
    if (seconds == 0) return '';
    return 'Rain has delayed the start by ${count((seconds / 60).round(), 'minute')}. '
        '${overs < 20 ? 'Each side now has $overs overs.' : 'No overs are lost.'} ';
  }

  List<Widget> _toss(Game g) {
    final winner = g.tossWinner, mine = winner != null && winner == g.own;
    return [
      if (winner == null)
        _Say('The toss', '${_late(g)}The coin is in the air.')
      else
        _Say(
          mine ? 'You won the toss' : '${g.name(winner)} won the toss',
          _late(g) + (mine ? pitches[g.day?['pitch']]?.$2 ?? '' : 'They choose to bat or to bowl.'),
        ),
    ];
  }

  List<Widget> _teams(Game g) {
    final you = g.you, winner = g.tossWinner;
    final chose = winner == null
        ? null
        : '${winner == g.own ? 'You' : g.name(winner)} won the toss and chose to ${g.tossChoice == 'bat' ? 'bat' : 'bowl'}.';
    final eleven = ((you?.sheet?['xi'] as List?) ?? const []).cast<String>();
    return [
      _Say(
        you == null
            ? 'The teams get ready'
            : you.may('sheet')
            ? 'Check your team'
            : 'Waiting for ${g.name(1 - you.side)}',
        _late(g) + (chose ?? ''),
      ),
      if (you?.may('sheet') ?? false)
        FilledButton(style: secondOnSand, onPressed: () => _change(g, you!), child: const Text('Change team')),
      if (eleven.isNotEmpty) _Eleven(eleven, you!.sheet!['leaders'] ?? const <String, dynamic>{}),
    ];
  }
}

/// The part at [place] of the page, which stays as it is behind the others: nothing in it moves, sounds or is built while none of
/// it is seen.
class _InFront extends StatelessWidget {
  const _InFront(this.place, this.child);
  final int place;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final at = DefaultTabController.of(context).animation!;
    return AnimatedBuilder(
      animation: at,
      builder: (_, child) => TickerMode(enabled: (at.value - place).abs() < 1, child: child!),
      child: child,
    );
  }
}

class _Offline extends StatelessWidget {
  const _Offline(this.link);
  final Link link;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: link,
    builder: (_, _) => link.offline
        ? const Padding(padding: EdgeInsets.fromLTRB(12, 8, 12, 4), child: Notice('No connection. Trying again.', warn: true))
        : const SizedBox(width: double.infinity),
  );
}

class _Say extends StatelessWidget {
  const _Say(this.title, this.text);
  final String title, text;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 4,
    children: [
      Text(title, textAlign: TextAlign.center, style: big(27)),
      if (text.isNotEmpty) Text(text, textAlign: TextAlign.center, style: sandText.copyWith(fontSize: 15)),
    ],
  );
}

/// Both sides at the shore, with the time that is left as the sun between them.
class Meeting extends StatelessWidget {
  const Meeting(this.shirts, {super.key, this.clock});

  /// The jersey of each side, and whether the computer runs it.
  final List<(String, bool)> shirts;
  final Widget? clock;

  static const height = 162.0;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: CustomPaint(
      painter: FarShore(const Offset(195, height - 56), clock == null ? 54 : 0),
      child: Stack(
        children: [
          if (clock != null) Positioned(left: 0, right: 0, bottom: 20, child: Center(child: clock)),
          for (final (i, (jersey, computer)) in shirts.indexed)
            Positioned(
              left: i == 0 ? 18 : null,
              right: i == 1 ? 26 : null,
              bottom: 2,
              child: Shirt(jersey, null, size: 112, computer: computer),
            ),
        ],
      ),
    ),
  );
}

/// Whose shirts they are, below them, with something about each side.
class Opponents extends StatelessWidget {
  const Opponents(this.sides, {super.key, this.between});
  final List<({String name, String about, Widget? mark})> sides;
  final Widget? between;

  @override
  Widget build(BuildContext context) {
    Widget side(int i) {
      final (:name, :about, :mark) = sides[i];
      final align = i == 0 ? TextAlign.start : TextAlign.end;
      // Larger letters would break within a word.
      final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: between == null ? 1.6 : 1.4);
      return Expanded(
        child: Column(
          crossAxisAlignment: i == 0 ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          spacing: 2,
          children: [
            Text(name, textAlign: align, textScaler: scaler, style: big(20)),
            if (about.isNotEmpty)
              Text(
                about,
                textAlign: align,
                textScaler: scaler,
                style: sandText.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            if (mark != null) Padding(padding: const EdgeInsets.only(top: 4), child: mark),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [side(0), ?between, side(1)]),
    );
  }
}

/// Your own eleven in the order in which they bat.
class _Eleven extends StatelessWidget {
  const _Eleven(this.ids, this.leaders);
  final List<String> ids;
  final Json leaders;

  @override
  Widget build(BuildContext context) {
    final pool = context.session.players;
    return FigureTable('Batting order', columnsOf(atBat), [
      for (final (i, id) in ids.indexed)
        if (pool[id] case final p?)
          PlannedRow(
            p,
            i,
            last: false,
            about: [
              if (leaders['captain'] == id) 'Captain',
              if (leaders['vice'] == id) 'Vice-captain',
              if (leaders['keeper'] == id) 'Keeper',
              if (!leaders.containsValue(id)) p.nation,
            ].join(', '),
          ),
    ]);
  }
}

/// The coin, thrown once and caught heads up for the side that won.
class _Coin extends StatefulWidget {
  const _Coin({required this.heads});
  final bool heads;

  @override
  State<_Coin> createState() => _CoinState();
}

class _CoinState extends State<_Coin> with SingleTickerProviderStateMixin {
  // It lands when the sound says so.
  late final _throw = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300), value: Motion.still ? 1 : 0);

  @override
  void initState() {
    super.initState();
    if (Motion.still) return;
    context.session.play('toss');
    _throw.forward().ignore();
  }

  @override
  void dispose() {
    _throw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _throw,
    builder: (_, _) {
      final t = Curves.easeOut.transform(_throw.value);
      final angle = (1 - t) * 10 * pi, front = cos(angle) >= 0;
      return Transform.translate(
        offset: Offset(0, -90 * sin(pi * t)),
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.002)
            ..rotateX(angle),
          child: Container(
            width: 68,
            height: 68,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Shade.gold,
              border: Border.all(color: const Color(0xffb97a2a), width: 4),
            ),
            child: Transform.flip(
              flipY: !front,
              child: front == widget.heads ? const Mark(40) : const Art('Batter', size: 34, color: Shade.dark),
            ),
          ),
        ),
      );
    },
  );
}
