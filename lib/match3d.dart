/// The ball in 3D, drawn by a native library on a thread of its own into a texture. This only says which ball is on and when it
/// began; the flat view shows until the first picture is there, and again whenever the library stops.
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'game.dart';
import 'kit.dart';
import 'match_room.dart';
import 'session.dart';
import 'theme.dart';

const _channel = MethodChannel('cricket/match3d');

/// What the library says, in the order of android.cpp.
enum _Word { shown, slow, broken, level }

/// How good the pictures can be on this phone, found out while drawing; 0 is the flat view for as long as the app runs.
int _level = 3;

class Match3d extends StatefulWidget {
  const Match3d(this.room, this.flat, {super.key});
  final MatchRoom room;
  final Widget flat;

  @override
  State<Match3d> createState() => _Match3dState();
}

class _Match3dState extends State<Match3d> with WidgetsBindingObserver {
  int? _texture;
  bool _opening = false, _shown = false, _away = false, _covered = false;
  Size _pixels = Size.zero;
  Timer? _start, _resize;

  MatchRoom get _room => widget.room;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _room.film.addListener(_send);
    _channel.setMethodCallHandler(_said);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final covered = !TickerMode.valuesOf(context).enabled;
    if (covered == _covered) return;
    _covered = covered;
    _call('see', !covered);
    if (!covered) _send();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _away = state == .paused || state == .hidden || state == .detached;
    _away ? _close() : _want();
  }

  /// Opens the view a moment after the page was drawn, so that it takes nothing from the page's own first pictures.
  void _want() {
    if (_level == 0 || _away || _opening || _texture != null || _pixels.isEmpty) return;
    _start ??= Timer(const Duration(milliseconds: 250), _open);
  }

  Future<void> _open() async {
    _start = null;
    if (!mounted || _away || _texture != null) return;
    _opening = true;
    final size = _pixels;
    int? texture;
    try {
      texture = await _channel.invokeMethod<int>('open', {'width': size.width.round(), 'height': size.height.round(), 'level': _level});
    } on PlatformException catch (_) {
    } on MissingPluginException catch (_) {}
    _opening = false;
    if (texture == null) {
      _level = 0;
      return;
    }
    if (!mounted || _away) return _call('close');
    setState(() => _texture = texture);
    if (size != _pixels) _tellSize();
    if (_covered) _call('see', false);
    _send();
  }

  void _close() {
    _start?.cancel();
    _start = null;
    if (_texture == null) return;
    _call('close');
    if (mounted) {
      setState(() {
        _texture = null;
        _shown = false;
      });
    }
  }

  Future<void> _said(MethodCall call) async {
    final [int word, int number] = call.arguments as List;
    switch (_Word.values[word]) {
      case .shown:
        if (mounted && _texture != null) setState(() => _shown = true);
      case .slow || .broken:
        _level = 0;
        _close();
      case .level:
        _level = max(1, number);
    }
  }

  void _call(String method, [Object? arguments]) {
    if (_texture != null || method == 'close') _channel.invokeMethod<void>(method, arguments).ignore();
  }

  void _tellSize() => _call('size', {'width': _pixels.width.round(), 'height': _pixels.height.round()});

  void _sized(Size box) {
    // More than 2.5 pixels to a point cannot be seen at arm's length, but have to be drawn
    final pixels = box * min(2.5, MediaQuery.devicePixelRatioOf(context));
    if (pixels == _pixels || pixels.isEmpty) return;
    final first = _pixels.isEmpty;
    _pixels = pixels;
    if (first) return _want();
    _resize?.cancel();
    _resize = Timer(const Duration(milliseconds: 120), _tellSize);
  }

  void _send() {
    final film = _room.film.value;
    if (film == null || _texture == null || _covered) return;
    final now = _room.link.now, lasts = (film.event.at + film.event.takes - now) / 1000 + 1.5;
    _call('ball', {
      'numbers': numbersOf(film, _room.game, context.session),
      'seconds': film.seconds(now),
      'pace': film.pace,
      // One that is long over still shows how it ended
      'lasts': max(0.5, lasts),
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _room.film.removeListener(_send);
    _start?.cancel();
    _resize?.cancel();
    if (_texture != null) _call('close');
    _texture = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = Size(max(0, box.maxWidth - 24), box.maxHeight);
      _sized(size);
      return Stack(
        fit: StackFit.expand,
        children: [
          Offstage(offstage: _shown, child: widget.flat),
          if (_texture != null)
            Offstage(
              offstage: !_shown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Texture(textureId: _texture!),
                ),
              ),
            ),
        ],
      );
    },
  );
}

