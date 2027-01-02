/// What the manager can do while the match is played, in reach of the thumb: the clock of a break, the choices, and what was
/// chosen until the server has taken it.
library;

import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'compare.dart';
import 'countdown.dart';
import 'field.dart';
import 'game.dart';
import 'live.dart';
import 'match_room.dart';
import 'models.dart';
import 'motion.dart';
import 'movable.dart';
import 'plan.dart';
import 'players.dart';
import 'scene.dart';
import 'session.dart';
import 'team_sheet.dart';
import 'theme.dart';
import 'widgets.dart';

const _stops = {
  'impact': 'Impact Player break',
  'decision': 'Your decision',
  'injury': 'Injury',
  'wicket': 'Wicket',
  'timeout': 'Strategic timeout',
  'rain': 'Rain break',
  'innings': 'Innings break',
};

String _stop(Game g) => g.stop == 'innings' && g.play!.superOver ? 'Super Over' : _stops[g.stop] ?? 'Break';

class Orders extends StatefulWidget {
  const Orders(this.room, {super.key});
  final MatchRoom room;

  @override
  State<Orders> createState() => _OrdersState();
}

class _OrdersState extends State<Orders> {
  MatchRoom get room => widget.room;

  /// Whether what comes up once or twice in a match stands above the three.
  bool _more = false;

  @override
  Widget build(BuildContext context) {
    final g = room.game, you = g.you;
    if (you == null || g.play == null) return const SizedBox();
    if (you.may('back')) return _finishing(largeText(context));
    final team = you.team, bats = g.play!.now.batting == you.side;
    final levels = g.stop != null && bats && team != null && team.may('aggression') && you.orders('aggression');
    final (:main, :rare) = _choices(context, g, you, levels);
    final refused = you.notTaken.lastOrNull?['reason'];
    if (main.isEmpty && rare.isEmpty && refused == null && g.stop == null) return const SizedBox();
    final large = largeText(context), small = MediaQuery.sizeOf(context).height < 700;
    final tabs = DefaultTabController.of(context);
    return ListenableBuilder(
      listenable: tabs,
      builder: (context, _) {
        // Five buttons for how they bat are too much with large words, and beside a scorecard on a small phone: there it is one.
        final open = levels && !large && !(small && tabs.index > 0);
        return _bar(
          context,
          g,
          you,
          open ? _Levels(room, team) : null,
          [if (levels && !open) _level(context, team, g.play!.now.phase), ...main],
          rare,
          refused as String?,
          large: large,
          small: small,
        );
      },
    );
  }

