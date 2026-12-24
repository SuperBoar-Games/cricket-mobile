/// What an auction sounds and feels like: one cue for each change.
library;

import 'package:flutter/services.dart';

import 'room.dart';
import 'session.dart';

typedef Moment = ({String? player, int round, int? leader, bool bidding, int results});

Moment? momentOf(Room room) {
  final lot = room.loaded ? room.cup.auction : null;
  if (lot == null) return null;
  return (player: lot.player, round: lot.round, leader: lot.leader, bidding: lot.phase == 'bidding', results: room.cup.results.length);
}

enum Cue {
  lot('lot'),
  bid('bid'),
  own('own', HapticFeedback.lightImpact),
  outbid('outbid', HapticFeedback.heavyImpact),
  sold('sold'),
  bought('sold', HapticFeedback.vibrate),
  unsold('unsold');

  const Cue(this.sound, [this.buzz]);
  final String sound;
  final Future<void> Function()? buzz;
}

/// Only the newest change counts, so coming back after a break does not set off a burst.
Cue? cueFor(Moment? before, Moment? after, {int? you, int? buyer}) {
  if (before == null || after == null || !after.bidding && after.results == before.results) return null;
  if (after.results > before.results) {
    return buyer == null
        ? Cue.unsold
        : buyer == you
        ? Cue.bought
        : Cue.sold;
  }
  if (after.player != before.player || after.round != before.round || !before.bidding) return Cue.lot;
  if (after.leader == before.leader || after.leader == null) return null;
  if (after.leader == you) return Cue.own;
  return before.leader == you && you != null ? Cue.outbid : Cue.bid;
}

/// Follows a room and plays its cues until the function it returns is called.
void Function() feel(Room room, Session session) {
  final who = Object();
  Moment? before;
  void hear() {
    final now = momentOf(room);
    final cue = cueFor(
      before,
      now,
      you: now == null ? null : room.you.team,
      buyer: room.loaded ? room.cup.results.firstOrNull?.team : null,
    );
    if ((before == null) != (now == null)) session.keepAwake(who, now != null);
    before = now;
    if (cue != null) session.play(cue.sound, cue.buzz);
  }

  room.addListener(hear);
  // A room that is already open is in the middle of its auction, and may have nothing new to say for a while.
  if (room.loaded) hear();
  return () {
    room.removeListener(hear);
    session.keepAwake(who, false);
  };
}
