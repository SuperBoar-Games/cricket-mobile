/// A team's ground: its strips and their soil, its shape and weather, and what happened there.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'cup.dart';
import 'cup_matches.dart' show byTime;
import 'fixtures.dart' show openFixture;
import 'models.dart';
import 'oval.dart' show Oval, pitchLength;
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

/// "Clear, 32°C"
String skyText(Json forecast) {
  final num cloud = forecast['cloud'];
  final sky = forecast['raining']
      ? 'Light rain'
      : cloud > 0.7
      ? 'Cloudy'
      : cloud > 0.3
      ? 'Some cloud'
      : 'Clear';
  return '$sky, ${(forecast['temperature'] as num).round()}°C';
}

/// The ground of a match from above beside the weather and what of its shape counts, and below them what there is to say
/// about the [strip].
class MatchGround extends StatelessWidget {
  const MatchGround(this.ground, this.forecast, this.strip, {super.key, this.chosen});
  final Ground ground;
  final Json forecast;
  final List<Widget> strip;

  /// The number of the strip that is played on.
  final int? chosen;

  static const _compass = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];

  @override
  Widget build(BuildContext context) {
    final w = forecast, large = largeText(context), field = Field(ground, chosen: chosen);
    final num wind = w['windSpeed'];
    String percent(String key) => '${((w[key] as num) * 100).round()}%';
    final numbers = Numbers(columns: 2, [
      ('Wind', wind < 0.8 ? 'Still' : '${(wind * 3.6).round()} km/h ${_compass[((w['windTowards'] as num) / 45).round() % 8]}'),
      ('Rain chance', percent('rainChance')),
      ('Dew chance', percent('dewChance')),
      ('Humidity', percent('humidity')),
      ...groundFacts(ground),
    ]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (large) ...[
          Center(child: SizedBox(width: 200, child: field)),
          const SizedBox(height: 12),
          numbers,
        ] else
          Row(
            spacing: 14,
            children: [
              SizedBox(width: 132, child: field),
              Expanded(child: numbers),
            ],
          ),
        const SizedBox(height: 14),
        ...strip,
        const WeatherCredit(),
      ],
    );
  }
}

/// A ground from above with its strips beside each other in the colour of their soil, wider than they are, so that one sees
/// them. Beside the [chosen] one the others are pale, and without it those that cannot be played on now.
class Field extends StatelessWidget {
  const Field(this.ground, {super.key, this.chosen});
  final Ground ground;
  final int? chosen;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: '${ground.name} from above${chosen == null ? '' : ', strip $chosen is played on'}',
    child: RepaintBoundary(
      child: AspectRatio(aspectRatio: 1.06, child: CustomPaint(painter: _FieldPainter(ground, chosen))),
    ),
  );
}

class _FieldPainter extends CustomPainter {
  _FieldPainter(this.ground, this.chosen);
  final Ground ground;
  final int? chosen;

  @override
  void paint(Canvas canvas, Size size) {
    if (ground.edge.isEmpty) return;
    // Drawn at one size and then made smaller, so that the rope and the rim keep their share.
    const whole = Size.square(360);
    final oval = Oval(ground.edge, false), rope = [for (final p in oval.rope) oval.on(p, whole)];
    var box = Rect.fromPoints(rope.first, rope.first);
    for (final p in rope) {
      box = box.expandToInclude(Rect.fromPoints(p, p));
    }
    box = box.inflate(8);
    final scale = min(size.width / box.width, size.height / box.height);
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale)
      ..translate(-box.center.dx, -box.center.dy);
    oval.paint(canvas, whole);
    if (ground.strips.isEmpty) return;
    final metre = whole.width / (2 * oval.reach), square = Size(_StripsPainter.wide(ground.strips.length), pitchLength + 10) * metre;
    canvas
      ..save()
      ..translate(oval.on(Offset.zero, whole).dx - square.width / 2, oval.on(const Offset(0, -5), whole).dy);
    _StripsPainter(ground.strips, chosen, numbers: scale > 0.5).paint(canvas, square);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FieldPainter old) => old.ground.j != ground.j || old.chosen != chosen;
}