  Widget _bar(
    BuildContext context,
    Game g,
    Own you,
    Widget? levels,
    List<_Choice> main,
    List<_Choice> rare,
    String? refused, {
    required bool large,
    required bool small,
  }) {
    final choices = [...main, if (rare.isNotEmpty) _MoreButton(rare, _more, () => setState(() => _more = !_more))];
    // With four the last two are a row of their own, so that none stands alone. On a small phone they are one row that moves
    // sideways, because the ground above them has to stay in sight.
    final across = choices.length == 4 ? 2 : min(choices.length, 3), row = large || choices.length > 3 && small;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: Night(
        floats: true,
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            if (refused != null) Text(refused, style: seaText.copyWith(color: Shade.gold)),
            if (g.stop != null) ..._break(context, g, you, large),
            ?levels,
            if (_more && rare.isNotEmpty) ...[
              // Above the three, so that they stay where they are.
              for (var i = 0; i < rare.length; i += 2)
                Row(spacing: 8, children: [for (final c in rare.skip(i).take(2)) Expanded(child: c)]),
              const Divider(height: 2, color: Color(0x33fffaf0)),
            ],
            if (choices.isNotEmpty && row)
              LayoutBuilder(
                builder: (_, box) {
                  // Two, and so much of the next one that it shows that there are more.
                  final width = choices.length > 2
                      ? (box.maxWidth - 2 * 8 - 40) / 2
                      : (box.maxWidth - 8 * (choices.length - 1)) / choices.length;
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      spacing: 8,
                      children: [for (final c in choices) SizedBox(width: width, child: c)],
                    ),
                  );
                },
              )
            else
              for (var i = 0; i < choices.length; i += across)
                Row(spacing: 8, children: [for (final c in choices.skip(i).take(across)) Expanded(child: c)]),
          ],
        ),
      ),
    );
  }

  /// While the assistant plays the innings to its end, as the manager asked.
  Widget _finishing(bool large) {
    final says = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('The assistant leads', style: big(20, color: Shade.cream)),
        const Text('Until this innings ends', style: seaText),
      ],
    );
    final back = Go('Take over', () => room.act('back'));
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: Night(
        floats: true,
        padding: const EdgeInsets.all(12),
        child: large
            ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [says, back])
            : Row(
                spacing: 12,
                children: [
                  Expanded(child: says),
                  back,
                ],
              ),
      ),
    );
  }

  /// How long play has stopped for, and why.
  List<Widget> _break(BuildContext context, Game g, Own you, bool large) {
    final ready = g.ready[you.side], resume = ready || !you.may('ready') ? null : Go('Ready', () => room.act('ready'));
    return [
      Row(
        spacing: 12,
        children: [
          Countdown(
            link: room.link,
            end: g.endsAt,
            size: 52,
            onSecond: (s) => s > 0 && s <= 3 && !ready ? context.session.play('tick') : null,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_stop(g), style: big(20, color: Shade.cream)),
                Text(
                  ready
                      ? 'Waiting for ${g.name(1 - you.side)}'
                      : (you.team?.ids('decide').isNotEmpty ?? false)
                      ? 'Or your captain chooses'
                      : 'Make changes',
                  style: seaText.copyWith(height: 1.25),
                ),
              ],
            ),
          ),
          if (!large) ?resume,
        ],
      ),
      if (large) ?resume,
    ];
  }

  /// How they bat as one button, which opens the five.
  _Choice _level(BuildContext context, Squad team, int phase) => _Choice(
    room,
    'aggression',
    'How to bat',
    now: [_aggression(team, phase)],
    said: (_) => [batting[_levelNow(room, team, phase)]],
    onTap: () => openSheet<void>(
      context,
      Builder(
        builder: (context) => Sheet('How should they bat?', [
          _Left(room),
          Column(
            children: [
              for (final (level, name) in batting.indexed)
                Way(
                  name,
                  () {
                    Navigator.pop(context);
                    if (level == _levelNow(room, team, phase)) return;
                    attempt(context, () => room.order({'kind': 'aggression', 'phase': phase, 'level': level}));
                  },
                  about: battingBrings[level],
                  end: level == _levelNow(room, team, phase) ? chosenMark : const SizedBox(),
                ),
            ],
          ),
        ]),
      ),
    ),
  );

  /// The [levels] of how they bat stand beside these.
  ({List<_Choice> main, List<_Choice> rare}) _choices(BuildContext context, Game g, Own you, bool levels) {
    final team = you.team, play = g.play!, now = play.now;
    if (team == null || play.result != null || !you.may('orders')) return const (main: [], rare: []);
    final bats = now.batting == you.side, stopped = g.stop != null;
    bool can(String kind) => you.orders(kind) && (!stopped || team.may(kind));
    List<String> who(Object? id, [String after = '']) => context.names(id as String?, after);
    final bowlers = team.ids('bowlers').isNotEmpty ? team.ids('bowlers') : team.ids('bowlersAfter');
    final card = play.cards.lastOrNull;
    final impact = team.impact?['in'] as String?;
    final eligible = team
        .ids('batters')
        .where((id) => id != now.striker && id != now.nonStriker && (card?.batting != now.batting || (card?.batter(id)?.how ?? '').isEmpty))
        .toList();
    final batters = [if (impact != null && eligible.contains(impact)) impact, ...eligible.where((id) => id != impact)];
    final nextBatter = batters.contains(now.nextBatter) ? now.nextBatter : null;
    final surge = team.surge, outs = team.ids('impactOut');
    final int timeouts = play.side(you.side)['timeouts']['left'], from = play.side(you.side)['timeouts']['from'];
    // Before the first ball of an over a timeout may still count for the end of the one before.
    final int to = play.side(you.side)['timeouts']['to'], called = now.over + (now.number > 0 ? 1 : 0);
    return (
      main: [
        if (!bats && can('bowler') && bowlers.isNotEmpty)
          _Choice(
            room,
            'bowler',
            'Next bowler',
            now: context.who(now.nextBowler).isEmpty ? const ['Captain decides', 'Not set'] : who(now.nextBowler),
            said: (c) => who(c['player']),
            must: team.decides('bowler'),
            onTap: () => _pick(context, 'Who bowls next?', bowlers, (id) => {'kind': 'bowler', 'player': id}, captain: true),
          ),
        if (bats && can('batter') && batters.isNotEmpty)
          _Choice(
            room,
            'batter',
            'Next batter',
            now: nextBatter == null ? const ['As in the order', 'In order'] : who(nextBatter),
            said: (c) => batters.contains(c['player']) ? who(c['player']) : const ['As in the order', 'In order'],
            must: team.decides('batter'),
            onTap: () => _pick(context, 'Who bats next?', batters, (id) => {'kind': 'batter', 'player': id}),
          ),
        if (stopped && ['order', 'bowlers', 'aggression', 'bowl plan', 'field'].any(can))
          _Choice(
            room,
            'plans',
            'Tactics',
            now: levels
                ? const ['Order and plan', 'Choose']
                : bats
                ? [_aggression(team, now.phase)]
                : const ['Plan and field', 'Choose'],
            said: (_) => const ['Sent'],
            must: team.decides('order'),
            onTap: () => open<void>(context, _Plans(room)),
          ),
        if (!stopped)
          _Choice(
            room,
            'plans',
            'Tactics',
            on: false,
            now: const ['Change in a break', 'In a break'],
            said: (_) => const ['Sent'],
            onTap: () {},
          ),
      ],
      rare: [
        if (!bats && g.stop == 'timeout' && can('bowlers'))
          _Choice(
            room,
            'bowlers',
            'Bowling order',
            now: const ['Remaining overs', 'Overs'],
            said: (_) => const ['Saved'],
            onTap: () => open<void>(context, _Plans(room, bowlingOnly: true)),
          ),
        if (can('impact') && team.impact == null && (team.ids('impactIn').isNotEmpty || you.may('impactTime') && !stopped))
          _Choice(
            room,
            'impact',
            'Impact Player',
            short: 'Impact',
            now: const ['Bring in'],
            said: (c) => who(c['player'], ' comes in'),
            onTap: () => openSheet<void>(context, _Impact(room, team.ids('impactIn'), outs)),
          ),
        if (play.timeouts)
          _Choice(
            room,
            'timeout',
            'Timeout',
            on: can('timeout') && timeouts > 0 && called >= from && now.over < to,
            now: timeouts == 0
                ? const ['Used']
                : called < from
                ? ['From over $from', 'Over $from']
                : now.over >= to
                ? ['Until over $to', 'Too late']
                : can('timeout')
                ? const ['Call it']
                : const ['Not now'],
            said: (_) => const ['After this over', 'After over'],
            onTap: () => attempt(context, () => room.order({'kind': 'timeout'})),
          ),
        if (bats && can('surge') && surge != null && (surge['from'] ?? 0) > 0)
          _Choice(
            room,
            'surge',
            'Power Surge',
            now: [surge['over'] > 0 ? 'Overs ${surge['over']}–${surge['over'] + 1}' : 'Pick overs'],
            said: (c) => ['Overs ${c['over']}–${c['over'] + 1}'],
            onTap: () => openSheet<void>(context, _surge(surge)),
          ),
        if (bats && can('retire') && batters.isNotEmpty)
          _Choice(
            room,
            'retire',
            'Retire a batter',
            short: 'Retire',
            now: const ['Choose'],
            said: (c) => who(c['player'], ' goes off'),
            onTap: () => openSheet<void>(context, _Retire(room, [now.striker, now.nonStriker].nonNulls.toList(), batters)),
          ),
      ],
    );
  }

  static String _aggression(Squad team, int phase) => batting[team.inForce['bat'][phase]];

  Future<void> _pick(BuildContext context, String title, List<String> ids, Json Function(String id) command, {bool captain = false}) =>
      openSheet<void>(
        context,
        Builder(
          builder: (context) => Sheet(title, [
            _Left(room),
            Column(
              children: [
                if (captain)
                  Way('Captain decides', () {
                    Navigator.pop(context);
                    attempt(context, () => room.order({'kind': 'captain'}));
                  }, about: 'Leaves this over to the captain'),
                for (final id in ids)
                  _Man(room, id, () {
                    Navigator.pop(context);
                    attempt(context, () => room.order(command(id)));
                  }),
              ],
            ),
          ]),
        ),
      );

  Widget _surge(Json surge) => Builder(
    builder: (context) => Sheet('Power Surge', [
      Text(
        'Two overs with only two fielders outside the circle.${surge['over'] > 0 ? ' Now overs ${surge['over']} and ${surge['over'] + 1}.' : ''}',
        style: seaText,
      ),
      Column(
        children: [
          for (int over = surge['from']; over <= surge['to']; over++)
            Way('Overs $over–${over + 1}', () {
              Navigator.pop(context);
              attempt(context, () => room.order({'kind': 'surge', 'over': over}));
            }, end: surge['over'] == over ? chosenMark : const SizedBox()),
        ],
      ),
    ]),
  );
}

