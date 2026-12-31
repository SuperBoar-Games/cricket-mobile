/// One cup as the server last described it, its chat, and what the person does in it.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'answers.dart';
import 'api.dart';
import 'link.dart';
import 'models.dart';

class Room extends ChangeNotifier implements Watcher, Rests {
  Room(this.api, this.link, this.id, {this.code, required int me}) {
    chat = Chat(this, me);
    link.watch(this);
  }

  final Api api;
  final Link link;
  @override
  String get kind => 'cup';
  @override
  final int id;

  /// Goes up when the server has new statistics or Buzz.
  final news = ValueNotifier(0);
  final String? code;
  late final Chat chat;

  /// The unsold players chosen to be offered again, and the round of the auction they were chosen in.
  final nominees = ValueNotifier<(int round, Set<String> players)>((-1, const {}));

  /// Those of [nominees] who can still be nominated in [lot].
  Set<String> chosen(Lot lot) => nominees.value.$1 == lot.round ? nominees.value.$2.intersection(lot.unsold.toSet()) : const {};

  int version = -1;

  /// Goes up with every change except a bid and what follows from it. In a busy auction several of those come each second.
  int turn = 0;
  String? _rest;

  /// All of a message about the auction that a bid leaves as it is.
  static String _restOf(Json message) {
    Json without(Json? j, Set<String> names) => {...?j}..removeWhere((name, _) => names.contains(name));
    final Json you = message['you'];
    return jsonEncode([
      without(message['auction'], const {'price', 'leader', 'nextBid', 'endsAt', 'bids', 'passed', 'commentaryIds'}),
      message['purses'],
      without(you, const {'actions', 'auction'}),
      without(you['actions'], const {'bid', 'pass', 'autoBid', 'extraTime'}),
      without(you['auction'], const {'autoBidLimit', 'extraTimesLeft'}),
    ]);
  }

  Cup? _cup;
  You? _you;
  Cup get cup => _cup!;
  You get you => _you!;
  bool get loaded => _cup != null;

  /// Why the cup cannot be shown.
  @override
  String? error;

  /// Whether that stays so.
  bool gone = false;

  Team? get own => cup.team(you.team);

  /// Private to the signed-in manager. The shortlist API returns no cup version.
  final shortlist = ValueNotifier<Set<String>?>(null);
  Set<String> _archivedShortlist = {};
  Set<String> get activeShortlist {
    if (!loaded || shortlist.value == null) return {};
    final sold = {
      ..._archivedShortlist,
      for (final team in cup.teams)
        for (final purchase in team.squad) purchase.player,
    };
    return shortlist.value!.difference(sold);
  }

  final shortlistBusy = ValueNotifier(false);
  String get _shortlistPath => '/v1/cups/$id/shortlist';

  Future<void> loadShortlist() async {
    if (shortlistBusy.value || _gone) return;
    shortlistBusy.value = true;
    try {
      final answer = await api.call('GET', _shortlistPath);
      if (!_gone) {
        _archivedShortlist = {
          for (final row in answer['players'])
            if (row['sold'] == true) row['player'] as String,
        };
        shortlist.value = {for (final row in answer['players']) row['player'] as String};
      }
    } finally {
      if (!_gone) shortlistBusy.value = false;
    }
  }

  Future<void> changeShortlist(String player, {required bool add}) async {
    if (_gone || shortlistBusy.value || shortlist.value == null) return;
    shortlistBusy.value = true;
    try {
      await api.call(add ? 'PUT' : 'DELETE', '$_shortlistPath/${Uri.encodeComponent(player)}', body: add ? {} : null);
      if (!_gone) shortlist.value = add ? {...shortlist.value!, player} : ({...shortlist.value!}..remove(player));
    } finally {
      if (!_gone) shortlistBusy.value = false;
    }
  }

  @override
  Json get request => {
    'type': 'watch',
    'cup': id,
    'code': ?code,
    if (loaded) 'after': version,
    if (chat.messages.isNotEmpty) 'chatAfter': chat.messages.last.id,
  };

  @override
  void receive(Json message) {
    switch (message['type']) {
      case 'cup' || 'auction' when message['version'] < version:
        return;
      case 'cup':
        if (loaded && message['version'] > version) {
          ['/v1/cups/$id', '/v1/cups?', '/v1/me/'].forEach(api.held.forget);
        }
        _cup = Cup(message['state']);
        _rest = null;
        turn++;
      case 'auction':
        if (_cup?.auction == null) return;
        // The same version again would put its results into the squads twice.
        if (message['version'] > version) {
          api.held.forget('/v1/cups/$id');
          _merge(message);
          final rest = _restOf(message);
          if (rest != _rest || (message['results'] as List).isNotEmpty) turn++;
          _rest = rest;
        }
      case 'statistics' || 'buzz':
        api.held.forget(message['type'] == 'buzz' ? '/v1/cups/$id' : '');
        news.value++;
        return;
      case 'chatHistory':
        return chat._history(message);
      case 'chat':
        return chat._add(message['message']);
      case 'chatRemoved':
        return chat._removed([message['message']]);
      case 'error':
        error = message['error']['message'];
        gone = Watcher.lasting(message);
        _cup = null;
        turn++;
        return notifyListeners();
      default:
        return;
    }
    error = null;
    gone = false;
    version = message['version'];
    _you = You(message['you']);
    notifyListeners();
  }

