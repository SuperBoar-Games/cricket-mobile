/// The live connection: one WebSocket for every cup on screen, the server's clock, and coming back after a break.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'models.dart';

/// Someone who follows a cup or a match.
abstract interface class Watcher {
  /// `cup` or `match`, as the messages name it.
  String get kind;
  int get id;

  /// The `watch` message, with what is already known, so the server sends only the rest.
  Json get request;
  void receive(Json message);

  /// Whether the error in [message] stays. These pass by themselves; the socket gives no status to tell by.
  static bool lasting(Json message) => !const {'internal', 'too_many_cups', 'try_again'}.contains(message['error']['code']);
}

class Link extends ChangeNotifier {
  Link({required this.dial, required this.onEnded, int Function()? device, this.pauses = _pauses})
    : _device = device ?? (() => DateTime.now().millisecondsSinceEpoch);

  final Future<WebSocket> Function() dial;
  final void Function() onEnded;
  final List<int> pauses;
  final int Function() _device;

  static const _pauses = [0, 500, 1000, 2000, 4000];
  static const _trips = 5;
  static const _dialFor = Duration(seconds: 10);
  static const _pingEvery = Duration(seconds: 5);
  static const _grace = Duration(milliseconds: 1500);

  // An address can open a cup that is already open, so one cup may have two.
  final _watchers = <Watcher>{};
  WebSocket? _socket;
  Timer? _retry, _minute, _late;
  // Everything started under an earlier number belongs to a connection that was given up.
  int _attempt = 0;
  int _failures = 0;
  bool _wanted = false;

  /// The connection has been gone long enough to tell the player.
  bool get offline => _offline;
  bool _offline = false;

  /// Messages in the person's inbox that they have not read.
  final unread = ValueNotifier(0);
  void Function(Message message)? onMessage;

  // ---------- The clock ----------

  int _ahead = 0;
  bool _known = false, _settled = false;
  int _asked = 0;
  int? _shortest;
  int _found = 0;

  /// The server's time, in milliseconds.
  int get now => _device() + _ahead;

  /// Milliseconds until [end] by the server's clock, never below 0.
  int until(DateTime end) => max(0, end.millisecondsSinceEpoch - now);

  void _checkClock() {
    _asked = 0;
    _shortest = null;
    _askClock();
  }

  void _askClock() {
    _asked++;
    _send({'type': 'clock', 'client': _device()});
  }

  void _hearClock(int sent, int now) {
    final received = _device(), trip = received - sent;
    if (_shortest == null || trip < _shortest!) {
      _shortest = trip;
      _found = now + trip ~/ 2 - received;
    }
    final last = _asked >= _trips;
    // A new connection improves with each trip; later checks change the countdown once, at their end.
    if (last || !_settled) _setAhead(_found);
    if (last) {
      _settled = true;
      // Only now, so that a server that accepts and closes at once is not called without a pause.
      _failures = 0;
    } else {
      _askClock();
    }
  }

  void _setAhead(int ahead) {
    _known = true;
    if (ahead == _ahead) return;
    _ahead = ahead;
    notifyListeners();
  }

  // ---------- The connection ----------

  void open() {
    if (_wanted) return;
    _wanted = true;
    _failures = 0;
    _connect();
  }

  void close() {
    _wanted = false;
    _drop();
    _setOffline(false);
  }

  void watch(Watcher watcher) {
    _watchers.add(watcher);
    catchUp(watcher);
  }

  void unwatch(Watcher watcher) {
    if (!_watchers.remove(watcher)) return;
    if (_watchers.every((w) => w.kind != watcher.kind || w.id != watcher.id)) _send({'type': 'unwatch', watcher.kind: watcher.id});
  }

  /// Asks for whatever [watcher] has missed.
  void catchUp(Watcher watcher) => _send(watcher.request);

  void _send(Json message) => _socket?.add(jsonEncode(message));

  Future<void> _connect() async {
    final attempt = ++_attempt;
    _late ??= Timer(_grace, () => _setOffline(true));
    final dialing = dial();
    try {
      final socket = await dialing.timeout(_dialFor);
      if (attempt != _attempt) return unawaited(socket.close());
      _socket = socket..pingInterval = _pingEvery;
      socket.listen((data) => _hear(attempt, data), onDone: () => _lost(attempt, socket.closeCode), onError: (_) {}, cancelOnError: false);
      _settled = false;
      _checkClock();
      _minute = Timer.periodic(const Duration(minutes: 1), (_) => _checkClock());
      for (final w in _watchers) {
        _send(w.request);
      }
    } on TimeoutException {
      unawaited(dialing.then((s) => s.close(), onError: (_) {}));
      _lost(attempt, null);
    } on WebSocketException catch (e) {
      _lost(attempt, e.httpStatusCode == HttpStatus.unauthorized ? WebSocketStatus.policyViolation : null);
    } on IOException {
      _lost(attempt, null);
    }
  }

  void _hear(int attempt, dynamic data) {
    if (attempt != _attempt) return;
    _setOffline(false);
    final message = jsonDecode(data as String) as Json;
    final sent = DateTime.parse(message['now']).millisecondsSinceEpoch;
    if (!_known) _setAhead(sent - _device());
    if (message['type'] == 'clock') return _hearClock(message['client'], sent);
    if (message['type'] == 'inbox') {
      // First, because whoever counts the unread ones asks again for what the message may have changed.
      onMessage?.call(Message(message['message']));
      unread.value = message['unread'];
      return;
    }
    // Each gets its own copy, because a room changes what it receives. A match names its cup too.
    final kind = message.containsKey('match') ? 'match' : 'cup';
    for (final (i, w) in _watchers.where((w) => w.kind == kind && w.id == message[kind]).toList().indexed) {
      w.receive(i == 0 ? message : jsonDecode(data));
    }
  }

  void _lost(int attempt, int? code) {
    if (attempt != _attempt) return;
    _drop();
    if (code == WebSocketStatus.policyViolation) {
      close();
      return onEnded();
    }
    final pause = pauses[min(_failures++, pauses.length - 1)];
    _retry = Timer(Duration(milliseconds: pause + Random().nextInt(pause ~/ 4 + 1)), _connect);
  }

  void _drop() {
    _attempt++;
    _retry?.cancel();
    _minute?.cancel();
    unawaited(_socket?.close());
    _socket = null;
  }

  void _setOffline(bool value) {
    if (!value) {
      _late?.cancel();
      _late = null;
    }
    if (value == _offline) return;
    _offline = value;
    notifyListeners();
  }

  @override
  void dispose() {
    close();
    super.dispose();
  }
}