/// How they bat in this part of the innings, or how they will once the server has taken what was asked.
int _levelNow(MatchRoom room, Squad team, int phase) => switch (room.asked('aggression')) {
  (final asked, _) when asked['phase'] == phase => asked['level'],
  _ => team.inForce['bat'][phase],
};

/// How hard the side bats in this part of the innings, for a break in which that can be said.
class _Levels extends StatelessWidget {
  const _Levels(this.room, this.team);
  final MatchRoom room;
  final Squad team;

  @override
  Widget build(BuildContext context) {
    final phase = room.game.play!.now.phase, asked = room.asked('aggression'), now = _levelNow(room, team, phase);
    final style = bold.copyWith(fontSize: 14), whole = DefaultTextStyle.of(context).style.merge(style);
    // A longer word gets a wider button, so that all letters have one size.
    int share(String name) {
      final painter = TextPainter(
        text: TextSpan(text: name, style: whole),
        textDirection: TextDirection.ltr,
      )..layout();
      final width = painter.width.ceil() + 12;
      painter.dispose();
      return width;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text('How should they bat?', style: big(18, color: Shade.cream)),
        Row(
          spacing: 6,
          children: [
            for (final (level, name) in batting.indexed)
              Expanded(
                flex: share(name),
                child: Semantics(
                  selected: level == now,
                  child: Press(
                    onTap: level == now || asked?.$2 == false
                        ? null
                        : () => attempt(context, () => room.order({'kind': 'aggression', 'phase': phase, 'level': level})),
                    color: level == now ? Shade.gold : Shade.dark2,
                    radius: 13,
                    child: SizedBox(
                      height: 48,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(name, style: style.copyWith(color: level == now ? Shade.dark : Shade.cream)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// One thing to decide, with what is decided now. What the person chose shows at once, and settles when the server has it.
class _Choice extends StatelessWidget {
  const _Choice(
    this.room,
    this.kind,
    this.label, {
    required this.now,
    required this.said,
    required this.onTap,
    this.must = false,
    this.on = true,
    this.short,
  });
  final MatchRoom room;
  final String kind, label;
  final String? short;

  /// Each with shorter words for a narrow button after it, as [Fits] takes them.
  final List<String> now;
  final List<String> Function(Json command) said;

  /// It [must] be decided now, or it is not [on]: it stands in its place, and [now] says why.
  final bool must, on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final asked = room.asked(kind), sending = asked != null && !asked.$2, gold = must && asked == null;
    return Press(
      onTap: sending || !on ? null : onTap,
      color: gold
          ? Shade.gold
          : asked != null
          ? const Color(0xff6a5648)
          : on
          ? Shade.dark2
          : Shade.dark2.withValues(alpha: 0.45),
      radius: 13,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54, minWidth: 96),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Fits(
                sending
                    ? ['$label, sending', 'Sending']
                    : asked != null
                    ? ['$label, chosen', 'Chosen']
                    : [label, ?short],
                TextStyle(fontSize: 13, height: 1.25, color: gold ? Shade.dark : Shade.onSea),
              ),
              Fits(
                asked == null ? now : said(asked.$1),
                bold.copyWith(
                  fontSize: 15,
                  color: gold
                      ? Shade.dark
                      : on || asked != null
                      ? Shade.cream
                      : Shade.onSea,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens what comes up once or twice in a match, and says whether anything of it can be decided now.
class _MoreButton extends StatelessWidget {
  const _MoreButton(this.rare, this.open, this.onTap);
  final List<_Choice> rare;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ready = rare.where((c) => c.on).length, chosen = rare.any((c) => c.room.asked(c.kind) != null);
    return Semantics(
      expanded: open,
      child: Press(
        onTap: onTap,
        color: Shade.dark2,
        radius: 13,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54, minWidth: 96),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 7, 6, 7),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Fits(['More'], TextStyle(fontSize: 13, height: 1.25, color: Shade.onSea)),
                      Fits([
                        chosen
                            ? 'Chosen'
                            : ready == 0
                            ? 'None now'
                            : count(ready, 'choice'),
                      ], bold.copyWith(fontSize: 15, color: Shade.cream)),
                    ],
                  ),
                ),
                Icon(open ? Icons.expand_more : Icons.expand_less, size: 22, color: Shade.cream),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A player to choose, with what they did so far.
class _Man extends StatelessWidget {
  const _Man(this.room, this.id, this.onTap, {this.on = false});
  final MatchRoom room;
  final String id;
  final VoidCallback onTap;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final p = context.session.players[id], g = room.game, team = g.you?.team, card = g.play?.cards.lastOrNull;
    final man = team?.man(id), bats = g.play?.now.batting == g.own;
    final tired = ((man?['tired'] ?? 0) as num) * 100;
    final bowled = !bats && card != null && card.batting != g.own ? card.bowler(id) : null;
    final about = [
      if (p != null) roleText(p),
      if (bowled != null) bowled.figures,
      if (!bats && p?.bowl != null && man != null) '${count(man['oversLeft'] ?? 0, 'over')} left',
      if (tired >= 15) '${tired.round()}% tired',
      if (man?['injury'] case final hurt?) '${hurt['name']}',
    ].join(', ');
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Row(
          spacing: 12,
          children: [
            if (p != null) RoleDisc(p.kind),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p?.name ?? id, style: bold.copyWith(fontSize: 16, color: Shade.cream)),
                  Text(about, style: seaText.copyWith(height: 1.25)),
                ],
              ),
            ),
            if (on)
              const Padding(padding: EdgeInsets.all(12), child: chosenMark)
            else if (p != null)
              IconButton(
                tooltip: 'Ratings of ${p.name}',
                icon: const Icon(Icons.info_outline, color: Shade.onSea),
                onPressed: () => showPlayer(context, p),
              ),
          ],
        ),
      ),
    );
  }
}

/// One of [ids]. Once chosen only they are shown, so that the next step is in reach; a tap brings the others back.
class _One extends StatelessWidget {
  const _One(this.room, this.ids, this.chosen, this.choose);
  final MatchRoom room;
  final List<String> ids;
  final String? chosen;
  final void Function(String?) choose;

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: Motion.still ? Duration.zero : Motion.long,
    curve: Curves.easeOutCubic,
    alignment: Alignment.topCenter,
    child: Column(
      children: [
        for (final id in ids)
          if (chosen == null || chosen == id) _Man(room, id, () => choose(chosen == id ? null : id), on: chosen == id),
      ],
    ),
  );
}

/// The clock of the break in a sheet, which covers the one of the page.
class _Left extends StatelessWidget {
  const _Left(this.room);
  final MatchRoom room;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: room,
    builder: (_, _) => room.game.stop == null
        ? const SizedBox()
        : Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Countdown(link: room.link, end: room.game.endsAt, size: 48),
              Text(_stop(room.game), style: big(18, color: Shade.cream)),
            ],
          ),
  );
}