const _soilColours = {'red': Color(0xffa3522f), 'black': Color(0xff5a4d43), 'mixed': Color(0xff9a6f42)};

/// The strips on the lighter grass of the square.
class _StripsPainter extends CustomPainter {
  const _StripsPainter(this.strips, this.chosen, {this.numbers = false});
  final List<Strip> strips;
  final int? chosen;
  final bool numbers;

  /// In metres, the grass around them too.
  static double wide(int strips) => 7.0 * strips + 5;

  @override
  void paint(Canvas canvas, Size size) {
    final metre = size.width / wide(strips.length), high = size.height / metre;
    canvas
      ..save()
      ..scale(metre)
      ..drawRRect(RRect.fromLTRBR(0, 0, size.width / metre, high, const Radius.circular(2)), Paint()..color = const Color(0xff7fb865));
    for (final (i, s) in strips.indexed) {
      final soil = _soilColours[s.soil]!, pale = chosen == null ? !s.usable : s.id != chosen, left = 2.5 + 7.0 * i;
      canvas.drawRRect(
        RRect.fromLTRBR(left + 0.4, 2.5, left + 6.6, high - 2.5, const Radius.circular(0.6)),
        Paint()..color = pale ? Color.lerp(const Color(0xffdfc078), soil, 0.6)! : soil,
      );
      if (!numbers) continue;
      final words = TextPainter(
        text: TextSpan(
          text: '${s.id}',
          style: big(6, color: Shade.cream, height: 1),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      words
        ..paint(canvas, Offset(left + 3.5 - words.width / 2, high / 2 - words.height / 2))
        ..dispose();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StripsPainter old) => old.strips != strips || old.chosen != chosen;
}

/// One strip, with [end] for what can be done with it.
class StripCard extends StatelessWidget {
  const StripCard(this.ground, this.strip, {super.key, this.end});
  final Ground ground;
  final Strip strip;
  final Widget? end;

  static String nameOf(Strip s) => 'Strip ${s.id}, ${pitches[s.type]!.$1.toLowerCase().replaceFirst(' pitch', '')}';

  /// Whether it can be played on.
  static String stateOf(Strip s) => s.reserved
      ? 'Reserved'
      : !s.usable
      ? 'Resting'
      : s.warning
      ? 'Not advised'
      : 'Ready';
  static Widget signOf(Strip s) => switch (stateOf(s)) {
    'Not advised' && final state => Tag(state, color: Tone.warning, ink: Shade.dark),
    final state => Judged(state, good: state == 'Ready' ? true : null),
  };

  @override
  Widget build(BuildContext context) {
    final s = strip;
    return SandPart(nameOf(s), aside: signOf(s), [
      Row(
        spacing: 12,
        children: [
          // Where it lies among the others, in the colour of its soil.
          CustomPaint(size: const Size(56, 42), painter: _StripsPainter(ground.strips, s.id)),
          Expanded(child: Text(stripAbout(s), style: sandText)),
        ],
      ),
      const SizedBox(height: 12),
      StripRatings(s),
      if (end != null) ...[const SizedBox(height: 14), end!],
    ]);
  }
}

/// "Red soil, condition 75%"
String stripAbout(Strip s) => '${soils[s.soil]!.$1} soil, condition ${s.condition.round()}%';

/// What a strip does for whom.
class StripRatings extends StatelessWidget {
  const StripRatings(this.strip, {super.key});
  final Strip strip;

  // Short enough for a phone, in the order the server gives them.
  static const _names = ['Batting', 'Seam', 'Spin', 'Bounce', 'Evenness', 'Pace'];

  @override
  Widget build(BuildContext context) => Ratings(null, [for (final (i, n) in _names.indexed) (n, strip.attributes[i] * 10)]);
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
        loading: const Loading('Loading the ground', [Pale.list]),
        around: (blank) => Beach(child: blank),
        (context, answer, again) {
          final g = Ground(answer), r = g.record!, own = team == room.you.team && room.you.can('soil');
          return SandList('ground $team', refresh: again, [
            Center(child: SizedBox(width: 290, child: Field(g))),
            const SizedBox(height: 12),
            SandCard([
              Numbers([...groundFacts(g), ('Altitude', '${g.altitude.round()} m')]),
            ]),
            if (g.historic case final past?) _past(context, past),
            SandPart('Pitch strips', [
              for (final s in g.strips)
                SandMore(
                  StripCard.nameOf(s),
                  name: 'strip $team ${s.id}',
                  about: [
                    if (largeText(context)) StripCard.stateOf(s),
                    stripAbout(s),
                  ].join('. ').replaceFirst('condition ', 'condition\u00a0'),
                  // As wide for every state, so that the arrows stand below each other.
                  end: largeText(context)
                      ? null
                      : SizedBox(
                          width: MediaQuery.textScalerOf(context).scale(95),
                          child: Align(alignment: Alignment.centerRight, child: StripCard.signOf(s)),
                        ),
                  [
                    StripRatings(s),
                    if (g.historic != null) ..._ahead(context, s),
                    if (own && !s.soilFixed) ...[const SizedBox(height: 14), _Soil(room, s)],
                  ],
                ),
              SandMore('How a strip wears', last: true, [
                Text(
                  'Each home match wears its strip, which then rests.'
                  '${own ? ' You choose the soil of a strip until it is used for a match.' : ''}',
                  style: sandText,
                ),
              ]),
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
            if (g.historic != null) _records(r) else const SizedBox.shrink(),
            _History(room, team),
          ]);
        },
      ),
    ),
  );

  /// What a stadium with a past is known for.
  Widget _past(BuildContext context, Json past) => SandPart(past['reputation'], [
    Text(past['history'], style: sandText),
    const SizedBox(height: 6),
    Text('${past['identity']} ${past['slogan']}', style: sandText),
    const SizedBox(height: 12),
    Facts([
      ('Home franchise', room.cup.team(team)?.name ?? ''),
      ('Established', '${past['established']}'),
      ('Capacity', MaterialLocalizations.of(context).formatDecimal(past['capacity'])),
      ('Atmosphere', '${past['atmosphere']}'),
    ]),
  ]);

  /// The matches still to be played on a strip.
  List<Widget> _ahead(BuildContext context, Strip s) {
    final ahead = [
      for (final f in room.cup.fixtures)
        if (f.host == team && f.strip == s.id && f.result == null) f,
    ]..sort(byTime);
    return [
      if (ahead.isNotEmpty) const SizedBox(height: 10),
      for (final f in ahead)
        SandRow(
          'Round ${f.round}',
          about: f.startsAt == null ? null : when(context, f.startsAt!),
          last: f == ahead.last,
          onTap: () => openFixture(context, room, f),
        ),
    ];
  }

  static Widget _records(Json r) => SandPart('Stadium records', [
    if (r['matches'] == 0)
      Text('Records appear after the first completed match.', style: sandText)
    else
      Facts([
        ('Matches hosted', '${r['matches']}'),
        ('Average first innings', '${r['firstInnings'] ?? '—'}'),
        ('Wins batting first', '${r['battingFirst']}'),
        ('Wins chasing', '${r['chasing']}'),
        ('Pace wickets', '${r['paceWickets']}'),
        ('Spin wickets', '${r['spinWickets']}'),
      ]),
  ]);

  static Widget _climate(BuildContext context, String? error) => error == null
      ? const SandPart('Climate', [SizedBox(height: 120, child: Loading.rows('Loading the climate'))])
      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const SandHead('Climate'), Notice(error, warn: true)]);
}

