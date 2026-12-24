/// Who is signed in, their settings, and what every page shares: the server, the live connection and the player pool.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api.dart';
import 'link.dart';
import 'models.dart';
import 'sounds.dart';

class Session extends ChangeNotifier {
  Session(this.api, {this.store = const FlutterSecureStorage(), Link? link}) {
    api.onEnded = _ended;
    this.link = link ?? Link(dial: _dial, onEnded: _ended);
    this.link.onMessage = (_) => play('message');
  }

  final Api api;
  final FlutterSecureStorage store;
  static const _key = 'cricket';

  late final Link link;

  Future<WebSocket> _dial() => WebSocket.connect(
    '${api.base.replace(scheme: api.base.scheme == 'https' ? 'wss' : 'ws', path: '/v1/live')}',
    headers: api.headers,
  );

  User? user;

  /// Why the person has to sign in again.
  String? notice;

  Future<void> restore() async {
    try {
      final saved = await store.read(key: _key);
      if (saved == null) return;
      final Json j = jsonDecode(saved);
      settings.addAll((j['settings'] as Json).cast());
      seen = j['seen'];
      waiting = j['waiting'];
      if (j['token'] != null) _enter(j['token'], j['user']);
    } on PlatformException {
      // A phone restored from a backup cannot read the old phone's secrets: sign in again.
      await store.delete(key: _key);
    }
  }

  void _enter(String token, Json who) {
    api.token = token;
    user = User(who);
    notice = null;
    waiting = null;
    link.open();
    loadPlayers().ignore();
    countUnread().ignore();
  }

  Future<void> _save() => store.write(
    key: _key,
    value: jsonEncode({'token': api.token, 'user': user?.j, 'settings': settings, 'seen': seen, 'waiting': waiting}),
  );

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

  Future<void> signIn(String name, String password) => _signIn('/v1/sessions', {'identifier': name, 'password': password});

  /// Without an [invite] an administrator has to approve the account first, and nobody is signed in yet.
  Future<void> register(String name, String email, String password, [String? invite]) =>
      _signIn('/v1/accounts', {'username': name, 'email': email, 'password': password, 'invite': ?invite});

  Future<void> _signIn(String path, Json body) async {
    final Json answer = await api.call('POST', path, body: {...body, 'session': 'token'});
    if (answer['token'] == null) return;
    _enter(answer['token'], answer['user']);
    notifyListeners();
    await _save();
  }

  /// After the person changed their name.
  Future<void> rename(Json who) async {
    user = User(who);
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
    api.token = null;
    user = null;
    link.close();
    _save();
    notifyListeners();
  }

  /// A phone closes the connection in the background and catches up when it is back.
  void foreground(bool here) {
    if (user == null) return;
    here ? link.open() : link.close();
    if (here) countUnread().ignore();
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
        players = {...players, for (final p in _read(answer)) p.id: p};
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

  Future<void> countUnread() async => link.unread.value = (await api.call('GET', '/v1/inbox'))['unread'];

  // ---------- Settings ----------

  final settings = <String, bool>{
    'match3d': true,
    'sea': true,
    'sound': true,
    for (final g in SoundGroup.values) g.setting: true,
    'vibration': true,
  };

  void set(String name, bool value) {
    settings[name] = value;
    notifyListeners();
    _save();
  }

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

  /// Lets the person choose one of the phone's pictures. The app sees no other.
  Future<Uint8List?> pickPicture() => _phone.invokeMethod<Uint8List>('picture');

  /// The version of the app, and the phone with its system.
  Future<({String app, String phone})?> about() async => switch (await _phone.invokeListMethod<String>('about')) {
    [final app, final phone] => (app: app, phone: phone),
    _ => null,
  };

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