/// Who comes in, and for whom.
class _Impact extends StatefulWidget {
  const _Impact(this.room, this.into, this.outs);
  final MatchRoom room;
  final List<String> into, outs;

  @override
  State<_Impact> createState() => _ImpactState();
}

class _ImpactState extends State<_Impact> {
  String? _in, _out;

  @override
  Widget build(BuildContext context) {
    final room = widget.room, you = room.game.you;
    return Sheet('Impact Player', [
      _Left(room),
      const Text('Once a match: from the next over, or at once after a wicket. Whoever goes out stays out.', style: seaText),
      if (you?.may('impactTime') ?? false)
        Go(
          widget.into.isEmpty ? 'Stop for 20 seconds after this over' : '20 seconds more',
          () async {
            await room.act('impact');
            if (widget.into.isEmpty && context.mounted) Navigator.pop(context);
          },
          primary: widget.into.isEmpty,
          inline: true,
        ),
      if (widget.into.isNotEmpty) ...[
        Text('Coming in', style: big(20)),
        _One(room, widget.into, _in, (id) => setState(() => _in = id)),
        if (_in != null) ...[Text('Going out', style: big(20)), _One(room, widget.outs, _out, (id) => setState(() => _out = id))],
        Go(
          _in == null || _out == null ? 'Bring in' : 'Bring in ${context.who(_in)} for ${context.who(_out)}',
          _in == null || _out == null
              ? null
              : () async {
                  await room.order({'kind': 'impact', 'player': _in, 'out': _out});
                  if (context.mounted) Navigator.pop(context);
                },
          inline: true,
        ),
      ],
    ]);
  }
}

