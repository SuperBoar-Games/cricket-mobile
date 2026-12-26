/// What a finished match comes down to: the result, the awards, what the time-outs were worth, and the analysis. The server
/// works all of it out.
library;

import 'package:material_ui/material_ui.dart';

import 'analysis.dart';
import 'api.dart';
import 'game.dart';
import 'match_room.dart';
import 'models.dart';
import 'players.dart';
import 'scene.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

/// Null when there is none, as for a match without a ball, or once nobody is [here] any more. With [always] a refusal is not
/// the last word: the awards are worked out just after the result. [lost] hears of a server that never answered.
Future<Json?> _ask(Future<Json?> Function() read, bool Function() here, {bool always = false, VoidCallback? lost}) async {
  for (var i = 0; here() && i < 6; i++) {
    try {
      return await read();
    } on Exception catch (e) {
      if (e is Refused && !always) return null;
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }
  if (here()) lost?.call();
  return null;
}

/// The awards of a match in a cup, and what each player's match was worth.
Future<Json?> awardsOf(MatchRoom room, bool Function() here) => _ask(
  () async {
    final path = room.awards;
    return path == null ? null : await room.api.get(path);
  },
  here,
  always: true,
);

/// The side that is team [id] of the cup: a player can be in both squads, so the player alone does not tell it.
Side? teamOf(Game game, int? id) => id == null ? null : game.teams.where((t) => t.id == id).firstOrNull;

/// Both sides at the shore with what they scored, the winner in front.
class ResultScene extends StatelessWidget {
  const ResultScene(this.game, {super.key});
  final Game game;

  @override
  Widget build(BuildContext context) {
    final cards = (game.play?.cards ?? const <Innings>[]).take(2), winner = game.play?.result?.winner;
    // Without a ball there are no innings, but still two sides.
    final sides = [
      for (final c in cards) (c.batting, c),
      for (var i = cards.length; i < 2; i++) (cards.isEmpty ? i : 1 - cards.first.batting, null),
    ];
    Widget side(int batting, Innings? card, bool end) {
      final overs = card == null ? 'did not bat' : countOvers(card.balls), all = card?.allOut ?? false;
      return Column(
        crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          MergeSemantics(
            child: Semantics(
              label: game.name(batting),
              child: Column(
                crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  if (card != null) Text(card.at(card.runs, card.wickets, tight: true), style: big(32, color: Shade.dark)),
                  Text(all ? 'all out, $overs' : overs, style: const TextStyle(fontSize: 14, height: 1.25, color: Shade.dark)),
                ],
              ),
            ),
          ),
          const Spacer(),
          Shirt(game.teams[batting].jersey, null, size: winner == null ? 102 : (winner == batting ? 114 : 92)),
        ],
      );
    }

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: SizedBox(
        height: 196,
        child: CustomPaint(
          painter: const FarShore(Offset(195, 146), 56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [for (final (i, (batting, card)) in sides.indexed) side(batting, card, i == 1)],
            ),
          ),
        ),
      ),
    );
  }
}

/// How it ended, in words, and who was the best.
class Verdict extends StatelessWidget {
  const Verdict(this.game, this.awards, {super.key});
  final Game game;
  final Future<Json?> awards;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 14),
    child: Column(
      spacing: 4,
      children: [
        Text(game.play?.result?.text(game) ?? 'The match is over', textAlign: TextAlign.center, style: big(26)),
        if (game.play?.superOver ?? false)
          Text(
            'Super Over: ${[for (final c in game.play!.cards.skip(2)) '${game.name(c.batting)} ${c.score}'].join(', ')}',
            textAlign: TextAlign.center,
            style: sandText,
          ),
        // Its line is there while the awards of a cup are worked out.
        if (game.j['fixture'] != null)
          FutureBuilder(
            future: awards,
            builder: (context, got) {
              final won = got.data?['awards'], best = context.session.players[won?['playerOfTheMatch']];
              return Text(
                best == null
                    ? ''
                    : 'Player of the match: ${[best.name, ?teamOf(game, won['teams']?['playerOfTheMatch'])?.name].join(', ')}',
                textAlign: TextAlign.center,
                style: sandText.copyWith(fontSize: 15),
              );
            },
          ),
      ],
    ),
  );
}

class ReportTab extends StatefulWidget {
  const ReportTab(this.room, this.awards, {super.key});
  final MatchRoom room;
  final Future<Json?> awards;

  @override
  State<ReportTab> createState() => _ReportTabState();
}

