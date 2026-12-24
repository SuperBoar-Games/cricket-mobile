/// What a cup's watch link opens: its matches, for anyone, with or without an account.
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'link.dart';
import 'match.dart';
import 'models.dart';
import 'pages.dart' show Nothing;
import 'scene.dart';
import 'session.dart';
import 'widgets.dart';

class WatchPage extends StatefulWidget {
  const WatchPage(this.code, {super.key});
  final String code;

  @override
  State<WatchPage> createState() => _WatchPageState();
}

class _WatchPageState extends State<WatchPage> {
  late final Session _session = context.session;
  Link? _link;
  Json? _cup;
  String? _error;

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
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _ask() async {
    final Json cup = await _session.api.call('GET', '/v1/watch/links/${widget.code}');
    if (!mounted) return;
    _cup = cup;
    await _session.watchPlayers('/v1/watch/players?$_key');
    if (!mounted) return;
    final base = _session.api.base;
    _link ??= Link(
      dial: () => WebSocket.connect('${base.replace(scheme: base.scheme == 'https' ? 'wss' : 'ws', path: '/v1/watch/live', query: _key)}'),
      onEnded: () => mounted ? setState(() => _error = 'This link no longer works. Ask the organiser for the new one.') : null,
    )..open();
    setState(() => _error = null);
  }

  @override
  void dispose() {
    _link?.dispose();
    super.dispose();
  }

  Future<void> _open(int match) async {
    await open<void>(context, MatchPage(match, link: _link, code: widget.code, cup: _cup!['cup']));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final matches = ((_cup?['matches'] as List?) ?? const []).cast<Json>();
    return ScenePage(
      title: _cup?['name'] ?? '',
      actions: const [],
      body: _error != null
          ? Beach(child: Blank(_error!, retry: _load))
          : _link == null
          ? const Beach(child: Blank.loading())
          : SandList('watch', refresh: _ask, [
              const SizedBox(height: 8),
              if (matches.isEmpty)
                const Nothing('No match has started yet', null)
              else
                SandCard([
                  for (final m in matches)
                    if (m['live'] ? const Tag('Live', color: Shade.dark, ink: Shade.gold) : const Text('Over', style: sandText)
                        case final Widget state)
                      SandRow(
                        '${m['home']} v ${m['away']}',
                        more: largeText(context) ? state : null,
                        end: largeText(context) ? null : state,
                        onTap: () => _open(m['match']),
                        last: m == matches.last,
                      ),
                ]),
            ]),
    );
  }
}