/// What the manager of a team has done here and in all cups: matches on this ground, against whom, finals and awards.
class _History extends StatelessWidget {
  const _History(this.room, this.team);
  final Room room;
  final int team;

  static const Columns _met = [('Played', 52), ('Won', 40), ('Lost', 40), ('Tied', 40)];
  static const _results = {'won': 'Champions', 'lost': 'Runners-up', 'to play': 'To play'};

  @override
  Widget build(BuildContext context) => Fetch(
    '/v1/cups/${room.id}/teams/$team/history',
    version: room.version,
    instead: (_, error) => error == null
        ? const SandPart('Matches here', [SizedBox(height: 120, child: Loading.rows('Loading the matches here'))])
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const SandHead('Matches here'), Notice(error, warn: true)]),
    (context, answer, _) {
      final Json r = answer['ground'];
      List<Json> list(String key) => (answer[key] as List? ?? const []).cast<Json>();
      final finals = list('finals'), awards = list('fairPlayAwards'), rivals = list('rivals');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SandPart('Matches here', [
            if (r['matches'] == 0)
              Text('No matches played here yet.', style: sandText)
            else
              Numbers([
                ('Matches', '${r['matches']}'),
                ('Won', '${r['won']}'),
                ('Lost', '${r['lost']}'),
                ('Tied', '${r['tied'] ?? 0}'),
                ('Won batting first', '${r['battingFirst']}'),
                ('Won chasing', '${r['chasing']}'),
                ('Usual first innings', '${r['firstInnings'] ?? 'None yet'}'),
                ('Pace wickets', '${r['paceWickets']}'),
                ('Spin wickets', '${r['spinWickets']}'),
              ]),
          ]),
          if (rivals.isNotEmpty) ...[
            FigureTable('Against other managers', _met, [
              for (final x in rivals)
                FigureRow(x['name'], _met, ['${x['played']}', '${x['won']}', '${x['lost']}', '${x['tied']}'], main: 1),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('In all cups', style: sandText),
            ),
          ],
          SandPart(
            'Finals',
            aside: finals.isEmpty ? null : Text('${count(answer['titles'], 'title')} from ${count(finals.length, 'final')}'),
            [
              if (finals.isEmpty) Text('${room.cup.team(team)?.manager ?? 'This team'} has not reached a final yet.', style: sandText),
              for (final f in finals)
                SandRow(
                  f['name'],
                  about: f['team'],
                  end: Text(_results[f['result']] ?? '', style: sandText),
                  onTap: () => open<void>(context, CupPage(CupLink(f['cup']))).ignore(),
                  last: f == finals.last,
                ),
            ],
          ),
          if (awards.isNotEmpty)
            SandPart('Awards', [
              for (final a in awards)
                SandRow(
                  'Fair Play Award',
                  about: a['name'],
                  onTap: () => open<void>(context, CupPage(CupLink(a['cup']))).ignore(),
                  last: a == awards.last,
                ),
            ]),
        ],
      );
    },
  );
}

