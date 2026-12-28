/// A short replay of confirmed turning points in a completed match.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'as_it_was.dart';
import 'ball_view.dart';
import 'game.dart';
import 'match_room.dart';
import 'scene.dart';
import 'session.dart';
import 'sounds.dart';
import 'theme.dart';
import 'voice_cache.dart';
import 'widgets.dart';

typedef HighlightClip = ({Event event, String title, int duration, int priority});

List<HighlightClip> highlightClips(List<Event> events) {
  final clips = <HighlightClip>[];
  for (final event in events) {
    if ((event.part('inningsEnd')?['target'] as int? ?? 0) > 0) {
      clips.add((event: event, title: 'Innings break', duration: 5000, priority: 0));
      continue;
    }
    final ball = event.ball;
    if (ball == null) continue;
    final mark = event.reached;
    final title = [
      if (ball.out != null) 'Wicket',
      if (mark != null) mark.mark == 100 ? 'Century' : 'Half-century',
      if (ball.boundary == 6) 'Six' else if (ball.boundary == 4) 'Four',
    ].join(' · ');
    if (title.isEmpty) continue;
    final priority = mark != null
        ? 0
        : ball.out != null
        ? 1
        : ball.boundary == 6
        ? 2
        : 3;
    clips.add((event: event, title: title, duration: event.takes.clamp(4000, 6500), priority: priority));
  }
  clips.sort((a, b) {
    final priority = a.priority.compareTo(b.priority);
    return priority == 0 ? a.event.number.compareTo(b.event.number) : priority;
  });
  var remaining = 300000;
  return clips.where((clip) {
    if (clip.duration > remaining) return false;
    remaining -= clip.duration;
    return true;
  }).toList()..sort((a, b) => a.event.number.compareTo(b.event.number));
}

class MatchHighlights extends StatefulWidget {
  const MatchHighlights(this.room, {super.key});
  final MatchRoom room;

  @override
  State<MatchHighlights> createState() => _MatchHighlightsState();
}

class _MatchHighlightsState extends State<MatchHighlights> {
  List<HighlightClip>? _clips;
  bool _failed = false;
  bool _fullScreen = false, _commentary = true;
  int _index = 0;
  String? _caption;
  Timer? _timer, _voiceTimer;
  late final Session _session;
  final _picture = GlobalKey();
  MatchRoom get _room => widget.room;