const _shots = ['leave', 'defend', 'work', 'drive', 'cut', 'pull', 'sweep', 'loft'];
const _contacts = ['none', 'bat', 'edge', 'pad'];
const _outs = [null, 'bowled', 'hit wicket', 'lbw', 'caught', 'stumped', 'run out'];
const _pitches = ['flat', 'dry', 'green', 'sporting'];

/// A ball as the library reads it: match3d/scene/app/delivery.cpp has the same order.
@visibleForTesting
Float32List numbersOf(Film film, Game game, Session session) {
  final b = film.event.ball!, day = game.day, sky = day?['forecast'], out = b.out?['how'];
  final side = game.play?.side(1 - b.batting), field = b.field;
  final hunter = b.out?['fielder'] ?? b.fielding['dropped'] ?? b.fielding['misfielded'] ?? b.fielding['stopped'];
  double t(String key) => switch (b.j['tracking']?[key]) {
    final num n => n.toDouble(),
    true => 1,
    _ => 0,
  };
  double flag(bool on) => on ? 1 : 0;
  double at(List<Object?> all, Object? one) => max(0, all.indexOf(one)).toDouble();
  final bats = jerseys[game.teams[b.batting].jersey] ?? jerseys['rhinos']!;
  var fields = jerseys[game.teams[1 - b.batting].jersey] ?? jerseys['nomads']!;
  // Two teams in nearly the same colour could not be told apart
  if (contrast(Color(bats.base), Color(fields.base)) < 1.25) {
    fields = (name: fields.name, base: fields.trim, trim: fields.base, text: fields.text, cuff: fields.cuff);
  }
  List<double> colour(int c) => [(c >> 16 & 255) / 255, (c >> 8 & 255) / 255, (c & 255) / 255];
  // Play goes on into the evening, about four minutes an over; in quarters, as new light means a stadium painted anew
  final hour = (((day?['start'] as num? ?? 19.5) + (b.over + (game.play?.cards.length ?? 1) * 20 - 20) * 4 / 60) * 4).round() / 4;
  final rope = day == null ? const <num>[] : game.edge;
  final numbers = [
    flag(session.players[b.batter]?.leftHanded ?? false),
    flag(session.players[b.bowler]?.spins ?? t('speed') < 27),
    flag(b.wides > 0),
    flag(b.noBalls > 0),
    at(_shots, b.shot),
    at(_contacts, b.contact),
    at(_outs, out),
    b.boundary.toDouble(),
    b.crossings.toDouble(),
    b.review == null ? 0.0 : (out != null ? 1.0 : 2.0),
    field.indexWhere((p) => p['player'] == hunter).toDouble(),
    (b.over * 6 + b.number).toDouble(),
    for (final key in const ['speed', 'pitched', 'swing', 'deviation', 'bounceX', 'bounceY', 'batX', 'batZ', 'stumpX', 'stumpZ']) t(key),
    for (final key in const ['exitSpeed', 'exitElevation', 'carry', 'peak', 'endX', 'endY', 'end', 'dead']) t(key),
    (film.settles - film.runUp) / 1000 / film.pace,
    for (final c in [bats.base, bats.trim, fields.base, fields.trim]) ...colour(c),
    hour.toDouble(),
    (sky?['cloud'] as num? ?? 0.2).toDouble(),
    flag(sky?['raining'] == true),
    at(_pitches, day?['pitch']),
    flag(b.over.isOdd),
    (rope.isEmpty ? 40 : rope.length).toDouble(),
    field.length.toDouble(),
    for (var i = 0; i < 10; i++) 0.0,
    if (rope.isEmpty)
      for (var i = 0; i < 40; i++) 68.0,
    for (final r in rope) r.toDouble(),
    for (final p in field) ...[
      (p['x'] as num).toDouble(),
      (p['y'] as num).toDouble(),
      p['player'] == b.bowler
          ? 2.0
          : p['player'] == side?['keeper']
          ? 1.0
          : 0.0,
    ],
  ];
  return Float32List.fromList(numbers);
}
