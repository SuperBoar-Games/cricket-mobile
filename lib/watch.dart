/// What a cup's watch link opens: its matches, for anyone, with or without an account.
library;

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'api.dart' show Refused;
import 'cup_matches.dart' show StageCard, byTime;
import 'fixtures.dart' show MatchRow, howOf, kitsOf, stageText;
import 'game.dart';
import 'link.dart';
import 'match.dart';
import 'models.dart';
import 'motion.dart';
import 'room.dart';
import 'scene.dart';
import 'session.dart';
import 'table.dart' show ShortTable;
import 'theme.dart';
import 'widgets.dart';

class WatchPage extends StatefulWidget {
  const WatchPage(this.code, {super.key, this.match, @visibleForTesting this.link});
  final String code;

  /// Opens on top of the cup at once.
  final int? match;

  /// In place of a connection of its own.
  final Link? link;

  @override
  State<WatchPage> createState() => _WatchPageState();
}

class _WatchPageState extends State<WatchPage> {
  late final Session _session = context.session;
  Link? _link;

  /// The cup itself comes over the connection of the link, as a spectator may see it.
  Room? _room;
  Json? _cup;
  String? _error;
  bool _gone = false;

  String get _key => 'cup=${_cup!['cup']}&code=${widget.code}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await _ask();
    } on Exception catch (e) {
      _fail('$e', gone: e is Refused && e.gone);
    }
  }

  void _fail(String error, {required bool gone}) {
    if (!mounted) return;
    setState(() {
      _error = error;
      _gone = gone;
    });
  }

  Future<void> _ask() async {
    final Json cup = await _session.api.call('GET', '/v1/watch/links/${widget.code}');
    if (!mounted) return;
    _cup = cup;
    await _session.watchPlayers('/v1/watch/players?$_key');
    if (!mounted) return;
    final base = _session.api.base;
    final link = _link ??=
        widget.link ??
        (Link(
          dial: () =>
              WebSocket.connect('${base.replace(scheme: base.scheme == 'https' ? 'wss' : 'ws', path: '/v1/watch/live', query: _key)}'),
          onEnded: () => _fail('This link no longer works. Ask the organiser for the new one.', gone: true),
        )..open());
    if (_room case final room?) {
      link.catchUp(room);
    } else {
      _room = Room(_session.api, link, cup['cup'], code: widget.code, me: 0);
      if (widget.match case final match?) _open(match);
    }
    setState(() => _error = null);
  }

  @override
  void dispose() {
    _room?.dispose();
    _link?.dispose();
    super.dispose();
  }

  static const _loading = Loading('Loading the matches', [Pale.match, Pale.list]);

  void _open(int match) => open<void>(context, MatchPage(match, link: _link, code: widget.code, cup: _cup!['cup'])).ignore();

  List<Widget> _matches(Room room) {
    final begun = [...room.cup.fixtures.where((f) => f.match != null)]..sort(byTime);
    final live = [...begun.where((f) => f.result == null && f.startedAt != null)],
        over = [...begun.reversed.where((f) => f.result != null)];
    final first = live.firstOrNull ?? over.firstOrNull;
    if (first == null) return const [Nothing('No match has started yet', 'They appear here once the first one begins.')];
    List<Widget> part(String title, Iterable<Fixture> matches) => [
      if (matches.isNotEmpty) ...[
        SandHead(title),
        SandCard([for (final f in matches) MatchRow(room, f, watch: _open, last: f == matches.last)]),
      ],
    ];
    return [
      const SizedBox(height: 8),
      _Now(room, first, widget.code, () => _open(first.match!), key: ValueKey(first.id)),
      ...part('Also being played', live.skip(1)),
      ...part(live.isEmpty ? 'Earlier results' : 'Results', live.isEmpty ? over.skip(1) : over),
      if (room.cup.table.isNotEmpty) ShortTable(room, leads: false),
    ];
  }

  @override
  Widget build(BuildContext context) => ScenePage(
    title: _cup?['name'] ?? 'Watch a cup',
    actions: const [],
    body: _error != null
        ? Beach(
            child: Blank.failed(_error!, gone: _gone, again: _load),
          )
        : _room == null
        ? const Beach(child: _loading)
        : ListenableBuilder(
            listenable: _room!,
            builder: (context, _) {
              final room = _room!;
              if (room.loaded) return SandList('watch', refresh: _ask, _matches(room));
              return Beach(
                child: room.error == null ? _loading : Blank.failed(room.error!, gone: room.gone, again: _load),
              );
            },
          ),
  );
}

