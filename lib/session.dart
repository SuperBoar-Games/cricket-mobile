/// Who is signed in, their settings, and what every page shares: the server, the live connection and the player pool.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'accounts.dart';
import 'answers.dart';
import 'api.dart';
import 'link.dart';
import 'look.dart';
import 'match_room.dart';
import 'models.dart';
import 'room.dart';
import 'sounds.dart';
import 'voice_cache.dart';

class Session extends ChangeNotifier {
  Session(this.api, this.accounts, {this.store = const FlutterSecureStorage(), Link? link}) {
    api
      ..token = accounts.token
      ..onEnded = _ended;
    accounts.onEnded = _ended;
    this.link = link ?? Link(dial: _dial, onEnded: _ended);
    this.link.onMessage = (_) {
      api.held.forgetAfter();
      play('message');
    };
    api.held.changed.addListener(() {
      cups.tidy();
      matches.tidy();
    });
  }

  final Api api;
  late final voices = VoiceCache(api.base);
  final Accounts accounts;
  final FlutterSecureStorage store;
  static const _key = 'cricket';

  late final Link link;

  /// Those opened lately, by their number and the code they were opened with.
  final cups = Shelf<Room>(10);
  final matches = Shelf<MatchRoom>(3);

  Future<WebSocket> _dial() async {
    final url = '${api.base.replace(scheme: api.base.scheme == 'https' ? 'wss' : 'ws', path: '/v1/live')}';
    try {
      final own = await accounts.token();
      try {
        return await WebSocket.connect(url, headers: Api.headers(own));
      } on WebSocketException catch (e) {
        if (own == null || e.httpStatusCode != HttpStatus.unauthorized) rethrow;
        return await WebSocket.connect(url, headers: Api.headers(await accounts.token(own)));
      }
    } on NoAnswer {
      throw const SocketException('No newer token');
    }
  }

  User? user;

  /// Why the person has to sign in again.
  String? notice;

  Future<void> restore() async {
    try {
      await accounts.restore();
      final saved = await store.read(key: _key);
      if (saved == null) return;
      final Json j = jsonDecode(saved);
      settings.addAll((j['settings'] as Json).cast());
      if (j['audioLevels'] case final Map<String, dynamic> levels) {
        for (final key in audioLevels.keys) {
          final value = levels[key];
          if (value is num) audioLevels[key] = value.toDouble().clamp(0, 1);
        }
      }
      _phone.invokeMethod<void>('commentaryLevels', audioLevels).ignore();
      look = Look.values.asNameMap()[j['look']] ?? Look.usual;
      look.show();
      seen = j['seen'];
      _shortlistNotices.addAll((j['shortlistNotices'] as Map?)?.cast<String, String>() ?? {});
      waiting = j['waiting'];
      invite = j['invite'];
      if (j['user'] == null) return;
      if (accounts.signedIn) return _enter(j['user']);
      // An older version of the app had a sign-in of its own.
      notice = 'Signing in is new. Please do it once more, with your name and password as before.';
    } on PlatformException {
      // A phone restored from a backup cannot read the old phone's secrets: sign in again.
      await store.deleteAll();
    } finally {
      prepareVoices();
    }
  }

  void _enter(Json who) {
    user = User(who);
    _learned = false;
    notice = null;
    waiting = null;
    link.open();
    loadPlayers().ignore();
    countUnread().ignore();
  }

  bool _learned = false;

  /// Asks whether the person is an administrator, which signing in does not tell, once each time the app comes to the front.
  Future<void> learn() async {
    final who = user;
    if (who == null || _learned) return;
    _learned = true;
    try {
      final now = (await api.get('/v1/me'))['administrator'] == true;
      if (user?.id != who.id || now == who.administrator) return;
      user = User({...who.j, 'administrator': now});
      notifyListeners();
      await _save();
    } on Exception {
      _learned = false;
    }
  }

  Future<void> _save() => store.write(
    key: _key,
    value: jsonEncode({
      'user': user?.j,
      'settings': settings,
      'look': look.name,
      'audioLevels': audioLevels,
      'seen': seen,
      'shortlistNotices': _shortlistNotices,
      'waiting': waiting,
      'invite': invite,
    }),
  );

  final _shortlistNotices = <String, String>{};

  /// A repeated stream update, reopened cup or app restart must not repeat the current lot's alert.
  bool markShortlistedLot(int cup, int round, String player) {
    final manager = user;
    if (manager == null) return false;
    final key = '${api.base}|${manager.id}|$cup', lot = '$round/$player';
    if (_shortlistNotices[key] == lot) return false;
    _shortlistNotices[key] = lot;
    _save().ignore();
    return true;
  }

  /// From a tester's link: the account needs no approval. It is kept until the mail for a new account has been read.
  String? invite;

  void invited(String token) {
    invite = token;
    _save().ignore();
  }