/// The soil of a strip of your own ground, while it can be chosen.
class _Soil extends StatelessWidget {
  const _Soil(this.room, this.strip);
  final Room room;
  final Strip strip;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      Segments(
        [for (final (name, _) in soils.values) name],
        {soils.keys.toList().indexOf(strip.soil)},
        (i) => attempt(context, () => room.act('soil', 'PUT', 'team/soil', {'strip': strip.id, 'soil': soils.keys.elementAt(i)})),
      ),
      Text(soils[strip.soil]!.$2, style: sandText),
    ],
  );
}

/// Numbers over their names, three in a row or as many as [columns] says.
class Numbers extends StatelessWidget {
  const Numbers(this.rows, {super.key, this.columns = 3});
  final List<(String, String)> rows;
  final int columns;

  @override
  Widget build(BuildContext context) => Grid(
    columns: largeText(context) ? 2 : columns,
    gap: 12,
    children: [
      for (final (name, value) in rows)
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // A long name gets smaller instead of breaking, and the row keeps its height.
              SizedBox(
                height: MediaQuery.textScalerOf(context).scale(20) * 1.1,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value, style: big(20)),
                ),
              ),
              Text(name, style: sandText.copyWith(fontSize: 13)),
            ],
          ),
        ),
    ],
  );
}