  @override
  void initState() {
    super.initState();
    _session = context.session;
    _session.prepareVoices();
    _load();
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    try {
      await _room.history();
      if (!mounted) return;
      _clips = highlightClips(_room.events);
      _play(0);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  /// Null for a break, for a ball without a picture and after the last one.
  Event? _ballOf(int index) {
    final clip = _clips?.elementAtOrNull(index), ball = clip?.event.ball;
    return ball == null || !wasFilmed(ball) ? null : Event({...clip!.event.j, 'takes': clip.duration, 'ball': placed(ball, _room.game)});
  }

  void _play(int index) {
    _timer?.cancel();
    _stopVoice();
    setState(() {
      _index = index;
      _caption = null;
    });
    final clip = _clips?.elementAtOrNull(index);
    _room.replay(_ballOf(index), _ballOf(index + 1));
    if (clip != null) {
      if (_commentary) _queueCommentary(clip);
      _timer = Timer(Duration(milliseconds: clip.duration), () => _play(index + 1));
    }
  }

  void _stopVoice() {
    _voiceTimer?.cancel();
    _session.voices.stop();
  }

  void _queueCommentary(HighlightClip clip) {
    final event = clip.event, ball = event.ball, film = _room.again;
    final broadcast = event.part('broadcast');
    final recorded = [
      event.part('voice'),
      ...?broadcast?['turns'] as List?,
      ...?broadcast?['outcome'] as List?,
    ].map(VoiceLine.read).nonNulls.firstOrNull;
    final innings = event.part('inningsEnd');
    final text = recorded?.text ?? broadcast?['call'] as String? ?? (innings == null ? ball?.result : _breakText(innings));
    final wait = film == null
        ? 0
        : ball?.review != null
        ? film.settles
        : film.runUp + 350;
    _voiceTimer = Timer(Duration(milliseconds: wait), () {
      if (!mounted || !_commentary || (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) != AppLifecycleState.resumed) {
        return;
      }
      if (_session.settings['commentarySubtitles'] != false) setState(() => _caption = text);
      if (recorded != null && _session.hears(SoundGroup.voices)) _session.voices.play(recorded.clip).ignore();
    });
  }

  String _breakText(Map<String, dynamic> innings) =>
      '${_room.game.name(innings['batting'])} ${innings['runs']}/${innings['wickets']} · Target ${innings['target']}';

  Widget _recap(Event event, Map<String, dynamic> innings) {
    final card = _room.game.play?.cards.elementAtOrNull(event.innings);
    final batters = (card?.bat ?? []).where((b) => b.balls > 0).toList()
      ..sort((a, b) => a.runs != b.runs ? b.runs - a.runs : a.balls - b.balls);
    final bowlers = (card?.bowl ?? []).where((b) => b.balls > 0).toList()
      ..sort((a, b) {
        final wickets = b.wickets.compareTo(a.wickets);
        final economy = (a.runs * b.balls).compareTo(b.runs * a.balls);
        return wickets != 0
            ? wickets
            : economy != 0
            ? economy
            : b.balls.compareTo(a.balls);
      });
    Widget figures(String title, Iterable<(String, String)> rows) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        for (final (id, figure) in rows)
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '${_session.players[id]?.name ?? id}\n'),
                TextSpan(
                  text: figure,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
      ],
    );
    return SandCard([
      Text(_breakText(innings), style: const TextStyle(fontWeight: FontWeight.w700)),
      Text('${oversText(innings['balls'])} overs'),
      const SizedBox(height: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Expanded(child: figures('Batting', batters.take(3).map((b) => (b.player, '${b.runs}${b.how == null ? '*' : ''} (${b.balls})')))),
          Expanded(child: figures('Bowling', bowlers.take(3).map((b) => (b.player, b.figures)))),
        ],
      ),
    ]);
  }

  Widget _ballCard(Ball ball, String title) {
    final metres = ball.boundary == 6 ? ball.track('carry').round() : 0;
    String name(String? id) => _session.players[id]?.name ?? id ?? '';
    return SandCard([
      Text(metres > 0 ? '$title, $metres m' : title, style: big(20, color: Shade.dark)),
      Text(ball.out == null ? '${name(ball.batter)} off ${name(ball.bowler)}' : outText(ball, name)),
      const SizedBox(height: 8),
      Text(
        '${_room.game.name(ball.batting)} ${ball.score}/${ball.wickets} · ${oversText(ball.balls)} overs',
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ]);
  }

  void _changeFullScreen(bool full) {
    setState(() => _fullScreen = full);
    SystemChrome.setEnabledSystemUIMode(full ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge).ignore();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _stopVoice();
    if (_fullScreen) SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge).ignore();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clips = _clips;
    final clip = clips?.elementAtOrNull(_index);
    final innings = clip?.event.part('inningsEnd'), ball = clip?.event.ball;
    final card = clip == null
        ? null
        : innings != null
        ? _recap(clip.event, innings)
        : ball != null && !wasFilmed(ball)
        ? _ballCard(ball, clip.title)
        : null;
    final picture = Center(
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: BallView(_room, key: _picture),
      ),
    );
    final body = DefaultTextStyle.merge(
      style: sandText,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (_failed)
            Blank('Highlights could not be loaded.', retry: _load)
          else if (clips == null)
            const Text('Loading highlights')
          else if (clips.isEmpty)
            const Text('This match has no highlights.')
          else if (clip == null)
            FilledButton(style: secondOnSand, onPressed: () => _play(0), child: const Text('Watch again'))
          else ...[
            Text('${clip.title} · ${_index + 1} of ${clips.length}'),
            if (card != null)
              if (_fullScreen) Flexible(child: SingleChildScrollView(child: card)) else card
            else if (_fullScreen)
              Expanded(child: picture)
            else
              picture,
            if (_caption case final caption?) Text(caption),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  style: secondOnSand,
                  onPressed: () {
                    _stopVoice();
                    setState(() {
                      _commentary = !_commentary;
                      _caption = null;
                    });
                  },
                  child: Text(_commentary ? 'Commentary on' : 'Commentary off'),
                ),
                FilledButton(style: secondOnSand, onPressed: () => _play(_index + 1), child: const Text('Next highlight')),
              ],
            ),
          ],
          if (clip != null || _fullScreen)
            FilledButton(
              style: secondOnSand,
              onPressed: () => _changeFullScreen(!_fullScreen),
              child: Text(_fullScreen ? 'Exit full screen' : 'Full screen'),
            ),
          if (!_fullScreen)
            FilledButton(style: secondOnSand, onPressed: () => Navigator.of(context).pop(), child: const Text('Back to scorecard')),
        ],
      ),
    );
    return PopScope<void>(
      canPop: !_fullScreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          if (_fullScreen) _changeFullScreen(false);
          return;
        }
        _timer?.cancel();
        _stopVoice();
        _room.replay();
      },
      child: _fullScreen
          ? Material(
              color: Shade.sand,
              child: SafeArea(
                child: Padding(padding: const EdgeInsets.all(12), child: body),
              ),
            )
          : ScenePage(
              title: 'Match highlights',
              about: _room.game.teams.map((team) => team.name).join(' v '),
              body: Beach(child: body),
            ),
    );
  }
}