  void _merge(Json message) {
    final cup = _cup!, lot = cup.auction!;
    lot.j.addAll(message['auction']);
    for (final purse in message['purses'] as List) {
      cup.team(purse['id'])?.j.addAll(purse);
    }
    final results = (message['results'] as List).cast<Json>().map(Result.new).toList();
    final List coming = lot.j['coming'], unsold = lot.j['unsold'];
    for (final r in results.reversed) {
      coming.remove(r.player);
      (cup.team(r.team)?.j['squad'] as List? ?? unsold).add(
        r.team == null ? r.player : {'player': r.player, 'price': r.price, 'assigned': false},
      );
    }
    if (lot.phase == 'bidding') coming.remove(lot.player);
    (cup.j['results'] as List).insertAll(0, results);
  }

  /// The socket keeps the cup up to date by itself. This asks all the same, over HTTP, which says when it is done.
  Future<void> ask() async {
    final Json answer = await api.call('GET', '/v1/cups/$id${code == null ? '' : '?${Uri(queryParameters: {'code': code}).query}'}');
    if (!_gone) receive({...answer, 'type': 'cup'});
  }

  // ---------- What the person does ----------

  /// The actions the server has not answered yet, or whose result is not on the screen yet.
  final busy = <String>{};

  Future<void> act(String action, String method, String path, [Json? body]) => _once(action, () => _call(method, path, body));

  /// Sends the bid again with the same id until there is an answer, as long as the same price is on sale.
  Future<void> bid(Lot seen) {
    final body = {'id': newId(), 'player': seen.player, 'round': seen.round, 'price': seen.nextBid};
    bool still() {
      final lot = _cup?.auction;
      return lot != null && lot.player == body['player'] && lot.round == body['round'] && lot.nextBid == body['price'];
    }

    return _once('bid', () async => (await api.surely('/v1/cups/$id/auction/bids', body, still))['version']);
  }

  Future<int> _call(String method, String path, Json? body) async =>
      (await api.call(method, '/v1/cups/$id${path.isEmpty ? '' : '/$path'}', body: body))['version'];

  Future<void> _once(String action, Future<int> Function() send) async {
    if (!busy.add(action)) return;
    notifyListeners();
    try {
      await _reach(await send());
    } on Refused catch (e) {
      // The socket stays the only source of state; it is asked again when the answer shows that it is behind.
      if ((e.current?['version'] ?? 0) > version) link.catchUp(this);
      rethrow;
    } finally {
      busy.remove(action);
      if (!_gone) notifyListeners();
    }
  }

  Future<void> _reach(int wanted) async {
    if (version >= wanted || _gone) return;
    final there = Completer<void>();
    void look() {
      if (version >= wanted && !there.isCompleted) there.complete();
    }

    addListener(look);
    await there.future.timeout(const Duration(seconds: 2), onTimeout: () => link.catchUp(this));
    if (!_gone) removeListener(look);
  }

  bool _gone = false;

  @override
  void wake() => link.watch(this);

  @override
  void rest() => link.unwatch(this);

  @override
  void dispose() {
    _gone = true;
    shortlist.dispose();
    shortlistBusy.dispose();
    link.unwatch(this);
    chat.dispose();
    news.dispose();
    nominees.dispose();
    super.dispose();
  }
}

class Chat extends ChangeNotifier {
  Chat(this._room, this.me);
  final Room _room;
  final int me;

  /// Oldest first.
  final messages = <ChatMessage>[];
  bool loaded = false, more = false;

  /// What is typed and not sent yet, while another part of the cup is shown.
  String draft = '';
  int _lastRead = 0;

  int get unread {
    var n = 0;
    for (final m in messages.reversed) {
      if (m.id <= _lastRead) break;
      if (m.from.id != me && !m.removed) n++;
    }
    return n;
  }

  static List<ChatMessage> _read(Json history) => (history['messages'] as List).cast<Json>().map(ChatMessage.new).toList();

  void _history(Json history) {
    // More than one answer holds were missed: start afresh, so that no gap is left in the middle.
    if (!loaded || history['more']) {
      messages.clear();
      more = history['more'];
    }
    final last = messages.lastOrNull?.id ?? 0;
    messages.addAll(_read(history).where((m) => m.id > last));
    if (history['lastRead'] > _lastRead) _lastRead = history['lastRead'];
    loaded = true;
    _removed(history['removed']);
  }

  void _add(Json message) {
    if (message['id'] <= (messages.lastOrNull?.id ?? 0)) return;
    messages.add(ChatMessage(message));
    notifyListeners();
  }

  void _removed(List ids) {
    for (final m in messages) {
      if (ids.contains(m.id)) m.j.addAll({'removed': true, 'body': ''});
    }
    notifyListeners();
  }

  Future<void> older() async {
    if (!more) return;
    more = false;
    try {
      final Json history = await _room.api.call('GET', '/v1/cups/${_room.id}/chat?before=${messages.first.id}');
      messages.insertAll(0, _read(history));
      more = history['more'];
    } on NoAnswer {
      more = true;
    }
    if (!_room._gone) notifyListeners();
  }

  /// The message itself comes back over the socket: added from here it could overtake an earlier one, which would be lost.
  Future<void> send(String id, String body) => _room.api.call('POST', '/v1/cups/${_room.id}/chat', body: {'id': id, 'body': body});

  Future<void> remove(ChatMessage m) async {
    await _room.api.call('DELETE', '/v1/cups/${_room.id}/chat/${m.id}');
    _removed([m.id]);
  }

  void markRead() {
    final last = messages.lastOrNull?.id ?? 0;
    if (last <= _lastRead) return;
    _lastRead = last;
    // A lost mark only means that the count comes back later.
    _room.api.call('PUT', '/v1/cups/${_room.id}/chat/read', body: {'message': last}).ignore();
    scheduleMicrotask(() => _room._gone ? null : notifyListeners());
  }
}
