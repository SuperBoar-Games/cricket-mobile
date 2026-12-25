/// What a cup's watch link opens: its matches, for anyone, with or without an account.
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'api.dart' show Refused;
import 'cup_matches.dart' show NextMatch, byTime;
import 'fixtures.dart' show MatchRow;
import 'link.dart';
import 'match.dart';
import 'models.dart';
import 'room.dart';
import 'scene.dart';
import 'session.dart';
import 'widgets.dart';

class WatchPage extends StatefulWidget {
  const WatchPage(this.code, {super.key, @visibleForTesting this.link});
  final String code;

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
    }
    setState(() => _error = null);
  }

  @override
  void dispose() {
    _room?.dispose();
    _link?.dispose();
    super.dispose();
  }

  void _open(int match) => open<void>(context, MatchPage(match, link: _link, code: widget.code, cup: _cup!['cup'])).ignore();

  List<Widget> _matches(Room room) {
    final all = [...room.cup.fixtures.where((f) => f.match != null)]..sort(byTime);
    final live = [...all.where((f) => f.result == null && f.startedAt != null)], over = [...all.reversed.where((f) => f.result != null)];
    Widget card(List<Fixture> matches) => SandCard([for (final f in matches) MatchRow(room, f, watch: _open, last: f == matches.last)]);
    return [
      const SizedBox(height: 8),
      if (live.isNotEmpty) NextMatch(room, live.first, watch: _open),
      if (live.length > 1) ...[const SandHead('Also being played'), card(live.sublist(1))],
      if (over.isNotEmpty) ...[const SandHead('Results'), card(over)],
      if (live.isEmpty && over.isEmpty) const Nothing('No match has started yet', null),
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
        ? const Beach(child: Blank.loading())
        : ListenableBuilder(
            listenable: _room!,
            builder: (context, _) {
              final room = _room!;
              if (room.loaded) return SandList('watch', refresh: _ask, _matches(room));
              return Beach(
                child: room.error == null ? const Blank.loading() : Blank.failed(room.error!, gone: room.gone, again: _load),
              );
            },
          ),
  );
}