  /// The name of a new account that nobody has approved yet.
  String? waiting;

  void waitFor(String? name) {
    waiting = name;
    _save().ignore();
  }

  /// Whether the map has built itself since the app was started.
  bool opened = false;

  /// The division and the crowns that the map of the home page showed last, and to whom.
  Json? seen;

  void saw(Json now) {
    seen = now;
    _save().ignore();
  }

  Future<void> signIn(String name, String password) async {
    await accounts.signIn(name, password);
    try {
      await letIn();
    } on Exception catch (e) {
      if (e is! Refused || e.code != 'account_pending') accounts.signOut().ignore();
      rethrow;
    }
  }

  /// Enters the game with the account that has signed in. Without an [invite] an administrator has to approve a new one first.
  Future<void> letIn() async {
    final Json answer;
    try {
      answer = await api.call('POST', '/v1/sign-in/app', body: {'invite': ?invite});
    } on Refused catch (e) {
      if (e.code == 'bad_invite') invite = null;
      rethrow;
    }
    invite = null;
    _enter(answer['user']);
    notifyListeners();
    await _save();
  }

  Future<void> signOut() async {
    // Signed out here even when the server cannot be reached.
    final told = api.call('DELETE', '/v1/sessions/current');
    _leave();
    await told.catchError((_) {});
  }

  void _ended() {
    if (user == null) return;
    notice = 'Your session has ended. Please sign in again.';
    _leave();
  }

  void _leave() {
    accounts.signOut().ignore();
    user = null;
    link.close();
    api.held.empty();
    cups.empty();
    matches.empty();
    _save();
    notifyListeners();
  }

  /// A phone closes the connection in the background and catches up when it is back.
  void foreground(bool here) {
    if (here) prepareVoices();
    if (!here) voices.stop();
    if (user == null) return;
    here ? link.open() : link.close();
    if (!here) return;
    _learned = false;
    // Nobody told what happened meanwhile: what is recent stays, unless there is a message.
    api.held.changed.value++;
    final before = link.unread.value;
    countUnread().then((_) => link.unread.value > before ? api.held.forgetAfter() : null).ignore();
  }

  // ---------- The player pool ----------

  /// Everyone the app has met: the common pool, and the players that only one cup has.
  var players = <String, Player>{};

  /// The common pool.
  var pool = <Player>[];
  var sets = <String>[];

  final _kept = Kept('players');

  static List<Player> _read(Json answer) => [for (final p in answer['players'] as List) Player(p)];

  void _show(Json? answer) {
    if (answer == null) return;
    sets = (answer['sets'] as List).cast();
    pool = _read(answer);
    players = {...players, for (final p in pool) p.id: p};
    notifyListeners();
  }

  /// The short names in the match that is open, by player.
  Map<String, String> called = const {};

  /// The cups whose own players are here, or on their way when false.
  final _met = <int, bool>{};
  final _cupPools = <int, List<Player>>{};

  /// All players of a cup, sold or not.
  List<Player> poolOf(Cup cup) => cup.ownPlayers ? _cupPools[cup.id] ?? const [] : pool;

  /// Whether the players of [cup] are here. Asks for them when they are not, and tells the listeners once they are.
  bool knows(Cup cup) {
    if (players.isEmpty) return false;
    if (!cup.ownPlayers) return true;
    if (!_met.containsKey(cup.id)) meet(cup.id).ignore();
    return _met[cup.id]!;
  }

  /// Gets the own players of a cup, unless they are here already.
  Future<void> meet(int cup) async {
    if (_met.containsKey(cup)) return;
    _met[cup] = false;
    while (user != null) {
      try {
        final Json answer = await api.call('GET', '/v1/cups/$cup/players', within: const Duration(seconds: 30));
        final own = _cupPools[cup] = _read(answer);
        players = {...players, for (final p in own) p.id: p};
        _met[cup] = true;
        return notifyListeners();
      } on NoAnswer {
        await Future<void>.delayed(const Duration(seconds: 2));
      } on Refused {
        break;
      }
    }
    _met.remove(cup);
  }

  Future<void> askPlayers() async => _show(await api.call('GET', '/v1/players', within: const Duration(seconds: 30), kept: _kept));

  final _watched = <String>{};

  /// The players for someone with a watch link, who may have no account. The cup can have players of its own, so they are
  /// asked for even when the common pool is here, once for each link.
  Future<void> watchPlayers(String path) async {
    if (_watched.contains(path)) return;
    final alone = pool.isEmpty;
    final Json? answer = await api.call('GET', path, within: const Duration(seconds: 30), kept: alone ? _kept : null);
    _watched.add(path);
    if (alone) return _show(answer);
    players = {...players, for (final p in _read(answer!)) p.id: p};
    notifyListeners();
  }