class _ReportTabState extends State<ReportTab> with AutomaticKeepAliveClientMixin {
  late Json? _analysis = widget.room.had('analysis');
  late bool _asked = _analysis != null;
  bool _lost = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    widget.room.judge();
    _analyse();
  }

  /// The story of the match is there only once its last ball was shown to everybody, so without it this asks once more.
  Future<void> _analyse() async {
    for (var i = 0; i < 2; i++) {
      final found = await _ask(() async => await widget.room.read('analysis', again: i > 0), () => mounted, lost: () => _lost = true);
      if (!mounted) return;
      setState(() {
        _analysis = found ?? _analysis;
        _asked = true;
      });
      if (found == null || found['story'] != null) return;
      await Future<void>.delayed(const Duration(seconds: 5));
      if (!mounted) return;
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Beach(
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          FutureBuilder(
            future: widget.awards,
            builder: (_, got) => got.data == null ? const SizedBox.shrink() : _Awards(widget.room.game, got.data!),
          ),
          if (widget.room.timeouts case final judged? when judged['state'] != 'lost') _Timeouts(judged),
          if (_analysis case final found?)
            Analysis(widget.room.game, found)
          else if (!_asked)
            const Padding(padding: EdgeInsets.only(top: 12), child: Loading.part('Loading the analysis', [Pale.cards]))
          else
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: _lost
                  ? const Notice('The analysis could not be loaded.', warn: true)
                  : const SandCard([Text('There is no analysis of this match.', style: sandText)]),
            ),
        ],
      ),
    );
  }
}

class _Timeouts extends StatelessWidget {
  const _Timeouts(this.judged);
  final Json judged;

  @override
  Widget build(BuildContext context) {
    final called = (judged['timeouts'] as List).cast<Json>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SandHead('Your timeouts'),
        SandCard([
          for (final t in called)
            SandRow(
              '${t['innings'] == 0 ? 'First' : 'Second'} innings, over ${t['over']}',
              end: switch (t['verdict']) {
                'helped' => const Judged('Helped', good: true),
                'hurt' => const Judged('Hurt', good: false),
                _ => const Judged('No clear effect'),
              },
              last: t == called.last,
            ),
          Padding(
            padding: EdgeInsets.only(top: called.isEmpty ? 0 : 6),
            child: Text(
              judged['state'] == 'working'
                  ? 'The rest of the match is played again with and without them. This takes some seconds.'
                  : called.isEmpty
                  ? 'You called none in this match.'
                  : 'Judged by playing on ${called.first['runs']} times with and without each.',
              style: sandText,
            ),
          ),
        ]),
      ],
    );
  }
}

/// A verdict on sand: green when it was [good], red when it was not, and plain when nobody can say.
class Judged extends StatelessWidget {
  const Judged(this.text, {super.key, this.good});
  final String text;
  final bool? good;

  @override
  Widget build(BuildContext context) => switch (good) {
    true => Tag(text, color: const Color(0xff24562e), ink: Shade.cream),
    false => Tag(text, color: Tone.dangerFill, ink: Shade.cream),
    null => Tag(text, color: Shade.line, ink: Shade.dark),
  };
}

class _Awards extends StatelessWidget {
  const _Awards(this.game, this.answer);
  final Game game;
  final Json answer;

  static const _titles = {
    'playerOfTheMatch': 'Player of the match',
    'batter': 'Best batter',
    'bowler': 'Best bowler',
    'fielder': 'Best fielder',
  };
  static const Columns _figure = [('Figure', 92)];

  @override
  Widget build(BuildContext context) {
    final Json awards = answer['awards'] ?? const <String, dynamic>{};
    final points = ((answer['points'] as List?) ?? const []).cast<Json>();
    final won = [
      for (final MapEntry(:key, :value) in _titles.entries)
        if (context.session.players[awards[key]] case final p?) (value, p, teamOf(game, awards['teams']?[key])),
    ];
    // A player can be in both squads, so the team decides whose line it is.
    bool of(Side? side, int team) => side == null || game.teams[team].id == side.id;
    String figure(String title, Player p, Side? side) {
      final cards = (game.play?.cards ?? const <Innings>[]).take(2);
      return switch (title) {
        'Player of the match' => switch (points.where((r) => r['player'] == p.id && (side == null || r['team'] == side.id)).firstOrNull) {
          final row? => count((row['points'] as num).round(), 'point'),
          null => '',
        },
        'Best batter' => switch (cards.where((c) => of(side, c.batting)).map((c) => c.batter(p.id)).nonNulls.firstOrNull) {
          final b? => '${b.runs}${b.how == null ? '*' : ''} (${b.balls})',
          null => '',
        },
        'Best bowler' => cards.where((c) => of(side, 1 - c.batting)).map((c) => c.bowler(p.id)).nonNulls.firstOrNull?.figures ?? '',
        _ => '',
      };
    }

    Widget shirt(Side? side) => Shirt(side?.jersey ?? '', null, size: 40);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (won.isNotEmpty)
          FigureTable('Awards', _figure, [
            for (final (title, p, side) in won)
              FigureRow(
                p.name,
                _figure,
                [figure(title, p, side)],
                about: [title, ?side?.name].join(', '),
                lines: 2,
                // Matches from before the server told the team have the sign of the role.
                lead: side == null ? RoleDisc(p.kind, size: 40) : shirt(side),
                onTap: () => showPlayer(context, p),
              ),
          ]),
        if (points.isNotEmpty)
          FigureTable('Player points', PointsRow.columns, [
            for (final row in points.take(11))
              if ((context.session.players[row['player']], teamOf(game, row['team'])) case (final p?, final side))
                PointsRow(p.name, row, shirt: shirt(side), team: side?.name ?? '', onTap: () => showPlayer(context, p)),
          ]),
      ],
    );
  }
}
