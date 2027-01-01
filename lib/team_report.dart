/// How a team is, in bars: its ratings against the average, what it spent on each kind of player, its morale from match to
/// match, and how fit its players are. The figures are the server's.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'players.dart';
import 'room.dart';
import 'scene.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

/// A name, a bar filled to a [share] of its length, and the figure. With [against] a line crosses the bar at another share,
/// whose figure stands behind the first.
class BarRow extends StatelessWidget {
  const BarRow(
    this.title,
    this.share,
    this.value, {
    super.key,
    this.about,
    this.lead,
    this.against,
    this.low = false,
    this.own = false,
    this.wide = 40,
    this.onTap,
    this.last = false,
  });
  final String title, value;
  final String? about;
  final num share;
  final Widget? lead;
  final ({num share, String value, String words})? against;
  final bool low, own, last;

  /// The room of the figure, the same for all rows of a card.
  final double wide;
  final VoidCallback? onTap;

  static const _average = 30.0, mark = Tone.dangerFill;
  static Color get ground => Shade.card;

  @override
  Widget build(BuildContext context) {
    final large = largeText(context), rival = against, scaler = MediaQuery.textScalerOf(context);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: (about == null && !own ? sandText : bold).copyWith(fontSize: 15, color: Shade.ink)),
        if (about != null)
          Text(about!, style: sandText.copyWith(fontSize: 13, color: low ? (Shade.night ? Shade.wrong : Tone.dangerFill) : null)),
      ],
    );
    final bar = ExcludeSemantics(
      child: CustomPaint(
        foregroundPainter: rival == null ? null : AverageMark(rival.share, mark, ground),
        child: LinearProgressIndicator(
          value: share.clamp(0, 1).toDouble(),
          minHeight: 9,
          color: low ? Tone.dangerFill : Shade.ink,
          backgroundColor: Shade.line,
          borderRadius: BorderRadius.circular(5),
        ),
      ),
    );
    final figures = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(minWidth: scaler.scale(wide)),
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: big(18, color: Shade.ink),
          ),
        ),
        if (rival != null)
          ConstrainedBox(
            constraints: BoxConstraints(minWidth: scaler.scale(_average)),
            child: Text(
              rival.value,
              textAlign: TextAlign.end,
              semanticsLabel: '${rival.words} ${rival.value}',
              style: sandText.copyWith(fontSize: 14),
            ),
          ),
      ],
    );
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        spacing: 10,
        children: [
          ?lead,
          if (large)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  words,
                  Row(
                    spacing: 10,
                    children: [
                      Expanded(child: bar),
                      figures,
                    ],
                  ),
                ],
              ),
            )
          else ...[
            Expanded(flex: 7, child: words),
            Expanded(flex: 5, child: bar),
            figures,
          ],
        ],
      ),
    );
    return MergeSemantics(
      child: CustomPaint(
        foregroundPainter: last ? null : const SandRule(),
        child: onTap == null
            ? row
            : Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: onTap, child: row),
              ),
      ),
    );
  }
}

/// What the server says of a squad. It changes with a trade and after a match, so each [Room.version] asks again.
class SquadReport extends StatelessWidget {
  const SquadReport(this.room, this.team, {super.key});
  final Room room;
  final int team;

  @override
  Widget build(BuildContext context) => Fetch(
    '/v1/cups/${room.id}/teams/$team/squad-report',
    version: room.version,
    loading: const Loading.part('Loading the squad report', [Pale.list]),
    (context, report, _) {
      final areas = (report['areas'] as List).cast<Json>(), spending = (report['spending'] as List).cast<Json>();
      final gaps = (report['gaps'] as List).cast<String>();
      final most = spending.fold<num>(1, (n, s) => max(n, s['spent'] as num));
      String whole(Object? n) => '${(n as num).round()}';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SandPart('Ratings out of 100', aside: const _Average(), [
            for (final a in areas)
              BarRow(
                a['name'],
                a['rating'] / 100,
                whole(a['rating']),
                against: (share: a['average'] / 100, value: whole(a['average']), words: 'all teams'),
                wide: 28,
                last: a == areas.last && gaps.isEmpty,
              ),
            if (gaps.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 2),
                child: Text(gaps.join(' '), style: sandText),
              ),
          ]),
          SandPart('Spending', aside: Text('${shortMoney(report['spent'])} spent, ${shortMoney(report['left'])} left'), [
            for (final s in spending)
              BarRow('${s['name']},\u00a0${s['count']}', s['spent'] / most, shortMoney(s['spent']), wide: 72, last: s == spending.last),
          ]),
        ],
      );
    },
  );
}