  Future<void> loadPlayers() async {
    _show(await _kept.read());
    while (user != null) {
      try {
        return await askPlayers();
      } on NoAnswer {
        await Future<void>.delayed(const Duration(seconds: 2));
      }
    }
  }

  Future<void> countUnread() async => link.unread.value = (await api.get('/v1/inbox', again: true))['unread'];

  // ---------- Settings ----------

  final audioLevels = <String, double>{'voice': 1, 'ambience': 1};
  void setAudioLevel(String key, double value) {
    audioLevels[key] = value.clamp(0, 1);
    _phone.invokeMethod<void>('commentaryLevels', audioLevels).ignore();
    notifyListeners();
    _save();
  }

  final settings = <String, bool>{
    'match3d': true,
    'sea': true,
    'sound': true,
    for (final g in SoundGroup.values) g.setting: true,
    'vibration': true,
    'commentarySubtitles': true,
    'commentaryExtended': true,
    'commentaryLight': false,
    'commentaryImmersive': false,
    for (final name in ['aditya', 'arvind', 'karthik', 'vikram', 'marcus', 'oliver']) 'mute-$name': false,
  };

  Look look = Look.usual;

  void choose(Look to) {
    look = to..show();
    notifyListeners();
    _save();
  }

  void set(String name, bool value) {
    settings[name] = value;
    if (name == 'sound' || name == SoundGroup.voices.setting) {
      if (hears(.voices)) {
        prepareVoices();
      } else {
        voices.stop();
      }
    }
    notifyListeners();
    _save();
  }

  void prepareVoices() => voices.fill(() => hears(.voices)).ignore();

  // ---------- Sound, vibration and the screen ----------

  static const _phone = MethodChannel('cricket/phone');

  bool hears(SoundGroup group) => settings['sound']! && settings[group.setting]!;

  /// Plays the [Sound] of that name.
  void play(String sound, [Future<void> Function()? touch]) {
    if (hears(Sound.values.byName(sound).group)) _phone.invokeMethod<void>('play', sound).ignore();
    if (touch != null) buzz(touch);
  }

  /// Reads them before they are needed, because one that comes late is not played.
  void load(Iterable<Sound> sounds) => _phone.invokeMethod<void>('load', [for (final s in sounds) s.name]).ignore();

  final _heard = <String>{};

  /// Plays it for [what] unless that was heard before: two pages can show the same climb.
  void playOnce(String sound, String what) => _heard.add(what) ? play(sound) : null;

  final _seas = <Object>{};

  /// The waves and the crowd of the home page, for as long as anyone who shows the sea wants them.
  void soundSea(Object who, bool on) {
    final before = _seas.isNotEmpty;
    on ? _seas.add(who) : _seas.remove(who);
    if (_seas.isNotEmpty != before) _phone.invokeMethod<void>('sea', !before).ignore();
  }

  void buzz(Future<void> Function() touch) {
    if (settings['vibration']!) touch().ignore();
  }

  /// Opens a page of the web in the phone's browser.
  void browse(String url) => _phone.invokeMethod<void>('browse', url).ignore();

  /// Opens the phone's own sheet to hand on [url], and tells whether there is one.
  Future<bool> share(String url) async {
    try {
      return await _phone.invokeMethod<bool>('share', url) ?? false;
    } on PlatformException catch (_) {
    } on MissingPluginException catch (_) {}
    return false;
  }

  /// Lets the person choose one of the phone's pictures. The app sees no other.
  Future<Uint8List?> pickPicture() => _phone.invokeMethod<Uint8List>('picture');

  /// The version of the app, and the phone with its system.
  Future<({String app, String phone})?> about() async => switch (await _phone.invokeListMethod<String>('about')) {
    [final app, final phone] => (app: app, phone: phone),
    _ => null,
  };

  /// The time zone of the phone by its name, such as "Asia/Kolkata", or null where the phone does not tell.
  Future<String?> timezone() async {
    try {
      return await _phone.invokeMethod<String>('timezone');
    } on PlatformException catch (_) {
    } on MissingPluginException catch (_) {}
    return null;
  }

  final _watching = <Object>{};

  /// An auction or a match is mostly watching, so the screen must not go dark while [who] shows one. A match can be opened
  /// over a running auction, so each asks for itself.
  void keepAwake(Object who, bool on) {
    on ? _watching.add(who) : _watching.remove(who);
    _phone.invokeMethod<void>('awake', _watching.isNotEmpty).ignore();
  }
}

/// Gives every page the session.
class SessionScope extends InheritedNotifier<Session> {
  const SessionScope({super.key, required Session session, required super.child}) : super(notifier: session);

  static Session of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SessionScope>()!.notifier!;
}

/// The same, without rebuilding when it changes.
extension SessionOf on BuildContext {
  Session get session => getInheritedWidgetOfExactType<SessionScope>()!.notifier!;
}
