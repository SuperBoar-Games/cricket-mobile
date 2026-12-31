/// Optional auction calls from the server catalogue. Eligibility is supplied by the
/// server using public auction facts. Device-side rules govern only playback.
library;

import 'dart:math';

import 'models.dart';

class AuctionCall {
  const AuctionCall(
    this.id,
    this.event,
    this.category,
    this.priority,
    this.budgetMs,
    this.cooldownMs,
    this.oncePerPlayer,
    this.clip,
    this.text,
    this.timing,
  );
  final String id, event, category, text;
  final String? clip;
  final int priority, budgetMs, cooldownMs;
  final bool oncePerPlayer;
  final Json timing;

  bool fits(int idleMs, int? remainingMs) {
    for (final entry in timing.entries) {
      final n = switch (entry.key) {
        'idleMs' => idleMs,
        'remainingMs' => remainingMs,
        _ => null,
      };
      if (n == null || entry.value is! Map) return false;
      for (final bound in (entry.value as Map).entries) {
        final limit = bound.value;
        if (limit is! num) return false;
        final ok = switch (bound.key) {
          'min' => n >= limit,
          'max' => n <= limit,
          'gt' => n > limit,
          'lt' => n < limit,
          'eq' => n == limit,
          _ => false,
        };
        if (!ok) return false;
      }
    }
    return true;
  }

  static AuctionCall? read(Object? value) {
    if (value
        case {
          'commentaryId': final String id,
          'text': final String text,
          'triggerEvent': final String event,
          'category': final String category,
          'priority': final int priority,
          'maximumDurationMs': final int maximum,
        }
        when RegExp(r'^A(?:00[1-9]|0[1-9][0-9]|100)$').hasMatch(id) && text.isNotEmpty && maximum > 0) {
      final duration = value['durationMs'], uri = value['clip'];
      final usable =
          (uri == '$id.wav' || uri == '/v1/auction-commentary/audio/$id.wav') && duration is int && duration > 0 && duration <= maximum;
      return AuctionCall(
        id,
        event,
        category,
        priority,
        usable ? duration : maximum,
        ((value['cooldownSeconds'] as int?) ?? 300) * 1000,
        value['oncePerPlayer'] != false,
        usable ? '$id.wav' : null,
        text,
        (value['timing'] as Json?) ?? {},
      );
    }
    return null;
  }
}

class AuctionCalls {
  AuctionCalls(this.lines, {this.intervalMs = 3000, Random? random}) : _random = random ?? Random();
  final List<AuctionCall> lines;
  final int intervalMs;
  final Random _random;
  final _last = <String, int>{}, _players = <(String, String)>{};
  final _counts = <String, int>{};
  bool _opened = false;
  int? _lastAny;

  static AuctionCalls? read(Object? data) {
    if (data case {'version': 1, 'phrases': final List phrases, 'config': final Map config}) {
      final lines = phrases.map(AuctionCall.read).nonNulls.toList();
      if (lines.isNotEmpty) return AuctionCalls(lines, intervalMs: (config['minimumIntervalMs'] as int?) ?? 3000);
    }
    return null;
  }

  AuctionCall? choose(
    Set<String> ids,
    Set<String> events, {
    required String player,
    required int now,
    required int availableMs,
    int idleMs = 0,
    int? remainingMs,
  }) {
    if (_lastAny != null && now - _lastAny! < intervalMs) return null;
    final eligible = [
      for (final line in lines)
        if (ids.contains(line.id) &&
            events.contains(line.event) &&
            (!_opened || line.category != 'OPENING') &&
            line.budgetMs <= availableMs &&
            line.fits(idleMs, remainingMs) &&
            (_last[line.id] == null || now - _last[line.id]! >= line.cooldownMs) &&
            (!line.oncePerPlayer || !_players.contains((player, line.id))))
          line,
    ];
    if (eligible.isEmpty) return null;
    eligible.shuffle(_random);
    return eligible.reduce(
      (a, b) => b.priority < a.priority || b.priority == a.priority && (_counts[b.id] ?? 0) < (_counts[a.id] ?? 0) ? b : a,
    );
  }