/// The match that is being played with its score, or the last one that ended.
class _Now extends StatefulWidget {
  const _Now(this.room, this.fixture, this.code, this.go, {super.key});
  final Room room;
  final Fixture fixture;
  final String code;
  final VoidCallback go;

  @override
  State<_Now> createState() => _NowState();
}

class _NowState extends State<_Now> {
  Timer? _timer;
  Play? _play;

  bool get _live => widget.fixture.result == null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    if (!_live || !TickerMode.valuesOf(context).enabled) return;
    _ask().ignore();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _live ? _ask().ignore() : _timer?.cancel());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _ask() async {
    final Json answer = await widget.room.api.call('GET', '/v1/watch/matches/${widget.fixture.match}?code=${widget.code}');
    if (mounted) setState(() => _play = Game(answer).play);
  }

  (String, String) _score(int side) {
    if (widget.fixture.result case final r?) {
      if (!r.played) return ('', '');
      final [runs, overs] = r.side(side).split(' ');
      return (runs, '${overs.substring(1, overs.length - 1)} overs');
    }
    final card = _play?.cards.where((c) => c.batting == side).lastOrNull;
    return card != null ? (card.score, countOvers(card.balls)) : (_play == null ? '' : 'To bat', '');
  }

  @override
  Widget build(BuildContext context) {
    final cup = widget.room.cup, f = widget.fixture, r = f.result, kits = kitsOf(cup, f);
    final target = _play?.cards.lastOrNull?.target;
    final (title, about) = r == null
        ? ('Being played now', target == null ? stageText(f) : '${stageText(f)}, $target to win')
        : (cup.team(r.winner)?.name ?? 'No winner', howOf(cup, r, team: r.winner));
    return StageCard(
      [for (final k in kits) (k.jersey, k.team.emblem)],
      !f.day,
      [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [for (final (i, k) in kits.indexed) Expanded(child: _side(context, k.team.name, _score(i)))],
        ),
        const SizedBox(height: 14),
        if (r != null) Text('Latest result, ${stageText(f)}', textAlign: TextAlign.center, style: seaText),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(title, style: big(30, color: Shade.gold)),
        ),
        if (about.isNotEmpty)
          Text(
            about[0].toUpperCase() + about.substring(1),
            textAlign: TextAlign.center,
            style: seaText.copyWith(fontSize: 16, color: Shade.cream, fontWeight: FontWeight.w600),
          ),
        const SizedBox(height: 6),
        Text('${f.ground}\n${atGround(context, f.start)}', textAlign: TextAlign.center, style: seaText),
        const SizedBox(height: 14),
        Give(
          FilledButton(
            onPressed: widget.go,
            child: Text(r == null ? 'Watch the match' : 'See the match', textAlign: TextAlign.center),
          ),
        ),
      ],
    );
  }

  Widget _side(BuildContext context, String name, (String, String) score) {
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4);
    // The lines are there before the score is.
    String held(String text) => text.isEmpty ? '\u00a0' : text;
    return Column(
      children: [
        Text(
          name,
          textAlign: TextAlign.center,
          textScaler: scaler,
          style: big(21, color: Shade.cream),
        ),
        Text(
          held(score.$1),
          textScaler: scaler,
          style: big(28, color: Shade.gold),
        ),
        Text(held(score.$2), textScaler: scaler, style: seaText),
      ],
    );
  }
}
