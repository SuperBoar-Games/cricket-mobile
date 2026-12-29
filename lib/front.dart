/// The home page: a map with the mountain of Glory, the islands of Immortal and the island of your friends, and below it the
/// one thing that is most urgent.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'cup.dart';
import 'frame.dart';
import 'franchise.dart';
import 'home.dart';
import 'immortal.dart';
import 'map.dart';
import 'mine.dart';
import 'models.dart';
import 'motion.dart';
import 'room.dart';
import 'seen.dart';
import 'session.dart';
import 'settings.dart';
import 'spotlight.dart';
import 'theme.dart';
import 'update.dart';
import 'ways.dart';
import 'widgets.dart';
import 'world.dart';

/// Something that waits, the most urgent with the lowest [rank]. [worn] is the shirt you wear there.
class _Now {
  const _Now(this.rank, this.title, this.about, [this.button, this.open, this.worn]) : sides = null, stand = null;

  /// A match being played: your side comes first.
  const _Now.match(this.sides, this.stand, this.open, this.worn) : rank = 0, title = '', about = null, button = 'Go to the match';
  final int rank;
  final String title;
  final String? about, button;
  final VoidCallback? open;
  final (String, String)? worn;
  final List<({String name, int side})>? sides;
  final Stand? stand;
}

class FrontPage extends StatefulWidget {
  const FrontPage({super.key});

  @override
  State<FrontPage> createState() => _FrontPageState();
}

class _FrontPageState extends State<FrontPage> with Asks {
  late final Mine _mine = Frame.of(context)!.mine..addListener(_note);

  @override
  Future<void> load() => _mine.load();
  @override
  bool get failed => _mine.error != null;

  int _visit = -1;