  void played(AuctionCall call, String player, int now) {
    if (call.category == 'OPENING') _opened = true;
    _lastAny = _last[call.id] = now;
    _counts.update(call.id, (n) => n + 1, ifAbsent: () => 1);
    if (call.oncePerPlayer) _players.add((player, call.id));
  }
}

/// Copies the parts of the live lot needed to distinguish bids, pauses, sales
/// and restarts. Room updates the original lot in place.
class AuctionFrame {
  AuctionFrame(RoomData value)
    : version = value.version,
      running = value.cup.status == 'auction',
      phase = value.lot?.phase,
      player = value.lot?.player,
      round = value.lot?.round,
      paused = value.lot?.paused ?? false,
      accelerated = value.lot?.accelerated ?? false,
      set = value.lot?.set?['number'],
      leader = value.lot?.leader,
      price = value.lot?.price,
      end = value.lot?.endsAt?.millisecondsSinceEpoch,
      sales = value.cup.results.length,
      ids = {...(value.lot?.j['commentaryIds'] as List? ?? const []).whereType<String>()},
      first = value.cup.results.isEmpty && (value.lot?.round ?? 0) == 0;
  final int version, sales;
  final int? round, set, leader, price, end;
  final bool paused, accelerated, first, running;
  final String? phase, player;
  final Set<String> ids;

  bool sameLot(AuctionFrame old) => old.round == round && old.player == player;

  Set<String> changes(AuctionFrame old) {
    if (version <= old.version) return {};
    if (paused) return {};
    return {
      if (phase == 'bidding' && (old.phase != 'bidding' || !sameLot(old))) ...{
        'PLAYER_INTRODUCED',
        'BIDDING_OPENED',
        if (first && old.phase != 'bidding') 'AUCTION_STARTED',
        if (set != old.set || old.phase == 'break') 'SET_STARTED',
      },
      if ((old.paused || old.phase == 'break') && phase == 'bidding') 'AUCTION_RESUMED',
      if (!old.accelerated && accelerated) 'ACCELERATED_AUCTION_STARTED',
      if (phase == 'break' && old.phase != 'break') ...{'SET_COMPLETED', 'AUCTION_BREAK_STARTED'},
      if (sameLot(old) && phase == 'bidding' && leader != null && price != null && price != old.price) 'BID_ACCEPTED',
    };
  }
}

typedef RoomData = ({Cup cup, Lot? lot, int version});

/// Local diagnostics contain phrase IDs and aggregate counters only.
class AuctionAudioStats {
  int enabled = 0, muted = 0, failed = 0, interrupted = 0, discarded = 0, totalMs = 0, latencyMs = 0, playedCount = 0;
  final counts = <String, int>{}, categories = <String, int>{};
  int? _firstAt;
  int samples = 0;
  void duration(int ms) {
    totalMs += ms;
    samples++;
  }

  void played(AuctionCall call, int latency) {
    _firstAt ??= DateTime.now().millisecondsSinceEpoch;
    playedCount++;

    latencyMs += latency;
    counts.update(call.id, (n) => n + 1, ifAbsent: () => 1);
    categories.update(call.event, (n) => n + 1, ifAbsent: () => 1);
  }

  double get averageDurationMs => samples == 0 ? 0 : totalMs / samples;
  double get averageLatencyMs => playedCount == 0 ? 0 : latencyMs / playedCount;
  double get perMinute => _firstAt == null ? 0 : 60000 * playedCount / max(60000, DateTime.now().millisecondsSinceEpoch - _firstAt!);
  double get muteRate => enabled == 0 ? 0 : muted / enabled;
  int get repeats => playedCount - counts.length;
}
