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
import 'models.dart';
import 'places.dart';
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
  Timer? _start, _resize, _scene;

  /// The scene that is on, as [endedOf] has it, and whether there was one: the flat view shows then until the next ball.
  int _ended = 0;
  bool _rests = false;

  /// Until when rain stops play, as the library was last told; 0 without rain.
  int _rain = 0;

  /// Whether it was told that the rain falls: it may be over while the covers still lie.
  bool _fell = false;

  MatchRoom get _room => widget.room;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _room.shown.addListener(_next);
    _room.ahead.addListener(_soon);
    _room.addListener(_change);
    _channel.setMethodCallHandler(_said);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final covered = !TickerMode.valuesOf(context).enabled;
    if (covered == _covered) return;
    _covered = covered;
    if (!covered) _find();
    _see();
    if (!covered) _send();
  }

  void _see() => _call('see', !_covered && !_rests);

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
    _find();
    if (_covered || _rests) _see();
    _send();
    _soon();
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

  /// Another ball is in the picture, and with it any scene is over.
  void _next() {
    _scene?.cancel();
    final rested = _rests;
    if (_ended > 0 || rested) {
      setState(() {
        _ended = 0;
        _rests = false;
      });
    }
    _find();
    if (rested || _rests) _see();
    _send();
  }

  /// A break begins or ends without a new ball.
  void _change() {
    _stage();
    if (_ended > 0 || _rests) return;
    final rain = _rainUntil(_room.link.now);
    if (rain != _rain || rain > 0 && _falls != _fell) _send();
  }

  bool get _falls {
    final game = _room.game;
    return game.day?['forecast']?['raining'] == true || ((game.play?.j['conditions']?['rain'] as num?) ?? 0) > 0;
  }

  void _stage() {
    if (!_find()) return;
    _rests ? _see() : _send();
    _soon();
  }

  /// Whether a scene is on now or already over: after a wicket, an innings or the match. Who comes later joins it where it is.
  bool _find() {
    final film = _room.shown.value;
    if (film == null || _ended > 0 || _rests || _covered) return false;
    if (_room.again != null || MediaQuery.disableAnimationsOf(context)) return false;
    final ended = endedOf(film, _room.events, _room.game);
    if (ended == 0 && _room.game.play?.j['result'] == null) return false;
    final since = _room.link.now - film.event.at - film.event.takes, left = ended == 0 ? 0 : _sceneTakes(ended) - since;
    _scene?.cancel();
    if (since < 0) {
      _scene = Timer(Duration(milliseconds: -since), _stage);
      return false;
    }
    if (left > 0) _scene = Timer(Duration(milliseconds: left), _leave);
    setState(() => left > 0 ? _ended = ended : _rests = true);
    return true;
  }

  void _leave() {
    _scene?.cancel();
    if (mounted && _ended > 0) {
      setState(() {
        _ended = 0;
        _rests = true;
      });
      _see();
    }
  }

  /// What the library has to show next, as far as the server has told it: this ball's scene or the next ball. It plans that
  /// while the picture before it goes on, and shows nothing of it.
  void _soon() {
    if (_texture == null || _covered || MediaQuery.disableAnimationsOf(context)) return;
    final film = _room.film.value;
    final (event, stop) = _room.ahead.value;
    final ended = film == null || _ended > 0 || _rests ? 0 : endedOf(film, [?event], Game({'break': stop}));
    final next = ended > 0
        ? film
        : event?.ball == null
        ? null
        : Film(event!);
    if (next != null) _call('soon', numbersOf(next, _room.game, context.session, ended, _room.link.now));
  }

  int _rainUntil(int now) {
    final film = _room.shown.value;
    if (film == null || !_coveredAfter(film, _room.game, now)) return 0;
    return _room.game.endsAt?.millisecondsSinceEpoch ?? film.event.at + film.event.takes + 60000;
  }

  void _send() {
    final film = _room.shown.value;
    if (film == null || _texture == null || _covered || _rests) return;
    final now = _room.link.now, left = (film.event.at + film.event.takes - now) / 1000;
    final staged = _ended > 0, calm = MediaQuery.disableAnimationsOf(context);
    _rain = staged ? 0 : _rainUntil(now);
    _fell = _falls;
    // The scene is the same ball again, which goes on where it was over and at the clock's own pace
    _call('ball', {
      'numbers': numbersOf(film, _room.game, context.session, _ended, now),
      'seconds': staged
          ? film.seconds(film.event.at + film.event.takes) - left
          : _rain > 0
          ? (now - film.event.at) / 1000
          : film.seconds(now),
      'pace': staged || _rain > 0 ? 1.0 : film.pace,
      // Rain goes on until the next ball, a little after the end of the break, and those on the field stand about until then
      'lasts': max(
        0.5,
        staged
            ? left + _sceneTakes(_ended) / 1000
            : calm
            ? left + 1.5
            : _rain > 0
            ? (_rain - now) / 1000 + 3
            : 1e5,
      ),
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _room.shown.removeListener(_next);
    _room.ahead.removeListener(_soon);
    _room.removeListener(_change);
    _scene?.cancel();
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
          Offstage(offstage: _shown && !_rests, child: widget.flat),
          if (_texture != null)
            Offstage(
              offstage: !_shown || _rests,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Texture(textureId: _texture!),
                      ValueListenableBuilder(valueListenable: _room.shown, builder: (_, film, _) => _ReviewWords(_room, film)),
                      if (_ended > 0)
                        Semantics(
                          button: true,
                          label: 'Skip the scene',
                          child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _leave),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// The words of the third umpire over the picture: those of the flat view, at the same moments. The library draws the marks.
class _ReviewWords extends StatefulWidget {
  const _ReviewWords(this.room, this.film);
  final MatchRoom room;
  final Film? film;

  @override
  State<_ReviewWords> createState() => _ReviewWordsState();
}

class _ReviewWordsState extends State<_ReviewWords> {
  Played? _played;
  Timer? _often;
  Set<Finding> _seen = const {};

  /// Whether the ball comes from the right: the words are on the other side, or they would cover it.
  bool _fromRight = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _take();
  }

  @override
  void didUpdateWidget(_ReviewWords old) {
    super.didUpdateWidget(old);
    if (old.film != widget.film) _take();
  }

  void _take() {
    _often?.cancel();
    _played = null;
    _seen = const {};
    final film = widget.film, ball = film?.event.ball;
    if (film == null || ball?.review == null) return;
    final players = context.session.players, leftHanded = players[ball!.batter]?.leftHanded ?? false;
    final num bowls = ball.field.where((p) => p['player'] == ball.bowler).firstOrNull?['x'] ?? 0;
    _fromRight = bowls > 0 == leftHanded;
    _played = Played(
      Scene(
        ball,
        starts: film.seconds(film.event.at),
        settles: film.seconds(film.event.at + film.settles),
        ends: film.seconds(film.event.at + film.event.takes),
        wide: 160,
        keeper: widget.room.game.play?.side(1 - ball.batting)['keeper'],
        leftHanded: leftHanded,
        spins: players[ball.bowler]?.spins ?? false,
      ),
    );
    _often = Timer.periodic(const Duration(milliseconds: 60), (_) => _look());
  }

  void _look() {
    final film = widget.film!, now = widget.room.link.now, review = _played!.at(film.seconds(now)).review;
    final seen = {
      if (review != null && review.shows > 0.5)
        for (final m in review.marks)
          if (m.shows > 0.5) m.of,
    };
    if (!setEquals(seen, _seen)) setState(() => _seen = seen);
    if (now > film.event.at + film.event.takes) _often?.cancel();
  }

  @override
  void dispose() {
    _often?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // From the stumps down, as the marks lie in the picture. All have their places from the first on, so that none moves
    final marks = _seen.isEmpty ? const <Mark>[] : _played!.found.reversed;
    return Align(
      alignment: _fromRight ? Alignment.bottomLeft : Alignment.bottomRight,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            for (final m in marks)
              Opacity(
                opacity: _seen.contains(m.of) ? 1 : 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: Shade.dark, borderRadius: BorderRadius.circular(6)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        SizedBox.square(
                          dimension: 10,
                          child: DecoratedBox(
                            decoration: BoxDecoration(shape: .circle, color: m.against ? const Color(0xffe0483d) : Shade.cream),
                          ),
                        ),
                        Text(
                          m.text,
                          style: const TextStyle(fontSize: 13, height: 1.2, fontWeight: FontWeight.w600, color: Shade.cream),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

const _shots = ['leave', 'defend', 'work', 'drive', 'cut', 'pull', 'sweep', 'loft'];
const _contacts = ['none', 'bat', 'edge', 'pad'];
const _outs = [null, 'bowled', 'hit wicket', 'lbw', 'caught', 'stumped', 'run out'];
const _wides = [null, 'off', 'leg', 'over'];
const _asked = [null, 'lbw', 'edge', 'wide'];
const _pitches = ['flat', 'dry', 'green', 'sporting'];

/// How long the scene is by what was over, in milliseconds: the break after a wicket is 10 seconds, and the next ball comes a little
/// later.
int _sceneTakes(int ended) => ended == 5 ? 11500 : 7000;

/// What was over with a ball, from what happened [since]: 1 an innings, the match 2 won by the batters, 3 by the fielders, 4
/// tied; and 5 in the break after a wicket, which is the stop of the match.
@visibleForTesting
int endedOf(Film film, Iterable<Event> since, Game game) {
  final e = film.event, over = e.at + e.takes;
  if (game.stop == 'wicket' && e.ball?.out != null && (game.stopFrom!.millisecondsSinceEpoch - over).abs() < 1000) return 5;
  // Rain may end it much later than the ball
  final after = since.where((x) => x.number > e.number && x.at - over <= 1000);
  final result = after.map((x) => x.part('result')).nonNulls.lastOrNull;
  if (result == null) return after.any((x) => x.part('inningsEnd') != null) ? 1 : 0;
  if (result['winner'] == null) return result['kind'] == 'tied' ? 4 : 0;
  return result['winner'] == e.ball!.batting ? 2 : 3;
}

/// Whether the match stands still for rain with this ball over. One that is watched again is of a later time than the stop.
bool _coveredAfter(Film film, Game game, int? now) {
  if (game.stop != 'rain') return false;
  final from = DateTime.parse(game.j['break']['from']).millisecondsSinceEpoch;
  // Who comes in the middle has the stop before the ball that led to it is over
  return from >= film.event.at + film.event.takes && from <= (now ?? from);
}

/// A ball as the library reads it: match3d/scene/app/delivery.cpp has the same order.
@visibleForTesting
Float32List numbersOf(Film film, Game game, Session session, [int ended = 0, int? now]) {
  final b = film.event.ball!, day = game.day, sky = day?['forecast'], out = b.out?['how'];
  final side = game.play?.side(1 - b.batting), field = b.field;
  final fielding = b.fielding, told = fielding['droppedAt'] ?? fielding['misfieldedAt'];
  final hunter = b.out?['fielder'] ?? (told == null ? fielding['dropped'] ?? fielding['misfielded'] : null) ?? fielding['stopped'];
  double number(Object? v) => (v as num? ?? 0).toDouble();
  List<double> slip(String did) {
    final id = fielding[did], at = fielding['${did}At'];
    if (id == null || at == null) return const [-1, 0, 0, 0, 0];
    return [
      field.indexWhere((p) => p['player'] == id).toDouble(),
      for (final key in const ['x', 'y', 'z', 'seconds']) number(at[key]),
    ];
  }

  final broke = b.out?['brokenAt'], aim = broke ?? (b.boundary > 0 ? null : fielding['missedRunOutAt']);
  final wide = b.j['tracking']?['wide'], runs = number(b.j['bat']) + number(b.j['byes']) + number(b.j['legByes']) + max(0, b.wides - 1);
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
  final rope = day == null ? const <num>[] : game.edge;
  final covered = _coveredAfter(film, game, now);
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
    // A speed of 0 says that there is no ball: only then the library lays the covers
    covered ? 0.0 : t('speed'),
    for (final key in const ['pitched', 'swing', 'deviation', 'bounceX', 'bounceY', 'batX', 'batZ', 'stumpX', 'stumpZ']) t(key),
    for (final key in const ['exitSpeed', 'exitElevation', 'carry', 'peak', 'endX', 'endY', 'end', 'dead']) t(key),
    (film.settles - film.runUp) / 1000 / film.pace,
    for (final c in [bats.base, bats.trim, fields.base, fields.trim]) ...colour(c),
    // Of the match's own clock, which counts breaks and rain too
    (day?['start'] as num? ?? 19.5) + number(film.event.j['clock']) / 3600,
    (sky?['cloud'] as num? ?? 0.2).toDouble(),
    flag(sky?['raining'] == true),
    at(_pitches, day?['pitch']),
    flag(b.over.isOdd),
    (rope.isEmpty ? 40 : rope.length).toDouble(),
    field.length.toDouble(),
    ...slip('dropped'),
    ...slip('misfielded'),
    aim == null ? 0.0 : (aim['end'] == 'striker' ? 1.0 : 2.0) + (broke == null ? 2 : 0),
    number(aim?['seconds']),
    flag(fielding['direct'] == true),
    out != 'run out'
        ? 0.0
        : b.out?['batter'] == b.batter
        ? 1.0
        : 2.0,
    out == 'run out' ? runs + 1 : b.crossings.toDouble(),
    at(_wides, wide?['by']),
    number(wide?['x'] ?? wide?['z']),
    b.review == null ? 0.0 : at(_asked, b.j['appeal']?['for']),
    flag(b.j['review']?['out'] == true),
    flag(b.j['review']?['given'] == true),
    flag(b.j['review']?['umpiresCall'] == true),
    t('padX'),
    (film.event.takes - film.runUp) / 1000 / film.pace,
    ended.toDouble(),
    ..._ground(game, session, covered),
    // For the scoreboard, as it stood before the ball: the picture must not tell what is about to happen
    number(b.score - number(b.j['runs'])),
    number(b.wickets - (b.out == null ? 0 : 1)),
    b.over.toDouble(),
    b.number.toDouble(),
    switch (game.play?.cards.elementAtOrNull(film.event.innings)?.target) {
      final int target when target > 0 => target.toDouble(),
      _ => -1.0,
    },
    ..._match(game, b.batting),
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
    ..._who(b, game, session),
  ];
  return Float32List.fromList(numbers);
}

/// For who comes to see it: the match, its kind (1 friendly, 2 league, 3 knock-out, 4 final), and whether the side at home bats
/// (1) or fields (2).
List<double> _match(Game game, int batting) {
  final int? home = game.day?['home'];
  return [
    (game.j['match'] as num? ?? 0).toDouble(),
    switch (game.stage) {
      'final' => 4,
      'league' => 2,
      null => game.cup == null ? 1 : 2,
      _ => 3,
    },
    home == null || home < 0
        ? 0
        : home == batting
        ? 1
        : 2,
  ];
}

const _soils = ['mixed', 'red', 'black'];

/// What weather and play have done to the ground, in the order of match3d/scene/app/ground_state.hpp. Without the `square` of the
/// day, in friendly matches and older ones, the library makes the pitch look as one of its kind usually does.
List<double> _ground(Game game, Session session, bool covered) {
  final day = game.day, square = day?['square'], now = game.play?.j['conditions'], air = game.play?.j['air'] ?? day?['forecast'];
  final int? home = day?['home'];
  double number(Object? v, double otherwise) => (v as num?)?.toDouble() ?? otherwise;
  double soil(Object? one) => max(0, _soils.indexOf('$one')).toDouble();
  // Overs bowled from the end of the even overs by right arms and left arms, then from the other end. A spinner's feet mark the
  // ground less
  final overs = List.filled(4, 0.0);
  for (final card in game.play?.cards ?? const <Innings>[]) {
    for (final (over, told) in (card.j['overs'] as List? ?? const []).indexed) {
      final String bowler = told['bowler'] ?? '';
      if (bowler.isEmpty) continue;
      final left = game.teams[1 - card.batting].styles[bowler]?['bowls']?['arm'] == 'left';
      overs[over % 2 * 2 + (left ? 1 : 0)] += session.players[bowler]?.spins ?? false ? 0.4 : 1;
    }
  }
  return [
    for (final part in const ['wear', 'damp', 'outfield', 'ball', 'dew', 'rain']) number(now?[part], 0),
    number(now?['light'], -1),
    number(square?['grass'], -1),
    number(square?['cracks'], -1),
    soil(day?['soil']),
    number(square?['strip'], 0),
    for (var i = 0; i < 5; i++)
      if ((square?['strips'] as List?)?.elementAtOrNull(i) case final Map strip) ...[
        _pitches.indexOf('${strip['type']}').toDouble(),
        soil(strip['soil']),
        number(strip['condition'], 100),
      ] else ...const [-1, 0, 100],
    number(home == null ? null : game.teams[home].id, 0),
    number(air?['temperature'], 28),
    number(air?['humidity'], 0.6),
    ...overs,
    covered ? 1 : 0,
  ];
}

const _faces = ['oval', 'round', 'long', 'slim', 'soft', 'light', 'square', 'high', 'strong', 'rugged', 'sharp', 'aged', 'broad'];
const _brows = ['straight', 'thin', 'angled'];
const _hair = ['short', 'bald', 'crop', 'tousled', 'swept', 'curly', 'receding'];
const _beards = ['none', 'stubble', 'moustache', 'goatee', 'short', 'full', 'long'];
const _complexions = ['young', 'grown', 'lined', 'freckled'];
const _kinds = ['fast', 'fast-medium', 'off spin', 'leg spin', 'orthodox', 'wrist spin'];

/// Who the players are, in the order of match3d/scene/app/who.hpp. Nothing when the server told nothing of either team: the
/// library then has people of its own.
List<double> _who(Ball b, Game game, Session session) {
  final bats = game.teams[b.batting], fields = game.teams[1 - b.batting];
  if ([bats, fields].every((t) => t.styles.isEmpty && t.emblem == null)) return const [];
  // A name that is newer than this app counts as the first
  double at(List<String> all, Object? one) => max(0, all.indexOf('$one')).toDouble();
  // Twelve letters in three numbers, five bits a letter, the first one lowest
  List<double> letters(String name) {
    final codes = name.toUpperCase().replaceAll(RegExp('[^A-Z]'), '').codeUnits.take(12).toList();
    return [
      for (final from in const [0, 4, 8]) codes.skip(from).take(4).toList().reversed.fold(0, (all, c) => all * 32 + c - 64).toDouble(),
    ];
  }

  List<double> man(Side side, String? id) {
    final Json? style = side.styles[id];
    if (style == null) return List.filled(24, 0);
    final look = style['look'], stance = style['stance'], bowls = style['bowls'], player = session.players[id];
    double number(Object? v) => (v as num).toDouble();
    return [
      1,
      number(player?.shirt ?? -1),
      ...letters(lastName(player?.name ?? '')),
      at(_faces, look['face']),
      for (final part in const ['nose', 'jaw', 'narrow']) number(look[part]),
      at(_brows, look['brows']),
      at(_hair, look['hair']),
      at(_beards, look['beard']),
      number(int.parse((look['hairColour'] as String).substring(1), radix: 16)),
      number(look['skin']),
      at(_complexions, look['complexion']),
      number(look['build']),
      number(look['height']),
      bowls?['arm'] == 'left' ? 1 : 0,
      for (final part in const ['lift', 'width', 'crouch', 'slips']) number(stance[part]),
      number(bowls?['runUp'] ?? 1),
      number(_kinds.indexOf('${bowls?['kind']}') + 1),
    ];
  }

  double emblem(Side side) => emblems.keys.toList().indexOf(side.emblem ?? '').toDouble();
  return [
    emblem(bats),
    emblem(fields),
    for (final id in [b.batter, b.nonStriker]) ...man(bats, id),
    for (final p in b.field) ...man(fields, p['player']),
  ];
}