  /// What the map showed when it was open before, for the same person.
  Json? _before;
  bool _noted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visit = Visit.of(context);
    if (visit == _visit) return;
    _visit = visit;
    WidgetsBinding.instance.addPostFrameCallback((_) => _spot.currentState?.home());
  }

  final _spot = GlobalKey<SpotlightState>();

  /// Looks at [spot] while its page, which [go] opens at once, grows out of it.
  void _into(Spot spot, void Function((RRect, Color) from) go) {
    // Each way to play has a sound of its name.
    context.session.play(spot.$1.name);
    final light = _spot.currentState!, at = light.place(spot, onScreen: true)!;
    final from = RRect.fromRectAndRadius(at, const Radius.circular(24));
    light.look(spot);
    Turn.out(from, Shade.dark, () => go((from, Shade.dark)));
  }

  // Not removed again: the frame disposes both together.
  void _note() {
    final career = _mine.career, f = career?.franchise, s = _mine.session;
    if (f == null) return;
    final old = s.seen, own = old != null && old['user'] == s.user?.id;
    if (!_noted) _before = own ? old : null;
    _noted = true;
    final crowns = career!.crowns;
    if (own && old['division'] == f.division && (old['crowns'] as List).length == crowns.length) return;
    s.saw({'user': s.user?.id, 'division': f.division, 'crowns': crowns});
  }

  void _open(int cup, [Part? part]) => open<void>(context, CupPage(CupLink(cup), room: _mine.rooms[cup], part: part)).ignore();

  /// Opens what [go] leads to. Somebody without a franchise creates one first, and then [then] goes on from that page.
  void _play(String what, VoidCallback go, void Function(BuildContext page) then) {
    final world = _mine.world;
    if (_mine.career!.franchise != null || world == null) return go();
    final why = '$what is played with a franchise of your own.';
    open<void>(context, FranchisePage(world, (body) => _mine.act('PUT', 'franchise', body), why: why, then: then)).ignore();
  }

  void _verseAt(int part, String name, (RRect, Color) from) => _play(name, () => Frame.of(context)?.verse(part, from: from), (page) {
    Navigator.pop(page);
    Frame.of(context)?.verse(part);
  });

  /// Where a contest of theirs is on the island leads to it, else to the choice between the two ways to play.
  void _region(Region r, (RRect, Color) from) {
    final on = _mine.career!.running.where((t) => t.region == r.id).firstOrNull;
    on == null ? Frame.of(context)?.verse(1, from: from) : open<void>(context, RegionPage(on.contest, r.id)).ignore();
  }

  /// Whether a match or an auction of theirs is on.
  bool get _playing =>
      _mine.matches.any(Mine.isOn) ||
      _mine.yours.any((c) => c.status == 'auction') ||
      (_mine.career?.running ?? const []).any((t) => t.status == 'auction');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _mine,
    builder: (context, _) {
      final here = _mine.cups != null, error = _mine.error;
      return Scaffold(
        extendBodyBehindAppBar: true,
        extendBody: true,
        appBar: const Top('', clear: true),
        bottomNavigationBar: ListenableBuilder(
          listenable: _mine.bids,
          builder: (context, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (here && !_playing) NewVersion(() => Frame.of(context)?.show(const SettingsPage(updates: true))),
              _Bar(
                here
                    ? _first(context)
                    : error == null
                    ? const _Now(0, 'Opening your map', 'Your place, your crowns and your cups')
                    : _Now(0, 'Your map did not load', error, 'Try again', _mine.load),
              ),
            ],
          ),
        ),
        body: Pull(
          _mine.ask,
          child: Spotlight(key: _spot, child: here ? _map() : _blankMap()),
        ),
      );
    },
  );

  /// Before the server has answered: the lands as the menu knows them, without a word on how you stand. They open all the
  /// same, and their pages ask for themselves.
  WorldMap _blankMap() {
    void verse(int part, (RRect, Color) from) => Frame.of(context)?.verse(part, from: from);
    return WorldMap(
      title: appName,
      glory: 'Climb ten divisions',
      immortal: 'Eight crowns to win',
      regions: untouched,
      friendly: 'Gully Cups',
      teams: sampleTeams,
      onGlory: () => _into((Mode.glory, null), (from) => verse(0, from)),
      onImmortal: () => _into((Mode.immortal, null), (from) => verse(1, from)),
      onRegion: (i) => _into((Mode.immortal, i), (from) => verse(1, from)),
      onFriendly: () => _into((Mode.friendly, null), (from) => Frame.of(context)?.go(Place.friendly, from: from)),
    );
  }

  WorldMap _map() {
    final c = _mine.career!, f = c.franchise, regions = _mine.world?.regions ?? const <Region>[];
    final known = _before?['crowns'] as List?, ways = waysOf(context, _mine), cup = ways.cup;
    return WorldMap(
      title: f?.name ?? appName,
      glory: ways.glory,
      divisions: _mine.world?.divisions.length ?? 10,
      division: f?.division,
      from: _before?['division'],
      worn: f == null ? null : (f.jersey, f.emblem),
      immortal: ways.immortal,
      regions: [
        for (final r in regions)
          (
            id: r.id,
            name: r.name,
            won: c.crowns.contains(r.id),
            now: c.running.any((t) => t.region == r.id),
            fresh: known != null && !known.contains(r.id),
          ),
      ],
      friendly: ways.friendly,
      teams: ways.teams.isEmpty ? sampleTeams : ways.teams,
      notice: _mine.error,
      onGlory: () => _into((Mode.glory, null), (from) => _verseAt(0, 'Glory', from)),
      onImmortal: () => _into((Mode.immortal, null), (from) => Frame.of(context)?.verse(1, from: from)),
      onRegion: (i) => _into((Mode.immortal, i), (from) => _region(regions[i], from)),
      onFriendly: () =>
          _into((Mode.friendly, null), (from) => cup == null ? Frame.of(context)?.go(Place.friendly, from: from) : _open(cup.id)),
    );
  }

  Room? _room(int? cup) => _mine.followed.where((r) => r.id == cup).firstOrNull;

  // ---------- What waits ----------

  _Now _first(BuildContext context) {
    final c = _mine.career!, f = c.franchise, followed = _mine.followed;
    final now = [
      for (final m in _mine.matches)
        if (m['result'] == null) ?_match(m),
      for (final r in followed) ..._waiting(context, r),
      // An auction shows before the cup itself has come.
      for (final (id, name, status, Json? team) in [
        for (final t in c.running) (t.cup, t.name, t.status, f?.j),
        for (final c in _mine.yours) (c.id, c.name, c.status, c.team),
      ])
        if (status == 'auction' && !followed.any((r) => r.id == id))
          _Now(
            1,
            'The auction is on',
            name,
            'Bid now',
            () => _open(id, Part.auction),
            team == null ? null : (team['jersey'], team['emblem']),
          ),
      ?_next(context),
      if (f != null) ?_verse(c, f),
      _Now(
        9,
        f == null ? 'Your first match' : 'Play a quick match',
        'With a squad that is ready',
        'Play',
        () => Frame.of(context)?.go(Place.quick),
      ),
    ]..sort((a, b) => a.rank - b.rank);
    return now.first;
  }

  /// A match being played, an invitation to answer, or null while the other side has to answer yours.
  _Now? _match(Json m) {
    final friendly = m['cup'] == null, waiting = m['status'] == 'invited', invited = friendly && waiting;
    // In a cup the side says who is at home, not who came first.
    if (invited && m['side'] == 0 || m['status'] == 'finished' || m['status'] == 'closed') return null;
    final own = _room(m['cup'])?.own;
    if (Mine.isOn(m)) {
      final hosts = (name: m['host'] as String, side: 0), guests = (name: m['guest'] as String, side: 1);
      return _Now.match(
        m['side'] == 1 ? [guests, hosts] : [hosts, guests],
        _mine.scores[m['id']],
        () => openMatch(context, m['id']),
        own == null ? null : (own.jersey, own.emblem),
      );
    }
    return _Now(
      invited ? 2 : 1,
      invited ? '${m['host']} invites you' : 'Your match is ready',
      invited ? 'You have 24 hours to accept' : 'You against ${m[m['side'] == 1 ? 'host' : 'guest']}',
      invited ? 'See it' : 'Play',
      () => openMatch(context, m['id']),
      own == null ? null : (own.jersey, own.emblem),
    );
  }

  /// Your next match, when it waits for you and its time has come or comes within a day.
  _Now? _next(BuildContext context) {
    final m = _mine.toPlay?.where((m) => m.match == null && m.waitingFor == 'you' && m.startsAt != null).firstOrNull;
    if (m == null) return null;
    final at = m.startsAt!, left = at.millisecondsSinceEpoch - context.session.link.now;
    if (left > const Duration(days: 1).inMilliseconds) return null;
    return _Now(
      3,
      'Next: ${m.against}',
      left < 0 ? 'Was due ${whenMid(context, at)}' : when(context, at),
      'Open',
      () => _open(m.cup, Part.matches),
      (m.jersey, m.emblem),
    );
  }

  /// What the franchise can do itself, outside of its tournaments.
  _Now? _verse(Career c, Franchise f) {
    void go() => Frame.of(context)?.verse(0);
    final worn = (f.jersey, f.emblem);
    if (c.can('enterChampions')) return _Now(4, 'The Champions League is open to you', 'Your squad plays as it is', 'Register', go, worn);
    if (c.since != null) return _Now(6, 'Waiting for the draw', 'You can start at once with computer teams', 'Open', go, worn);
    if (!c.can('enterSeason')) return null;
    return _Now(4, 'Season ${f.season} is ready', 'Your squad carries over', 'Enter', go, worn);
  }

  List<_Now> _waiting(BuildContext context, Room room) {
    final cup = room.cup, you = room.you, own = room.own, worn = own == null ? null : (own.jersey, own.emblem);
    void go([Part? part]) => _open(room.id, part);
    _Now at(int rank, String title, String about, String button, [Part? part]) => _Now(rank, title, about, button, () => go(part), worn);
    return [
      if (cup.auction case final lot?) at(1, 'The auction is on', _bidding(lot) ?? cup.name, 'Bid now', Part.auction),
      if (cup.status == 'open' && own == null && you.can('join')) at(4, 'Register your team', cup.name, 'Register'),
      if (cup.status == 'open' && own != null && !own.ready && you.can('ready')) at(4, 'Say when you are ready', cup.name, 'Get ready'),
      if (cup.status == 'open' && (own?.ready ?? true) && you.can('startAuction'))
        at(2, 'Start the auction', '${cup.teams.where((t) => t.ready).length} of ${count(cup.teams.length, 'team')} are ready', 'Open'),
      if (you.can('signOff')) at(2, 'Sign off your squad', cup.name, 'Sign off', Part.home),
      for (final t in tasksOf(context, room, go)) _Now(5, t.title, t.about ?? cup.name, 'Open', t.open, worn),
    ];
  }

  String? _bidding(Lot lot) {
    final player = lot.phase == 'bidding' ? context.session.players[lot.player] : null;
    return player == null ? null : '${player.name}, ${shortMoney(lot.price ?? player.basePrice)}';
  }
}

