/// A team's ground: its strips and their soil, its shape and weather, and what happened there.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'controls.dart';
import 'cup.dart';
import 'models.dart';
import 'players.dart';
import 'report.dart' show Judged;
import 'room.dart';
import 'scene.dart';
import 'sections.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

const soils = {
  'red': ('Red', 'More bounce and pace'),
  'black': ('Black', 'Less bounce and pace'),
  'mixed': ('Mixed', 'Balanced bounce and pace'),
};

String _rope(Ground g) => '${{g.edge.reduce(min).round(), g.edge.reduce(max).round()}.join(' to ')} m';
String _outfield(Ground g) => g.outfield < 0.085
    ? 'Fast'
    : g.outfield < 0.105
    ? 'Medium'
    : 'Slow';

List<(String, String)> groundFacts(Ground g) => [('Boundaries', _rope(g)), ('Outfield', _outfield(g))];

/// Belongs beside all weather: the licence of the data asks for it.
class WeatherCredit extends StatelessWidget {
  const WeatherCredit({super.key});

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Semantics(
      link: true,
      child: TextButton(
        // As low as it goes: the card around it has its own margin.
        style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(48, 48), alignment: const Alignment(-1, 0.7)),
        onPressed: () => context.session.browse('https://open-meteo.com/'),
        child: Text('Weather data by Open-Meteo.com', style: tiny.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ),
    ),
  );
}

/// The weather that is expected for a match, and what of the ground counts in it.
class Outlook extends StatelessWidget {
  const Outlook(this.forecast, this.ground, {super.key});
  final Json forecast;
  final Ground ground;

  static const _compass = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];

  @override
  Widget build(BuildContext context) {
    final w = forecast;
    final num cloud = w['cloud'], wind = w['windSpeed'];
    String percent(String key) => '${((w[key] as num) * 100).round()}%';
    final sky = w['raining']
        ? 'Light rain'
        : cloud > 0.7
        ? 'Cloudy'
        : cloud > 0.3
        ? 'Some cloud'
        : 'Clear';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SandHead('$sky, ${(w['temperature'] as num).round()}°C'),
        SandCard([
          Numbers([
            ('Wind', wind < 0.8 ? 'Still' : '${(wind * 3.6).round()} km/h ${_compass[((w['windTowards'] as num) / 45).round() % 8]}'),
            ('Rain chance', percent('rainChance')),
            ('Dew chance', percent('dewChance')),
            ('Humidity', percent('humidity')),
            ...groundFacts(ground),
          ]),
          const WeatherCredit(),
        ]),
      ],
    );
  }
}

/// One strip, with [end] for what can be done with it.
class StripCard extends StatelessWidget {
  const StripCard(this.ground, this.strip, {super.key, this.end});
  final Ground ground;
  final Strip strip;
  final Widget? end;

  // Short enough for a phone, in the order the server gives them.
  static const _names = ['Batting', 'Seam', 'Spin', 'Bounce', 'Evenness', 'Pace'];

  @override
  Widget build(BuildContext context) {
    final s = strip;
    return SandPart(
      'Strip ${s.id}, ${pitches[s.type]!.$1.toLowerCase().replaceFirst(' pitch', '')}',
      aside: s.reserved
          ? const Judged('Reserved')
          : !s.usable
          ? const Judged('Resting')
          : s.warning
          ? const Tag('Not advised', color: Tone.warning, ink: Shade.dark)
          : const Judged('Ready', good: true),
      [
        Text('${soils[s.soil]!.$1} soil, condition ${s.condition.round()}%', style: sandText),
        const SizedBox(height: 10),
        Ratings(null, [for (final (i, n) in _names.indexed) (n, s.attributes[i] * 10)]),
        if (end != null) ...[const SizedBox(height: 14), end!],
      ],
    );
  }
}

