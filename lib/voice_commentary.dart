/// The server's own line and caption, after a ball has settled.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'match_room.dart';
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
  Timer? _end;
  var _turn = 0;
  var _visible = false;
  var _enabled = false;
  var _playing = false;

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
  }

  @override
  void didUpdateWidget(VoiceCommentary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.room == widget.room) return;
    _stop();
    oldWidget.room.removeListener(_roomChanged);
    oldWidget.room.moment.removeListener(_settled);
    widget.room.addListener(_roomChanged);
    widget.room.moment.addListener(_settled);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    final enabled = SessionScope.of(context).hears(.voices);
    if ((_visible && !visible) || (_enabled && !enabled)) _stop();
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

  void _settled() {
    final line = VoiceLine.read(widget.room.moment.value?.part('voice'));
    if (_canPlay && line != null) _play(line).ignore();
  }

  Future<void> _play(VoiceLine line) async {
    _stop();
    final turn = _turn;
    _playing = true;
    final duration = await _session.voices.play(line.clip);
    if (!mounted || turn != _turn) return;
    if (!_canPlay || duration == null || duration <= 0) {
      _stop();
      return;
    }
    setState(() => _caption = line);
    _end = Timer(Duration(milliseconds: duration), () {
      _playing = false;
      setState(() => _caption = null);
    });
  }

  void _stop({bool rebuild = true}) {
    _turn++;
    _end?.cancel();
    if (_playing) _session.voices.stop();
    _playing = false;
    if (rebuild && _caption != null) setState(() => _caption = null);
  }

  @override
  void dispose() {
    _stop(rebuild: false);
    widget.room.removeListener(_roomChanged);
    widget.room.moment.removeListener(_settled);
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
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${caption.speaker}  ',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  TextSpan(text: caption.text),
                ],
              ),
              style: seaText,
            ),
          ),
        ),
      ),
    );
  }
}
