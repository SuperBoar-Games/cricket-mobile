/// What stands on the sand below a live match: the last ball, who is in the middle, both teams, the own tactics that count
/// now, and the pitch and the weather.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'cup.dart' show pitches;
import 'field.dart';
import 'game.dart';
import 'ground.dart';
import 'live.dart';
import 'match_room.dart';
import 'models.dart';
import 'motion.dart';
import 'oval.dart';
import 'plan.dart';
import 'scene.dart';
import 'scorecard.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

/// The last ball that everyone has seen to its end.
Ball? lastBall(MatchRoom room) => room.events.lastWhere((e) => e.ball != null, orElse: () => const Event({})).ball;

/// The ball that the words are about: the last one, or the one that is watched again.
Ball? _told(MatchRoom room) => room.again?.event.ball ?? lastBall(room);

/// A name and its value at the end of the row, or below the name when the letters are large.
class _Named extends StatelessWidget {
  const _Named(this.name, this.value, {this.about, this.lead, this.strong = true, this.wide = false, required this.last});
  final String name, value;
  final String? about;
  final Widget? lead;

  /// The value needs more room than the name.
  final bool wide;
  final bool strong, last;

  @override
  Widget build(BuildContext context) {
    final large = largeText(context);
    final text = Text(
      value,
      textAlign: large ? TextAlign.start : TextAlign.end,
      style: bold.copyWith(fontSize: 15, fontWeight: strong ? null : FontWeight.w500),
    );
    return SandRow(
      name,
      about: about,
      lead: lead,
      more: large ? text : null,
      end: large
          ? null
          : wide
          ? Expanded(flex: 2, child: text)
          : text,
      last: last,
    );
  }
}

class LiveFacts extends StatelessWidget {
  const LiveFacts(this.room, {super.key});
  final MatchRoom room;

  @override
  Widget build(BuildContext context) {
    final play = room.game.play!, you = room.game.you, last = _told(room);
    final now = [
      if (last != null) _LastBall(room, last),
      _Crease(room, play),
      if (play.result == null) ...[
        SandHead(phaseText(play), aside: Text(_overs(play))),
        RowCard([_Pressure(play.now.pressure)]),
        const SandHead('Reviews and timeouts'),
        RowCard([
          for (var side = 0; side < 2; side++)
            _Named(
              room.game.name(side),
              count(_reviews(play, side), 'review'),
              lead: Shirt(room.game.teams[side].jersey, null, size: 40),
              about: _timeouts(play, side),
              last: side == 1,
            ),
        ]),
      ],
    ];
    final own = [
      if (you?.team case final team?) _Tactics(room, play, team),
      if (you?.may('finish') ?? false)
        Padding(padding: const EdgeInsets.only(top: 14), child: Go('Finish innings for me', () => room.act('finish'), primary: false)),
    ];
    final about = MatchFacts(room.game), sky = _Conditions(room.game, play);
    return ColoredBox(
      color: Shade.sand,
      child: OnSand(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom),
          child: LayoutBuilder(
            builder: (_, box) {
              Widget column(List<Widget> rows) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
              return box.maxWidth < 640
                  ? column([...now, ...own, about, sky])
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 28,
                      children: [
                        Expanded(child: column([...now, about])),
                        Expanded(child: column([...own, sky])),
                      ],
                    );
            },
          ),
        ),
      ),
    );
  }

  static String _overs(Play play) {
    if (play.powerplay case final p?) return 'Over ${p['over']} of ${p['of']}';
    final overs = (play.cards.lastOrNull?.limit ?? 120) ~/ 6;
    return play.superOver ? '' : 'Over ${min(play.now.over + 1, overs)} of $overs';
  }

  static int _reviews(Play play, int side) {
    final card = play.cards.lastOrNull;
    return card == null ? 0 : card.extra(card.batting == side ? 'battingReviews' : 'bowlingReviews');
  }

  static String _timeouts(Play play, int side) {
    final Json t = play.side(side)['timeouts'] ?? const <String, dynamic>{};
    if (play.now.j['sharedTimeout'] case final int over when over > 0) return 'One timeout for both, after over $over';
    if (!play.timeouts) return 'No timeout';
    return (t['left'] ?? 0) == 0 ? 'Timeout used' : 'Timeout in overs ${t['from']} to ${t['to']}';
  }
}