class _Retire extends StatefulWidget {
  const _Retire(this.room, this.middle, this.next);
  final MatchRoom room;
  final List<String> middle, next;

  @override
  State<_Retire> createState() => _RetireState();
}

class _RetireState extends State<_Retire> {
  String? _out;

  @override
  Widget build(BuildContext context) => Sheet('Retire a batter', [
    _Left(widget.room),
    const Text('They are out and cannot come back.', style: seaText),
    _One(widget.room, widget.middle, _out, (id) => setState(() => _out = id)),
    if (_out != null) ...[
      Text('Who comes in?', style: big(20)),
      Column(
        children: [
          for (final id in widget.next)
            _Man(widget.room, id, () {
              Navigator.pop(context);
              attempt(context, () => widget.room.order({'kind': 'retire', 'player': _out, 'in': id}));
            }),
        ],
      ),
    ],
  ]);
}

/// The tactics that count now, changed in a break and sent together.
class _Plans extends StatefulWidget {
  const _Plans(this.room, {this.bowlingOnly = false});
  final MatchRoom room;
  final bool bowlingOnly;

  @override
  State<_Plans> createState() => _PlansState();
}

class _PlansState extends State<_Plans> {
  late final _before = _read(), _sheet = _read();
  late final List<String> _toBat = [...widget.room.game.you!.team!.ids('toBat')];
  late final _from = widget.room.game.j['break']?['from'];