/// A side of the match that is on, as a line of a scoreboard.
class _Side extends StatelessWidget {
  const _Side(this.name, {required this.own, required this.score, required this.bats});
  final String name;
  final String? score;
  final bool own, bats;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 8,
    children: [
      Expanded(
        child: Row(
          spacing: 8,
          children: [
            Flexible(
              child: Text(
                name,
                maxLines: largeText(context) ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: big(19, color: own ? Tone.onNight : Shade.onSea),
              ),
            ),
            if (own) const Tag('You', color: Chart.sand, ink: Shade.dark),
          ],
        ),
      ),
      if (score case final score?) Text(score, style: big(19, color: bats ? Chart.sand : Shade.onSea)),
    ],
  );
}

/// The one thing that is most urgent, always in reach at the bottom.
class _Bar extends StatelessWidget {
  const _Bar(this.now);
  final _Now now;

  @override
  Widget build(BuildContext context) {
    // The scoreboard needs the whole width.
    final large = largeText(context), below = large || now.sides != null;
    final button = switch (now.button) {
      final label? => Give(
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Chart.sand,
            foregroundColor: Shade.dark,
            minimumSize: const Size(48, 50),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          ),
          onPressed: now.open,
          child: Text(label, textAlign: TextAlign.center),
        ),
      ),
      _ => null,
    };
    final row = Row(
      spacing: 12,
      children: [
        if (now.worn case (final jersey, final emblem)?) Shirt(jersey, emblem, size: 48),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              if (now.sides case final sides?) ...[
                for (final s in sides)
                  _Side(s.name, own: s == sides.first, score: now.stand?.scores[s.side], bats: now.stand?.batting == s.side),
                if (now.stand == null) Text('Being played now', style: small.copyWith(color: Shade.onSea)),
              ] else
                Text(
                  now.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: big(21, color: Tone.onNight),
                ),
              if (now.about case final about?)
                Text(
                  about,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: small.copyWith(color: Shade.onSea),
                ),
            ],
          ),
        ),
        if (!below) ?button,
      ],
    );
    final bar = SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 12),
      child: Center(
        heightFactor: 1,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 560),
          margin: const EdgeInsets.symmetric(horizontal: 12),
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          decoration: card,
          child: below
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [row, ?button],
                )
              : row,
        ),
      ),
    );
    // Two long names in larger letters would leave a low phone no room for the map.
    final tight = now.rank == 0 && !large && MediaQuery.sizeOf(context).height < 700;
    return tight ? MediaQuery.withClampedTextScaling(maxScaleFactor: 1, child: bar) : bar;
  }
}
