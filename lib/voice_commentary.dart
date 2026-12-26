/// The six recorded Gully voices, played for settled live events.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'game.dart';
import 'match_room.dart';
import 'models.dart';
import 'session.dart';
import 'sounds.dart';

class CommentaryPanel {
  CommentaryPanel(this._panel, int match) {
    final voices = [for (final voice in _panel['voices'] as List) voice['id'] as String];
    for (var i = voices.length - 1; i > 0; i--) {
      final j = (_mix(match, 4109 + i) * (i + 1)).floor();
      final held = voices[i];
      voices[i] = voices[j];
      voices[j] = held;
    }
    final free = voices.take(_panel['panelSize'] as int).toList();
    for (final role in (_panel['roleOrder'] as List).cast<String>()) {
      final List<String> preferred = (_panel['rolePreferences'][role] as List).cast<String>();
      final first = preferred.where(free.contains).firstOrNull;
      _roles[role] = free.removeAt(first == null ? 0 : free.indexOf(first));
    }
  }

  final Json _panel;
  final _roles = <String, String>{};

  static double _mix(int seed, int salt) {
    var h = ((seed ^ ((salt * 0x9e3779b1) & 0xffffffff)) * 0x85ebca6b) & 0xffffffff;
    h = ((h ^ (h >>> 13)) * 0xc2b2ae35) & 0xffffffff;
    return ((h ^ (h >>> 16)) & 0xffffffff) / 0x100000000;
  }

  String? deliveryFile(Ball b, String? kind) {
    if (b.j['tracking']?['length'] is! num || b.j['tracking']?['speed'] is! num) return null;
    final pace = kind == null ? b.track('speed') > 29 : kind == 'fast' || kind == 'fast-medium';
    final l = b.track('length'), swing = b.track('swing').abs();
    final cue = b.j['plan'] == 'change of pace'
        ? 'paceOff'
        : pace && swing > .12 && swing > b.track('deviation').abs()
        ? 'swing'
        : l < 0
        ? null
        : l < (pace ? 2.5 : 1.5)
        ? 'yorker'
        : l < (pace ? 5 : 3.8)
        ? 'full'
        : l < (pace ? 7.2 : 5.8)
        ? 'good'
        : l < (pace ? 9 : 7)
        ? 'back'
        : 'short';
    final voice = _panel['deliveryVoices']?[cue];
    return voice != null && _roles.containsValue(voice) ? 'commentary/$voice-$cue' : null;
  }

  String? file(String cue) {
    final byCue = _panel['cueRoles'] as Json;
    final role = byCue.entries.where((e) => (e.value as List).contains(cue)).firstOrNull?.key ?? _panel['defaultRole'];
    final voice = _roles[role], clip = _panel['cueAliases'][cue] ?? cue;
    return voice == null ? null : 'commentary/$voice-$clip';
  }

  static Future<CommentaryPanel> load(int match) async =>
      CommentaryPanel(jsonDecode(await rootBundle.loadString('assets/sounds/commentary/panel.json')) as Json, match);
}

// The tracking axes are relative to the batter, with the off side positive.
double? _boundaryDirection(Ball ball) {
  if (ball.contact != 'bat' || ball.end.distance < 8) return null;
  return math.atan2(ball.end.dx, ball.end.dy) * 180 / math.pi;
}

String? spokenCue(Event e) {
  if (e.part('result') case final result?) {
    return result['kind'] == 'tied'
        ? 'tie'
        : result['winner'] == null
        ? 'noResult'
        : 'win';
  }
  if (e.part('timeout') != null) return 'timeout';
  if (e.part('inningsEnd') != null && e.innings.isEven) return 'interval';
  if (e.part('retired') != null) return 'wicket';
  final ball = e.ball;
  if (ball == null) return null;
  if (ball.out case final out?) {
    return switch (out['how']) {
      'caught' => 'caught',
      'bowled' => 'bowled',
      _ => 'wicket',
    };
  }
  if (e.reached case (:final mark, runs: _, balls: _)?) return mark == 100 ? 'hundred' : 'fifty';
  if (ball.noBalls > 0) return 'noBall';
  if (ball.wides > 0) return 'wide';
  if (ball.legByes > 0) return 'legBye';
  if (ball.byes > 0) return 'bye';
  if (ball.boundary != 0) {
    // Sometimes call where it went. Edges and missing tracking use the general call.
    final angle = e.number.isOdd ? _boundaryDirection(ball) : null;
    if (ball.boundary == 6) {
      if (angle != null) {
        if (angle.abs() <= 12) return 'sixStraight';
        if (angle >= 15 && angle <= 32) return 'sixLongOff';
        if (angle >= -58 && angle <= -39) return 'sixCowCorner';
      }
      return 'six';
    }
    if (angle != null && angle >= -104 && angle <= -74) return 'fourSquare';
    return e.number.isOdd ? 'fourAlt' : 'four';
  }
  return switch (ball.bat) {
    3 => 'three',
    2 => 'two',
    1 => e.number.isOdd ? 'singleAlt' : 'single',
    _ when ball.runs > 0 || e.number % 3 == 0 => null,
    _ when ball.shot == 'leave' => 'left',
    _ => e.number.isOdd ? 'dotAlt' : 'dot',
  };
}