  Sheet11 _read() {
    final g = widget.room.game, team = g.you!.team!, now = team.inForce;
    final eleven = team.ids('eleven');
    return Sheet11.of(
      {
        'xi': eleven,
        'leaders': {'keeper': g.play!.side(g.own!)['keeper']},
        'bowlers': team.ids('plan'),
        'tactics': {'bat': now['bat'], 'bowl': now['bowl'], 'fields': now['fields']},
        'against': now['against'],
      },
      [...g.teams[g.own!].squad, ...eleven],
    );
  }

  static bool _same(Object? a, Object? b) => jsonEncode(a) == jsonEncode(b);

  List<Json> get _changes {
    final was = _before.tactics, now = _sheet.tactics;
    return [
      if (!_same(_toBat, widget.room.game.you?.team?.ids('toBat'))) {'kind': 'order', 'players': _toBat},
      if (!_same(_before.bowlers, _sheet.bowlers)) {'kind': 'bowlers', 'players': _sheet.bowlers},
      for (var phase = 0; phase < phases.length; phase++) ...[
        if (was['bat'][phase] != now['bat'][phase]) {'kind': 'aggression', 'phase': phase, 'level': now['bat'][phase]},
        if (was['bowl'][phase] != now['bowl'][phase]) {'kind': 'bowl plan', 'phase': phase, 'plan': now['bowl'][phase]},
        if (!_same(was['fields'][phase], now['fields'][phase]))
          for (final (style, far) in const [('pace', 'farPace'), ('spin', 'farSpin')])
            for (final (end, spots) in [
              (now['fields'][phase][far] == null ? '' : 'near', now['fields'][phase][style]),
              if (now['fields'][phase][far] case final other?) ('far', other),
            ])
              {'kind': 'field', 'phase': phase, 'end': end, 'style': style, 'spots': spots},
        for (final own in _sheet.against)
          if (own['fields'][phase] case final spots? when !_same(spots, _against(_before, own['batter'], phase)))
            {'kind': 'field', 'phase': phase, 'batter': own['batter'], 'spots': spots},
        for (final own in _before.against)
          if (own['fields'][phase] != null && _against(_sheet, own['batter'], phase) == null)
            {'kind': 'field', 'phase': phase, 'batter': own['batter'], 'clear': true},
      ],
    ];
  }

