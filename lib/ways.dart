/// How the three ways to play stand for this person, in the words the map of the home page and the menu share.
library;

import 'package:flutter/widgets.dart';

import 'legacy.dart';
import 'mine.dart';
import 'models.dart';
import 'room.dart';
import 'theme.dart';
import 'widgets.dart';
import 'world.dart';

/// [cup] is your running Gully Cup, and [teams] up to three of it, with yours in the middle.
typedef Ways = ({String glory, String immortal, String friendly, List<Worn> teams, CupSummary? cup});

Ways waysOf(BuildContext context, Mine mine) {
  final c = mine.career, regions = mine.world?.regions ?? const <Region>[];
  final cup = mine.yours.where((c) => c.status != 'finished').firstOrNull, room = _room(mine, cup?.id);
  final teams = room == null ? <Team>[] : [...room.cup.teams.where((t) => t.id != room.own?.id).take(2)];
  if (room?.own case final own?) teams.insert(teams.isEmpty ? 0 : 1, own);
  return (
    glory: _season(context, mine),
    immortal: c != null && regions.isEmpty
        ? 'The regions could not be loaded'
        : c?.franchise == null
        ? 'Eight crowns to win'
        : '${c!.crowns.length} of ${count(regions.length, 'crown')} won',
    friendly: cup == null
        ? 'Start or join a Gully Cup'
        : room != null
        ? '${cup.name}, ${standing(context, room)}'
        : '${cup.name}, ${cup.status == 'open' ? '${cup.managers} of ${cup.size} teams in' : stageOf[cup.status]?.$1.toLowerCase()}',
    teams: [for (final t in teams) (t.jersey, t.emblem)],
    cup: cup,
  );
}

/// Where a cup of yours is, to stand after its name: "3rd of 8 after 4 matches".
String standing(BuildContext context, Room room) {
  final cup = room.cup, at = cup.table.indexWhere((s) => s.team == room.own?.id);
  return switch (cup.status) {
    'open' when cup.auctionAt != null => 'auction ${whenMid(context, cup.auctionAt!)}',
    'open' => '${cup.teams.length} of ${cup.size} teams in',
    'auction' => 'the auction is on',
    'trading' => 'managers trade players',
    'signing' => 'managers sign off their squads',
    'playoffs' => 'the playoffs are on',
    'finished' => 'it is over',
    _ when at < 0 || cup.table[at].played == 0 => 'your first match comes next',
    _ => '${placeText(at + 1)} of ${cup.table.length} after ${count(cup.table[at].played, 'match', 'matches')}',
  };
}

/// Your division, and how its season stands.
String _season(BuildContext context, Mine mine) {
  final c = mine.career, f = c?.franchise;
  if (c == null || f == null) return 'Climb ten divisions';
  final now = c.glory, room = _room(mine, now?.cup);
  final how = now != null
      ? now.status == 'finished'
            ? 'through to the next round'
            : room != null
            ? standing(context, room)
            : now.kind == 'division'
            ? 'season ${now.cycle} is on'
            : '${now.name} is on'
      : c.since != null
      ? 'waiting for the draw'
      : c.championsSince != null
      ? 'registered for the Champions League'
      : c.can('enterSeason')
      ? 'season ${f.season} is ready'
      : 'season ${f.season}';
  return 'Division ${f.division}, $how';
}

Room? _room(Mine mine, int? cup) => mine.followed.where((r) => r.id == cup).firstOrNull;