class VoiceCommentary extends StatefulWidget {
  const VoiceCommentary(this.room, {super.key});
  final MatchRoom room;

  @override
  State<VoiceCommentary> createState() => _VoiceCommentaryState();
}

class _VoiceCommentaryState extends State<VoiceCommentary> with WidgetsBindingObserver {
  late final Session _session = context.session;
  CommentaryPanel? _panel;
  bool _on = false, _seen = false, _heardToss = false, _loading = false;
  int? _last;

  bool get _canSpeak =>
      _on &&
      _seen &&
      widget.room.again == null &&
      _session.hears(SoundGroup.matches) &&
      (WidgetsBinding.instance.lifecycleState == null || WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.room.moment.addListener(_moment);
    widget.room.addListener(_matchChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _seen = TickerMode.valuesOf(context).enabled;
    if (!_seen && _on) _session.stopCommentary();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _on) _session.stopCommentary();
  }

  void _say(String cue) {
    if (!_canSpeak) return;
    if (_panel?.file(cue) case final file?) _session.playCommentary(file);
  }

  void _moment() {
    final event = widget.room.moment.value;
    if (event == null || event.number == _last) return;
    _last = event.number;
    final b = event.ball;
    if (_canSpeak &&
        b != null &&
        b.j['review'] == null &&
        event.reached == null &&
        event.part('result') == null &&
        event.part('timeout') == null &&
        event.part('inningsEnd') == null) {
      final kind = widget.room.game.teams[1 - b.batting].styles[b.bowler]?['bowls']?['kind'] as String?;
      if (event.number % 6 == 0 &&
          b.j['tracking']?['length'] is num &&
          (b.out != null || b.boundary != 0 || b.j['legal'] == true && b.runs == 0)) {
        final file = _panel?.deliveryFile(b, kind);
        if (file != null && ['-yorker', '-short', '-paceOff'].any(file.endsWith)) {
          _session.playCommentary(file);
          return;
        }
      }
      if (b.out == null &&
          b.contact == 'bat' &&
          b.boundary == 0 &&
          b.j['legal'] == true &&
          b.shot == 'defend' &&
          event.number % 13 == 1 &&
          _panel?._roles.containsValue('rajeev') == true) {
        _session.playCommentary('commentary/rajeev-shotDefend');
        return;
      }
      final angle = _boundaryDirection(b);
      if (b.out == null &&
          b.shot == 'drive' &&
          b.boundary == 4 &&
          event.number % 3 != 0 &&
          angle != null &&
          angle >= 33 &&
          angle <= 64 &&
          _panel?._roles.containsValue('arjun') == true) {
        _session.playCommentary('commentary/arjun-shotCoverDrive');
        return;
      }
    }
    if (spokenCue(event) case final cue?) _say(cue);
  }

  void _matchChanged() {
    if (_on && widget.room.again != null) _session.stopCommentary();
    _toss();
  }

  void _toss() {
    final game = widget.room.game;
    if (_heardToss || !_canSpeak || _panel == null || game.tossChoice == null || game.status == 'finished') return;
    if (game.play?.cards.any((card) => card.deliveries > 0) ?? false) return;
    _heardToss = true;
    _say('toss');
  }

  void _soundChanged() {
    if (_on && !_session.hears(SoundGroup.matches)) _session.stopCommentary();
  }

  Future<void> _choose(bool on) async {
    if (on) {
      setState(() => _loading = true);
      try {
        _panel ??= await CommentaryPanel.load(widget.room.id);
      } catch (_) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      if (!mounted) return;
      _last = widget.room.moment.value?.number;
      _session.addListener(_soundChanged);
    } else {
      _session.removeListener(_soundChanged);
      _session.stopCommentary();
    }
    setState(() {
      _loading = false;
      _on = on;
    });
    if (on) _toss();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.room.moment.removeListener(_moment);
    widget.room.removeListener(_matchChanged);
    if (_on) {
      _session.removeListener(_soundChanged);
      _session.stopCommentary();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FilterChip(label: const Text('Voice commentary'), selected: _on, onSelected: _loading ? null : _choose);
}
