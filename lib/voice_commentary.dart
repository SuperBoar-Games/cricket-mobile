/// The server's own line and caption, after a ball has settled.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'match_room.dart';
import 'commentary_queue.dart';
import 'scene.dart';
import 'session.dart';
import 'voice_cache.dart';

class VoiceCommentary extends StatefulWidget {
  const VoiceCommentary(this.room, {super.key, this.child = const SizedBox.shrink()});
  final MatchRoom room;

  /// What stands in the place of the caption while nobody speaks.
  final Widget child;

  @override
  State<VoiceCommentary> createState() => _VoiceCommentaryState();
}

class _VoiceCommentaryState extends State<VoiceCommentary> with WidgetsBindingObserver {
  late final Session _session = context.session;
  VoiceLine? _caption;
  final _queue = CommentaryQueue();
  Timer? _end;
  Timer? _recordingEnd;
  Timer? _deadline;
  int? _eventNumber;
  var _turn = 0;
  var _recording = 0;
  var _visible = false;
  var _enabled = false;
  var _playing = false;
  var _audible = false;

  bool get _canPlay =>
      _enabled &&
      _visible &&
      widget.room.again == null &&
      (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) == AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.room.addListener(_roomChanged);
    widget.room.moment.addListener(_settled);
    widget.room.film.addListener(_deliveryStarted);
  }

  @override
  void didUpdateWidget(VoiceCommentary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.room == widget.room) return;
    _stop();
    oldWidget.room.removeListener(_roomChanged);
    oldWidget.room.moment.removeListener(_settled);
    oldWidget.room.film.removeListener(_deliveryStarted);
    widget.room.addListener(_roomChanged);
    widget.room.moment.addListener(_settled);
    widget.room.film.addListener(_deliveryStarted);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    final session = SessionScope.of(context);
    final enabled = session.hears(.voices) || session.settings['commentarySubtitles'] == true;
    if ((_visible && !visible) || (_enabled && !enabled) || (_audible && !session.hears(.voices))) _stop();
    _audible = session.hears(.voices);
    if (visible && enabled && (!_visible || !_enabled)) {
      _session.prepareVoices();
    }
    _visible = visible;
    _enabled = enabled;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _stop();
  }

  void _roomChanged() {
    if (widget.room.again != null) _stop();
  }

  void _deliveryStarted() {
    final current = _eventNumber;
    final next = widget.room.film.value?.event.number;
    if (current != null && next != null && next > current) _stop();
  }

  void _settled() {
    if (!_canPlay) return;
    final event = widget.room.moment.value;
    if (event == null) return;
    _eventNumber = event.number;
    _deadline?.cancel();
    final broadcast = CommentaryBroadcast.read(event.part('broadcast'));
    if (broadcast != null) {
      final remaining = broadcast.expires.millisecondsSinceEpoch - _session.link.now - 100;
      if (remaining <= 0) {
        _stop();
        return;
      }
      _deadline = Timer(Duration(milliseconds: remaining), _stop);
    }
    final record = broadcast?.outcome.where((turn) => turn.clip != null).firstOrNull;
    final line = record == null ? VoiceLine.read(event.part('voice')) : VoiceLine(record.clip!, record.speaker, record.text);
    if (_session.hears(.voices) && line != null && broadcast?.turns.any((turn) => turn.clip != null) != true) {
      final priority = broadcast?.priority ?? 4;
      if ((!_playing || priority <= 1) && (_session.settings['commentaryLight'] != true || broadcast == null || priority <= 1)) {
        _play(line, showCaption: broadcast == null).ignore();
      }
    }
    if (broadcast != null) {
      final settings = _session.settings;
      final omitted =
          (settings['commentaryExtended'] == false && broadcast.extended) ||
          (settings['commentaryLight'] == true && broadcast.priority > 1) ||
          (settings['commentaryLight'] != true &&
              settings['commentaryImmersive'] != true &&
              !broadcast.extended &&
              broadcast.priority == 4 &&
              event.number.isEven);
      final call = broadcast.call;
      final turns = [
        if (call != null) CommentaryTurn('', '', call, 3600, null),
        if (!omitted) ...broadcast.turns.where((turn) => turn.text != call),
      ];
      final next = _queue.push(
        CommentaryBroadcast(broadcast.priority, broadcast.expires, broadcast.extended, turns),
        DateTime.fromMillisecondsSinceEpoch(_session.link.now),
      );
      if (next != null) _show(next);
      return;
    }
  }

  void _show(CommentaryTurn? turn) {
    if (!mounted || !_canPlay) return;
    if (turn == null) {
      setState(() => _caption = null);
      return;
    }
    if (_session.settings['mute-${turn.speakerId}'] == true) {
      _show(_queue.take(DateTime.fromMillisecondsSinceEpoch(_session.link.now)));
      return;
    }
    final own = ++_turn;
    if (_session.settings['commentarySubtitles'] != false) {
      setState(() => _caption = VoiceLine(turn.clip ?? '', turn.speaker, turn.text));
    }
    void finish() {
      if (mounted && own == _turn) {
        if (turn.clip != null) _session.voices.stop();
        _show(_queue.take(DateTime.fromMillisecondsSinceEpoch(_session.link.now)));
      }
    }

    _end = Timer(Duration(milliseconds: turn.milliseconds), finish);
    if (_session.hears(.voices) && turn.clip != null) {
      _session.voices.play(turn.clip!).then((duration) {
        if (!mounted || own != _turn || duration == null) return;
        _end?.cancel();
        _end = Timer(Duration(milliseconds: duration), finish);
      });
    }
  }

  Future<void> _play(VoiceLine line, {required bool showCaption}) async {
    _recordingEnd?.cancel();
    final recording = ++_recording;
    _playing = true;
    final duration = await _session.voices.play(line.clip);
    if (!mounted || recording != _recording) return;
    if (!_canPlay || duration == null || duration <= 0) {
      _playing = false;
      return;
    }
    if (showCaption && _session.settings['commentarySubtitles'] != false) setState(() => _caption = line);
    _recordingEnd = Timer(Duration(milliseconds: duration), () {
      _playing = false;
      if (showCaption) setState(() => _caption = null);
    });
  }

  void _stop({bool rebuild = true}) {
    _turn++;
    _recording++;
    _queue.clear();
    _end?.cancel();
    _recordingEnd?.cancel();
    _deadline?.cancel();
    _eventNumber = null;
    _session.voices.stop();
    _playing = false;
    if (rebuild && _caption != null) setState(() => _caption = null);
  }

  @override
  void dispose() {
    _stop(rebuild: false);
    widget.room.removeListener(_roomChanged);
    widget.room.moment.removeListener(_settled);
    widget.room.film.removeListener(_deliveryStarted);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final caption = _caption;
    if (caption == null) return widget.child;
    return Semantics(
      liveRegion: true,
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(color: Shade.dark, borderRadius: nameGround.borderRadius),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: caption.speaker.isEmpty ? '' : '${caption.speaker}  ',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      TextSpan(text: caption.text),
                    ],
                  ),
                  style: seaText,
                ),
                TextButton(onPressed: () => _stop(), child: const Text("Skip commentary")),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
