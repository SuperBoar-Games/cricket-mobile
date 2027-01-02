/// The eleven somebody last set up with each ready squad, kept on their phone for the next quick match.
library;

import 'dart:async';
import 'dart:convert';

import 'api.dart';
import 'models.dart';
import 'team_sheet.dart';

final _file = Kept('teams');
final _teams = <String, Json>{};
Future<void>? _read;

Future<void> readKeptTeams() => _read ??= _file.read().then((found) {
  if (found case final Json teams) {
    for (final MapEntry(:key, :value) in teams.entries) {
      if (value is Json) _teams.putIfAbsent(key, () => value);
    }
  }
});

/// The team of the squad [id], as long as all who play are still in it.
Json? keptTeam(String id, List<String> players) {
  final kept = _teams[id], xi = kept?['xi'] as List?;
  return xi != null && xi.length == Sheet11.most && xi.every(players.contains) ? kept : null;
}

void keepTeam(String id, Json sheet) {
  _teams[id] = jsonDecode(jsonEncode(sheet)) as Json;
  unawaited(_file.write('', jsonEncode(_teams)));
}

/// Without the fields for batters who do not play against it, which the server refuses.
Json sheetAgainst(Json sheet, List<String> rivals) => {
  ...sheet,
  if (sheet['against'] case final List against)
    'against': [
      for (final a in against)
        if (rivals.contains(a['batter'])) a,
    ],
};