/// Plays a match on [strip], if the person is sure: the choice is final. The curator's warning is shown and has to be taken.
Future<bool> useStrip(BuildContext context, Room room, int fixture, Strip strip) async {
  Future<bool> sure(String body, String yes) => confirm(context, title: 'Use strip ${strip.id}?', body: body, yes: yes);
  Future<void> send(bool accept) => room.act('strip', 'PUT', 'fixtures/$fixture/strip', {'strip': strip.id, 'acceptWarning': accept});
  if (!strip.warning && !await sure('You cannot change the strip of this match afterwards.', 'Use it')) return false;
  try {
    await send(false);
  } on Refused catch (e) {
    if (e.code != 'strip_warning') rethrow;
    if (!context.mounted || !await sure('${e.message} You cannot change it afterwards.', 'Use it anyway')) return false;
    await send(true);
  }
  return true;
}

class GroundPage extends StatelessWidget {
  const GroundPage(this.room, this.team, {super.key});
  final Room room;
  final int team;

  @override
  Widget build(BuildContext context) => ScenePage(
    title: room.cup.team(team)?.ground ?? '',
    about: room.cup.team(team)?.name,
    body: ListenableBuilder(
      listenable: room,
      builder: (context, _) => Fetch(
        '/v1/cups/${room.id}/teams/$team/ground',
        version: room.version,
        around: (blank) => Beach(child: blank),
        (context, answer, again) {
          final g = Ground(answer), r = g.record!, own = team == room.you.team && room.you.can('soil');
          return SandList('ground $team', refresh: again, [
            SandPart('The field', [
              Numbers([...groundFacts(g), ('Altitude', '${g.altitude.round()} m')]),
            ]),
            Fetch('/v1/climates', instead: _climate, (context, answer, _) {
              final Json c = (answer['climates'] as List).firstWhere((c) => c['id'] == g.climate);
              String percent(String key) => '${((c[key] as num) * 100).round()}%';
              return SandPart(c['label'], [
                Numbers([
                  ('Afternoons', '${(c['afternoon'] as num).round()}°C'),
                  ('Evenings', '${(c['evening'] as num).round()}°C'),
                  ('Humidity', percent('humidity')),
                  ('Rainy days', percent('wetDays')),
                  ('Dewy evenings', percent('dewyEvenings')),
                  ('Cloud', percent('cloud')),
                ]),
                const SizedBox(height: 12),
                Text(c['note'], style: sandText),
                const WeatherCredit(),
              ]);
            }),
            if (r['matches'] > 0)
              SandPart(count(r['matches'], 'match here', 'matches here'), [
                Numbers([
                  ('Won', '${r['won']}'),
                  ('Lost', '${r['lost']}'),
                  ('First innings', '${r['firstInnings'] ?? '-'}'),
                  ('Batting first won', '${r['battingFirst']}'),
                  ('Chasing won', '${r['chasing']}'),
                ]),
                const SizedBox(height: 12),
                Numbers([('Wickets to pace', '${r['paceWickets']}'), ('Wickets to spin', '${r['spinWickets']}')]),
              ]),
            SandPart('Pitch strips', [
              SandMore('How a strip wears', last: true, [
                Text(
                  'Each home match wears the strip it is played on, and that strip then rests.'
                  '${own ? ' Its soil is fixed once it is used for a match.' : ''}',
                  style: sandText,
                ),
              ]),
            ]),
            for (final s in g.strips)
              StripCard(
                g,
                s,
                end: !own || s.soilFixed
                    ? null
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 6,
                        children: [
                          Segments(
                            [for (final (name, _) in soils.values) name],
                            {soils.keys.toList().indexOf(s.soil)},
                            (i) => attempt(
                              context,
                              () => room.act('soil', 'PUT', 'team/soil', {'strip': s.id, 'soil': soils.keys.elementAt(i)}),
                            ),
                          ),
                          Text(soils[s.soil]!.$2, style: sandText),
                        ],
                      ),
              ),
          ]);
        },
      ),
    ),
  );

  static Widget _climate(BuildContext context, String? error) => error == null
      ? const SandPart('Climate', [SizedBox(height: 120, child: Loading())])
      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const SandHead('Climate'), Notice(error, warn: true)]);
}

/// Numbers over their names, three in a row.
class Numbers extends StatelessWidget {
  const Numbers(this.rows, {super.key});
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => Grid(
    columns: largeText(context) ? 2 : 3,
    gap: 12,
    children: [
      for (final (name, value) in rows)
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: big(20)),
              Text(name, style: sandText.copyWith(fontSize: 13)),
            ],
          ),
        ),
    ],
  );
}
