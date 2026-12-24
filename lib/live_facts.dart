/// What stands on the sand below a live match: the last ball, who is in the middle, both teams, the own tactics that count
/// now, and the pitch and the weather.
library;

import 'package:material_ui/material_ui.dart';

import 'cup.dart' show pitches;
import 'field.dart';
import 'game.dart';
import 'ground.dart';
import 'live.dart';
import 'match_room.dart';
import 'models.dart';
import 'oval.dart';
import 'plan.dart';
import 'scene.dart';
import 'scorecard.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

/// The last ball that everyone has seen to its end.
Ball? lastBall(MatchRoom room) => room.events.lastWhere((e) => e.ball != null, orElse: () => const Event({})).ball;

class LiveFacts extends StatelessWidget {
  const LiveFacts(this.room, {super.key});
  final MatchRoom room;

  @override
  Widget build(BuildContext context) {
    final play = room.game.play!, you = room.game.you, last = lastBall(room);
    final now = [
      if (last != null) _LastBall(room, last),
      _Crease(room, play),
      SandHead(phaseText(play), aside: Text(_overs(play))),
      _Pressure(play.now.pressure),
      const SandHead('Reviews and timeouts'),
      for (var side = 0; side < 2; side++)
        SandRow(
          room.game.name(side),
          lead: Shirt(room.game.teams[side].jersey, null, size: 40),
          about: _timeouts(play, side),
          end: Text(count(_reviews(play, side), 'review'), style: bold.copyWith(fontSize: 15)),
          last: side == 1,
        ),
    ];
    final day = [if (you?.team case final team?) _Tactics(room, play, team), _Day(room.game, play)];
    return ColoredBox(
      color: Shade.sand,
      child: OnSand(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom),
          child: LayoutBuilder(
            builder: (_, box) {
              Widget column(List<Widget> rows) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
              return box.maxWidth < 640
                  ? column([...now, ...day])
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 28,
                      children: [
                        Expanded(child: column(now)),
                        Expanded(child: column(day)),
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
    final limit = play.cards.lastOrNull?.limit ?? 120;
    return play.superOver ? '' : 'Over ${play.now.over + 1} of ${oversText(limit)}';
  }

  static int _reviews(Play play, int side) {
    final card = play.cards.lastOrNull;
    return card == null ? 0 : card.extra(card.batting == side ? 'battingReviews' : 'bowlingReviews');
  }

  static String _timeouts(Play play, int side) {
    final Json t = play.side(side)['timeouts'] ?? const <String, dynamic>{};
    if (play.now.j['sharedTimeout'] case final int over when over > 0) return 'One timeout for both, after over $over';
    if ((t['to'] ?? 0) == 0) return 'No timeout';
    return (t['left'] ?? 0) == 0 ? 'Timeout used' : 'Timeout in overs ${t['from']} to ${t['to']}';
  }
}

/// Where the sand of [LiveFacts] begins, at the foot of the picture, so that it shows that there is more below.
class LiveMore extends StatelessWidget {
  const LiveMore(this.room, {super.key});
  final MatchRoom room;

  @override
  Widget build(BuildContext context) {
    final b = lastBall(room);
    return OnSand(
      child: Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Shore(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 5, 16, 5),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(b == null ? 'The match' : 'Ball ${b.over}.${b.number + 1}', style: big(19, color: Shade.dark)),
                  ),
                ),
                const Icon(Icons.expand_more, color: Shade.dark),
              ],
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

  @override
  Widget build(BuildContext context) {
    final b = ball, f = b.fielding, hit = b.contact == 'bat' || b.contact == 'edge';
    final said = ballText(b, Oval(room.game.edge, b.over.isOdd), context.who);
    final fielder = b.out?['fielder'] ?? f['dropped'] ?? f['misfielded'] ?? f['stopped'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            text: '${context.who(b.bowler)} to ${context.who(b.batter)}: ${b.out == null ? b.result : outText(b, context.who)}. ',
            style: bold.copyWith(fontSize: 16, color: Shade.dark),
            children: [
              TextSpan(
                text: '${deliveryText(b)}.${said.isEmpty ? '' : ' $said'}',
                style: sandText.copyWith(fontSize: 15, fontWeight: FontWeight.w400),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Numbers([
          ('Speed', '${(b.track('speed') * 3.6).round()} km/h'),
          ('Distance', hit ? '${b.end.distance.round()} m' : 'Not hit'),
          ('Fielder', fielder == null ? 'None' : context.who(fielder)),
        ]),
      ],
    );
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
    final bowler = now.bowler ?? now.nextBowler, bowled = own ? card.bowler(bowler) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FigureHead('Batting', _bat),
        for (final id in [now.striker, now.nonStriker])
          if (id != null && id.isNotEmpty)
            if (context.session.players[id] case final p)
              FigureLine(id, id == now.striker ? 'On strike' : 'Other end', [
                '${own ? card.batter(id)?.runs ?? 0 : 0}',
                '${own ? card.batter(id)?.balls ?? 0 : 0}',
                '${p?.bat['pace'] ?? ''}',
                '${p?.bat['spin'] ?? ''}',
              ], _bat),
        if (bowler != null && bowler.isNotEmpty) ...[
          const FigureHead('Bowling', _bowl),
          FigureLine(
            bowler,
            _kind(1 - now.batting, bowler),
            [oversText(bowled?.balls ?? 0), '${bowled?.runs ?? 0}', '${bowled?.wickets ?? 0}', '${bowled?.dots ?? 0}'],
            _bowl,
            main: 2,
          ),
        ],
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
        for (final (i, (name, _, _)) in phases.indexed)
          if (i < chosen.length)
            SandRow(
              name,
              about: i == play.now.phase ? 'Now' : null,
              end: Text(
                (bats ? batting.elementAtOrNull(chosen[i]) : bowling[chosen[i]]?.$1) ?? '',
                style: bold.copyWith(fontSize: 15, fontWeight: i == play.now.phase ? FontWeight.w700 : FontWeight.w500),
              ),
              last: i == phases.length - 1,
            ),
        if (field != null) ...[
          const SandHead('Your field'),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: FieldView(field, Oval(room.game.edge, play.now.over.isOdd)),
            ),
          ),
        ],
      ],
    );
  }
}

class _Day extends StatelessWidget {
  const _Day(this.game, this.play);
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
    final home = day['home'], at = home is int && home < 2 ? 'the ground of ${game.name(home)}' : 'a neutral ground';
    final winner = game.tossWinner;
    // A match that began on an older server has no readings of its start.
    String then(String Function(Json c) of) => was == null ? '' : of(was);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FigureHead('Pitch and weather', _when),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            '${pitches[day['pitch']]?.$1 ?? 'Pitch'} at $at, ${(day['start'] as num? ?? 0) < 18 ? 'by day' : 'under lights'}.'
            '${winner == null || game.tossChoice == null ? '' : ' ${game.name(winner)} won the toss and ${game.tossChoice == 'bat' ? 'bat' : 'bowl'} first.'}',
            style: sandText,
          ),
        ),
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
      ],
    );
  }
}