/// Where the sand of [LiveFacts] begins, at the foot of the picture, so that it shows that there is more below.
class LiveMore extends StatelessWidget {
  const LiveMore(this.room, {super.key});
  final MatchRoom room;

  @override
  Widget build(BuildContext context) {
    final b = _told(room), last = room.film.value?.event, again = room.again != null;
    void go(double Function(ScrollPosition page) to) {
      final page = Scrollable.of(context).position;
      page
          .animateTo(to(page), duration: Motion.still ? const Duration(milliseconds: 1) : Motion.long, curve: Curves.easeInOutCubic)
          .ignore();
    }

    return OnSand(
      child: Padding(
        padding: const EdgeInsets.only(top: 7),
        child: Shore(
          child: Semantics(
            header: true,
            child: InkWell(
              onTap: () => go((page) => min(page.maxScrollExtent, page.viewportDimension * 0.9)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(b == null ? 'The match' : 'Ball ${b.over}.${b.number + 1}', style: big(20, color: Shade.dark)),
                      ),
                      if (last != null && room.game.play?.result != null)
                        Padding(
                          // Clear of the shoreline, which is lowest here.
                          padding: const EdgeInsets.fromLTRB(0, 10, 12, 6),
                          child: FilledButton(
                            style: secondOnSand,
                            onPressed: () {
                              room.replay(again ? null : last);
                              if (!again) go((_) => 0);
                            },
                            child: Text(again ? 'Stop' : 'Watch again'),
                          ),
                        ),
                      const Icon(Icons.expand_more, color: Shade.dark),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LastBall extends StatelessWidget {
  const _LastBall(this.room, this.ball);
  final MatchRoom room;
  final Ball ball;

  static const _longest = (
    'Thornbury to Velakoor: Velakoor c Fenwick b Thornbury',
    'Back of a length outside off, seaming away. Driven towards deep midwicket.',
  );

  @override
  Widget build(BuildContext context) {
    final b = ball, f = b.fielding, hit = b.contact == 'bat' || b.contact == 'edge';
    final said = ballText(b, Oval(room.game.edge, b.over.isOdd), context.who);
    final fielder = b.out?['fielder'] ?? f['dropped'] ?? f['misfielded'] ?? f['stopped'];
    Widget words(String first, String then) => Text.rich(
      TextSpan(
        text: '$first. ',
        style: bold.copyWith(fontSize: 16, color: Shade.dark),
        children: [
          TextSpan(
            text: then,
            style: sandText.copyWith(fontSize: 15, fontWeight: FontWeight.w400),
          ),
        ],
      ),
    );
    return SandCard([
      Stack(
        children: [
          // As long as they get, so that the page below stays where it is from ball to ball.
          Visibility.maintain(visible: false, child: ExcludeSemantics(child: words(_longest.$1, _longest.$2))),
          words(
            '${context.who(b.bowler)} to ${context.who(b.batter)}: ${b.out == null ? b.result : outText(b, context.who)}',
            '${deliveryText(b)}.${said.isEmpty ? '' : ' $said'}',
          ),
        ],
      ),
      const SizedBox(height: 12),
      Numbers([
        ('Speed', '${(b.track('speed') * 3.6).round()} km/h'),
        ('Distance', hit ? '${b.end.distance.round()} m' : 'Not hit'),
        ('Fielder', fielder == null ? 'None' : context.who(fielder)),
      ]),
    ]);
  }
}

/// The two batters with what they are worth against pace and spin, and who bowls to them how.
class _Crease extends StatelessWidget {
  const _Crease(this.room, this.play);
  final MatchRoom room;
  final Play play;

  static const Columns _bat = [('Runs', 46), ('Balls', 44), ('v pace', 50), ('v spin', 50)];
  static const Columns _bowl = [('Overs', 46), ('Runs', 44), ('Wickets', 58), ('Dots', 42)];

  String _kind(int side, String id) {
    final Json? bowls = room.game.teams[side].j['styles']?[id]?['bowls'];
    if (bowls == null) return '';
    final text = '${bowls['arm']} arm ${bowls['kind']}';
    return '${text[0].toUpperCase()}${text.substring(1)}';
  }

  @override
  Widget build(BuildContext context) {
    final now = play.now, card = play.cards.lastOrNull, own = card != null && card.batting == now.batting;
    final next = now.bowler ?? now.nextBowler;
    if ((card?.deliveries ?? 0) == 0) return _opens(context, now, next);
    // Until the next one is chosen, whoever bowled the last over stays.
    final bowler = next ?? (own ? lastBall(room)?.bowler : null), bowled = own ? card.bowler(bowler) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FigureTable('Batting', _bat, [
          for (final id in [now.striker, now.nonStriker])
            if (id != null && id.isNotEmpty)
              if (context.session.players[id] case final p)
                FigureLine(id, play.result != null ? null : (id == now.striker ? 'On strike' : 'Other end'), [
                  if (own ? card.batter(id) : null case final b? when b.balls > 0 || b.runs > 0) ...[
                    '${b.runs}',
                    '${b.balls}',
                  ] else ...[
                    '–',
                    '–',
                  ],
                  '${p?.bat['pace'] ?? ''}',
                  '${p?.bat['spin'] ?? ''}',
                ], _bat),
        ]),
        if (bowler != null && bowler.isNotEmpty)
          FigureTable('Bowling', _bowl, [
            FigureLine(
              bowler,
              _kind(1 - now.batting, bowler),
              bowled != null && (bowled.balls > 0 || bowled.runs > 0)
                  ? [oversText(bowled.balls), '${bowled.runs}', '${bowled.wickets}', '${bowled.dots}']
                  : const ['–', '–', '–', '–'],
              _bowl,
              main: 2,
            ),
          ]),
      ],
    );
  }

  static const Columns _opener = [('Timing', 56), ('Power', 50), ('v pace', 50), ('v spin', 50)];

  /// Who begins, while nobody has runs or overs yet.
  Widget _opens(BuildContext context, Crease now, String? bowler) {
    final players = context.session.players, bowls = players[bowler]?.bowl;
    final skills = [
      if (bowls?['style'] == 'pace') ...const [('Pace', 'pace', 44), ('Swing', 'swing', 48)] else ...const [
        ('Turn', 'turn', 44),
        ('Flight', 'flight', 48),
      ],
      ('Control', 'control', 56),
      ('Threat', 'wicketThreat', 52),
    ];
    final Columns columns = [for (final (name, _, wide) in skills) (name, wide.toDouble())];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FigureTable('Who opens', _opener, [
          for (final id in [now.striker, now.nonStriker])
            if (players[id]?.bat case final bat?)
              FigureLine(id!, id == now.striker ? 'Faces first' : 'Other end', [
                for (final skill in ['timing', 'power', 'pace', 'spin']) '${bat[skill]}',
              ], _opener),
        ]),
        if (bowls != null)
          FigureTable('Bowls first', columns, [
            FigureLine(bowler!, _kind(1 - now.batting, bowler), [for (final (_, skill, _) in skills) '${bowls[skill]}'], columns, main: 2),
          ]),
      ],
    );
  }
}

/// How much the batters feel it, in three steps.
class _Pressure extends StatelessWidget {
  const _Pressure(this.pressure);
  final double pressure;

  @override
  Widget build(BuildContext context) {
    final step = pressure < 0.3
        ? 0
        : pressure < 0.6
        ? 1
        : 2;
    return SandLine(
      last: true,
      child: Row(
        spacing: 12,
        children: [
          Text('Pressure', style: bold.copyWith(fontSize: 16)),
          Expanded(
            child: Row(
              spacing: 4,
              children: [
                for (var i = 0; i < 3; i++)
                  Expanded(
                    child: Container(
                      height: 10,
                      decoration: BoxDecoration(
                        color: i <= step ? Shade.dark : null,
                        border: Border.all(color: Shade.dark, width: 1.5),
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Text(const ['Low', 'Building', 'High'][step], style: bold.copyWith(fontSize: 15)),
        ],
      ),
    );
  }
}

/// What the own side has ordered and what counts until the next break. Nobody else is told.
class _Tactics extends StatelessWidget {
  const _Tactics(this.room, this.play, this.team);
  final MatchRoom room;
  final Play play;
  final Squad team;

  List? _field(BuildContext context) {
    final now = play.now, phase = now.fieldPhase;
    final Json set = team.inForce['fields']?[phase] ?? const <String, dynamic>{};
    final against = ((team.inForce['against'] as List?) ?? const []).cast<Json>();
    final own = against.where((a) => a['batter'] == now.striker).firstOrNull?['fields']?[phase];
    if (own != null) return own;
    final style = context.session.players[now.bowler ?? now.nextBowler]?.spins ?? false ? 'Spin' : 'Pace';
    final near = set[style.toLowerCase()];
    return now.over.isOdd ? set['far$style'] ?? near : near;
  }

  @override
  Widget build(BuildContext context) {
    final bats = play.now.batting == room.game.own, key = bats ? 'bat' : 'bowl', field = bats ? null : _field(context);
    final chosen = (team.inForce[key] as List?) ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SandHead(bats ? 'How you bat' : 'How you bowl'),
        RowCard([
          for (final (i, (name, _, _)) in phases.indexed)
            if (i < chosen.length)
              _Named(
                name,
                (bats ? batting.elementAtOrNull(chosen[i]) : bowling[chosen[i]]?.$1) ?? '',
                about: i == play.now.phase ? 'Now' : null,
                strong: i == play.now.phase,
                last: i == phases.length - 1,
              ),
        ]),
        if (field != null) ...[
          const SandHead('Your field'),
          SandCard([
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: FieldView(field, Oval(room.game.edge, play.now.over.isOdd)),
              ),
            ),
          ]),
        ],
      ],
    );
  }
}

/// Where and when a match is played, also before it begins; the toss once there is play.
class MatchFacts extends StatelessWidget {
  const MatchFacts(this.game, {super.key});
  final Game game;

  @override
  Widget build(BuildContext context) {
    final day = game.day, winner = game.tossWinner;
    if (day == null) return const SizedBox();
    final home = day['home'];
    final num late = day['delay']?['seconds'] ?? 0;
    final facts = [
      if (winner != null && game.tossChoice != null && game.play != null)
        ('Toss', '${game.name(winner)}, ${game.tossChoice == 'bat' ? 'bat first' : 'bowl first'}'),
      ('Ground', home is int && home < 2 ? game.name(home) : 'Neutral'),
      if (pitches[day['pitch']] case final pitch?) ('Pitch', pitch.$1.replaceAll(' pitch', '')),
      if (soils[day['soil']] case final soil?) ('Soil', soil.$1),
      if (day['start'] case final num start) ('Time', atGround(context, start)),
      if (late > 0) ('Late by', count((late / 60).round(), 'minute')),
      if (game.stop == 'rain') ('Covers', 'On'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SandHead('The match'),
        RowCard([for (final (i, (name, text)) in facts.indexed) _Named(name, text, wide: true, last: i == facts.length - 1)]),
      ],
    );
  }
}

/// The pitch and the weather, at the start and now.
class _Conditions extends StatelessWidget {
  const _Conditions(this.game, this.play);
  final Game game;
  final Play play;

  static const Columns _when = [('Start', 78), ('Now', 88)];

  static String _share(Object? x) => '${((x as num? ?? 0) * 100).round().clamp(0, 100)}%';
  static String _degrees(Object? x) => '${(x as num? ?? 0).round()}°C';
  static String _damp(num x) => x.abs() < 0.005 ? 'Same' : '${(x.abs() * 100).round()}% ${x < 0 ? 'drier' : 'damper'}';
  static String _rain(num x) => x > 0 ? '${x.toStringAsFixed(1)} mm/h' : 'None';

  @override
  Widget build(BuildContext context) {
    final day = game.day;
    if (day == null) return const SizedBox();
    final Json? was = day['first'], now = play.j['conditions'], air = play.j['air'], sky = day['forecast'];
    // A match that began on an older server has no readings of its start.
    String then(String Function(Json c) of) => was == null ? '' : of(was);
    return FigureTable('Conditions', _when, [
      for (final (name, start, value) in [
        if (sky != null) ('Temperature', _degrees(sky['temperature']), air == null ? '' : _degrees(air['temperature'])),
        if (sky != null) ('Humidity', _share(sky['humidity']), air == null ? '' : _share(air['humidity'])),
        if (now != null) ...[
          ('Pitch wear', then((c) => _share(c['wear'])), _share(now['wear'])),
          ('Damp in the pitch', '', _damp(now['damp'] ?? 0)),
          ('Dew', then((c) => _share(c['dew'])), _share(now['dew'])),
          ('Wet outfield', then((c) => _share(c['outfield'])), _share(now['outfield'])),
          ('Wet ball', then((c) => _share(c['ball'])), _share(now['ball'])),
          ('Rain', then((c) => _rain(c['rain'] ?? 0)), _rain(now['rain'] ?? 0)),
        ],
      ])
        FigureRow(name, _when, [start, value], main: 1),
      const WeatherCredit(),
    ]);
  }
}
