/// Confirmed server dialogue, with one active thought and at most one replacement.
library;

class CommentaryTurn {
  CommentaryTurn(this.speakerId, this.speaker, this.text, this.milliseconds, this.clip);
  final String speakerId, speaker, text;
  final int milliseconds;
  final String? clip;
  static CommentaryTurn? read(dynamic j) => switch (j) {
    {'speakerId': final String id, 'speaker': final String speaker, 'text': final String text, 'milliseconds': final int ms} =>
      CommentaryTurn(id, speaker, text, ms.clamp(1000, 30000), j['clip'] as String?),
    _ => null,
  };
}

class CommentaryBroadcast {
  CommentaryBroadcast(this.priority, this.expires, this.extended, this.turns, {this.call, this.outcome = const []});
  final int priority;
  final DateTime expires;
  final bool extended;
  final List<CommentaryTurn> turns;
  final String? call;
  final List<CommentaryTurn> outcome;
  static CommentaryBroadcast? read(dynamic j) {
    if (j case {
      'priority': final int priority,
      'expires': final String expires,
      'extended': final bool extended,
      'turns': final List<dynamic> turns,
    }) {
      final time = DateTime.tryParse(expires);
      if (time != null) {
        return CommentaryBroadcast(
          priority,
          time,
          extended,
          turns.map(CommentaryTurn.read).nonNulls.toList(),
          call: j['call'] is String ? j['call'] as String : null,
          outcome: switch (j['outcome']) {
            List<dynamic> lines => lines.map(CommentaryTurn.read).nonNulls.toList(),
            _ => const [],
          },
        );
      }
    }
    return null;
  }
}

class CommentaryQueue {
  CommentaryBroadcast? _current, _pending;
  var _index = 0, _changed = false;
  CommentaryTurn? push(CommentaryBroadcast next, DateTime now) {
    if (!next.expires.isAfter(now)) return null;
    if (_current != null) {
      _changed = true;
      if (_pending != null && _pending!.priority <= 1 && _pending!.priority < next.priority && _pending!.expires.isAfter(now)) return null;
      _pending = next.turns.isNotEmpty && next.priority <= _current!.priority ? next : null;
      return null;
    }
    _current = next;
    _index = 0;
    return take(now);
  }

  CommentaryTurn? take(DateTime now) {
    if (_changed) {
      _current = _pending;
      _pending = null;
      _changed = false;
      _index = 0;
    }
    final current = _current;
    if (current == null || !current.expires.isAfter(now) || _index >= current.turns.length) {
      clear();
      return null;
    }
    return current.turns[_index++];
  }

  void clear() {
    _current = _pending = null;
    _index = 0;
    _changed = false;
  }
}