class _Average extends StatelessWidget {
  const _Average();

  @override
  Widget build(BuildContext context) => const Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      DecoratedBox(
        decoration: BoxDecoration(color: BarRow.mark, borderRadius: BorderRadius.all(Radius.circular(1.5))),
        child: SizedBox(width: 3, height: 14),
      ),
      Flexible(child: Text('All teams')),
    ],
  );
}

/// Morale after each match, and the players, those first who need a rest.
class TeamCondition extends StatelessWidget {
  const TeamCondition(this.room, this.team, {super.key});
  final Room room;
  final int team;

  /// So many matches fit beside each other, and so many are told in words.
  static const _columns = 8, _told = 4;

  @override
  Widget build(BuildContext context) => Fetch(
    '/v1/cups/${room.id}/teams/$team/condition',
    version: room.version,
    loading: const Loading.part('Loading the players’ fitness', [Pale.list]),
    (context, answer, _) {
      final condition = Condition(answer), morale = answer['morale'] as Json, pool = context.session.players;
      final history = ((answer['history'] as List?) ?? const []).cast<Json>().indexed.toList();
      final late = history.skip(max(0, history.length - _columns)), told = history.reversed.take(_told).toList();
      final players = [
        for (final c in condition.players)
          if (pool[c.player] != null) c,
      ]..sort((a, b) => (a.injury == null) != (b.injury == null) ? (a.injury == null ? 1 : -1) : a.fitness.compareTo(b.fitness));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SandPart('Morale ${(morale['rating'] as num).round()} of 100', aside: Text(morale['text']), [
            if (condition.lifts.isNotEmpty) Text(inWords(condition.lifts), style: sandText),
            if (history.isEmpty)
              Text('It changes after a match.', style: sandText)
            else ...[
              const SizedBox(height: 10),
              Course(history.length > _columns ? 'After the last $_columns matches' : 'After each match', full: 100, [
                for (final (_, m) in late) (value: m['after'], text: '${(m['after'] as num).round()}', foot: null),
              ]),
              const SizedBox(height: 6),
              for (final (i, m) in told)
                FigureRow(
                  _after(i + 1, (m['events'] as List).cast()),
                  const [('', 52)],
                  [_signed(m['after'] - m['before'])],
                  last: i == told.last.$1,
                ),
            ],
          ]),
          SandPart('Fitness', aside: const Text('Of 100'), [
            for (final c in players)
              BarRow(
                pool[c.player]!.name,
                c.fitness / 100,
                '${c.fitness.floor()}',
                about: inWords([c.injury ?? c.band, c.form]),
                low: c.injury != null,
                wide: 32,
                onTap: () => showPlayer(context, pool[c.player]!),
                last: c == players.last,
              ),
          ]),
        ],
      );
    },
  );

  /// The server's "Match victory" would say match twice.
  static String _after(int match, List<String> events) =>
      inWords(['Match $match: ${(events.firstOrNull ?? 'no event').replaceFirst(RegExp('^Match '), '').toLowerCase()}', ...events.skip(1)]);

  static String _signed(num n) {
    final tenths = (n * 10).round() / 10, whole = tenths.abs().toStringAsFixed(tenths == tenths.roundToDouble() ? 0 : 1);
    return '${tenths > 0
        ? '+'
        : tenths < 0
        ? '−'
        : ''}$whole';
  }
}