  static Object? _against(Sheet11 sheet, String batter, int phase) =>
      sheet.against.where((a) => a['batter'] == batter).firstOrNull?['fields'][phase];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.room,
    builder: (context, _) {
      final g = widget.room.game, team = g.you?.team, play = g.play!, bats = play.now.batting == g.own;
      final bowlingOnly = widget.bowlingOnly;
      final changes = bowlingOnly ? _changes.where((c) => c['kind'] == 'bowlers').toList() : _changes;
      final over =
          g.stop == null ||
          (bowlingOnly &&
              (g.stop != 'timeout' ||
                  g.j['break']?['from'] != _from ||
                  bats ||
                  team?.may('bowlers') != true ||
                  g.you?.orders('bowlers') != true ||
                  g.you?.may('orders') != true));
      void change([void Function()? what]) => setState(() => what?.call());
      final phase = play.now.phase.clamp(0, 2);
      final first = play.now.over + (play.now.bowler != null || play.now.number > 0 ? 1 : 0);
      final limit = ((play.cards.lastOrNull?.limit ?? 120) / 6).ceil();
      final remaining = {for (final id in team?.ids('eleven') ?? const <String>[]) id: team?.man(id)?['oversLeft'] as int? ?? 0};
      final tabs = <String, Widget>{
        if (bowlingOnly)
          'Overs': BowlingTab(
            _sheet,
            change,
            firstOver: min(first, limit),
            overs: limit,
            previousBowler: play.now.bowler ?? play.now.j['lastBowler'] as String?,
            remaining: remaining,
          )
        else ...{
          if (bats && _toBat.length > 1) 'Order': _order(context),
          'Tactics': TacticsTab(_sheet, change, surge: false, playing: bats, phase: phase),
          if (!bats)
            'Bowlers': BowlingTab(
              _sheet,
              change,
              firstOver: min(first, limit),
              overs: limit,
              previousBowler: play.now.bowler ?? play.now.j['lastBowler'] as String?,
              remaining: remaining,
            ),
          if (!bats) 'Field': FieldTab(_sheet, change, edge: g.edge, rivals: play.eleven(1 - g.own!), phase: phase, playing: true),
        },
      };
      return PlanPage(
        title: over
            ? 'Play has gone on'
            : bowlingOnly
            ? 'Bowling order'
            : 'Tactics',
        about: over ? null : _stop(g),
        clock: over ? null : Countdown(link: widget.room.link, end: g.endsAt, size: 48, face: Face.disc),
        parts: tabs,
        buttons: [
          Go(
            over
                ? 'Only in a break'
                : changes.isEmpty
                ? 'Nothing changed'
                : bowlingOnly
                ? 'Save bowling order'
                : 'Use these tactics',
            over || changes.isEmpty || team == null
                ? null
                : () async {
                    // The server takes at most 20 at a time.
                    for (var i = 0; i < changes.length; i += 20) {
                      await widget.room.orders(changes.sublist(i, (i + 20).clamp(0, changes.length)), keepTurn: bowlingOnly);
                    }
                    if (context.mounted) Navigator.pop(context);
                  },
          ),
        ],
      );
    },
  );

  Widget _order(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom),
    child: Movable(
      order: _toBat,
      most: _toBat.length,
      head: FigureHead('Who comes in next', columnsOf(atBat), after: Movable.grip),
      line: (id, place) {
        final p = context.session.players[id];
        return (p == null ? const SizedBox(height: 48) : PlannedRow(p, place, about: p.nation), const []);
      },
      move: (id, to) => setState(() {
        _toBat
          ..remove(id)
          ..insert(to!, id);
      }),
    ),
  );
}
