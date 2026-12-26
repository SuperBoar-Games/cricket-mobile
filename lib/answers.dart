/// What the server has answered already, by address, and the cups and matches that were left, so that a page somebody comes back
/// to is there at once. What a change or a live message may have made untrue is forgotten; anything else is asked for again once
/// it is not recent any more.
library;

import 'package:flutter/foundation.dart';

class _Held {
  const _Held(this.answer, this.at, {required this.lasts});
  final dynamic answer;
  final int at;
  final bool lasts;
}

class Answers {
  static const recent = Duration(seconds: 30);
  static const _most = 80;

  /// These never change once they are there.
  static final _lasting = RegExp(
    r'^/v1/(climates|gullyverse/world|gullyverse/cups/\d+|cups/\d+/fixtures/\d+/statistics|watch/fixtures/\d+/statistics.*'
    r'|(watch/)?matches/\d+/(report|analysis)(\?.*)?)$',
  );

  /// Changes that nothing else depends on: what they match is all there is to forget. A match tells by itself when it goes on.
  static final _apart = RegExp(
    r'^/v1/(inbox|push|bug-reports|matches(?=/\d+/actions)'
    r'|cups/\d+/(chat|shortlist|trades/check|auction/(bids|pass|auto-bid|extra-time|nominations)))',
  );

  final _held = <String, _Held>{};
  final _asking = <String, Future<dynamic>>{};

  /// Milliseconds, as a test may set them.
  int Function() clock = () => DateTime.now().millisecondsSinceEpoch;

  /// Goes up when a change may concern any page.
  final changed = ValueNotifier(0);

  // The analysis of a match has its story only after the last ball was shown to everybody.
  static bool _lasts(String path, dynamic answer) =>
      _lasting.hasMatch(path) && !(path.contains('/analysis') && (answer as Map)['story'] == null);

  /// The last answer from [path], however old.
  dynamic last(String path) => _held[path]?.answer;

  /// Answers with what is held as long as it is recent, unless it has to be asked for [again].
  Future<dynamic> ask(String path, Future<dynamic> Function() get, {bool again = false}) {
    if (_held.remove(path) case final had?) {
      _held[path] = had;
      if (!again && (had.lasts || clock() - had.at < recent.inMilliseconds)) return Future.value(had.answer);
    }
    return _asking[path] ??= _ask(path, get);
  }

  Future<dynamic> _ask(String path, Future<dynamic> Function() get) {
    late final Future<dynamic> asked;
    // Forgotten on its way, an answer may be from before the change.
    bool counts() => identical(_asking[path], asked);
    return asked = get().then(
      (answer) {
        if (counts()) {
          _asking.remove(path);
          _held.remove(path);
          _held[path] = _Held(answer, clock(), lasts: _lasts(path, answer));
          if (_held.length > _most) _held.remove(_held.keys.first);
        }
        return answer;
      },
      onError: (Object error, StackTrace trace) {
        if (counts()) _asking.remove(path);
        Error.throwWithStackTrace(error, trace);
      },
    );
  }

  /// Drops what lies at [begins] and below it, or all, except what never changes.
  void forget([String begins = '']) {
    bool below(String path) =>
        path.startsWith(begins) &&
        (begins.isEmpty || path.length == begins.length || '/?'.contains(begins[begins.length - 1]) || '/?'.contains(path[begins.length]));
    _held.removeWhere((path, held) => !held.lasts && below(path));
    _asking.removeWhere((path, _) => below(path));
  }

  /// After a change of the person at [path], or a message to them.
  void forgetAfter([String path = '']) {
    final apart = _apart.firstMatch(path)?[0];
    forget(apart ?? '');
    if (apart == null) changed.value++;
  }

  /// For somebody else, or nobody.
  void empty() {
    _held.clear();
    _asking.clear();
  }
}

/// Something followed live, which can rest while no page shows it and catch up later.
abstract interface class Rests {
  String? get error;
  void wake();
  void rest();
  void dispose();
}

/// The latest few that were opened, as they were left.
class Shelf<T extends Rests> {
  Shelf(this._most);
  final int _most;
  final _held = <String, T>{};
  final _users = Map<T, int>.identity();

  /// The one of that name, or the one that [make] makes, which is awake. Whoever enters it leaves it once.
  T enter(String name, T Function() make) {
    var it = _held.remove(name);
    if (it != null && !_users.containsKey(it)) {
      if (it.error == null) {
        it.wake();
      } else {
        it.dispose();
        it = null;
      }
    }
    it ??= make();
    _held[name] = it;
    _users[it] = (_users[it] ?? 0) + 1;
    _drop(_most);
    return it;
  }

  void leave(T it) {
    final left = _users[it]! - 1;
    if (left > 0) {
      _users[it] = left;
      return;
    }
    _users.remove(it);
    _held.containsValue(it) ? it.rest() : it.dispose();
  }

  void _drop(int most) {
    for (final MapEntry(:key, :value) in [..._held.entries]) {
      if (_held.length <= most) return;
      if (_users.containsKey(value)) continue;
      _held.remove(key);
      value.dispose();
    }
  }

  /// Drops those that no page shows.
  void tidy() => _drop(0);

  /// Drops all. Those that a page still shows go with it.
  void empty() {
    tidy();
    _held.clear();
  }
}
