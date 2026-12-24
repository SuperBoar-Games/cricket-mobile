/// One match before it is played: its time, your team, the weather, the strip, and how both sides are. The match itself
/// opens from here.
library;

import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'cup.dart';
import 'fixtures.dart';
import 'ground.dart';
import 'match.dart';
import 'models.dart';
import 'players.dart';
import 'report.dart';
import 'room.dart';
import 'scene.dart';
import 'session.dart';
import 'team_sheet.dart';
import 'theme.dart';
import 'widgets.dart';

class FixturePage extends StatelessWidget {
  const FixturePage(this.room, this.id, {super.key});
  final Room room;
  final int id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: room,
    builder: (context, _) {
      final f = room.loaded ? room.cup.fixtures.where((f) => f.id == id).firstOrNull : null;
      Widget around(Widget blank) => ScenePage(
        title: f == null ? 'Match' : stageText(f),
        body: Beach(child: blank),
      );
      return f == null
          ? around(const Blank.broken('This match is gone. The fixtures have changed.'))
          : Fetch(
              '/v1/cups/${room.id}/fixtures/$id',
              version: room.version,
              around: around,
              (context, answer, _) => _page(context, Preparation(answer)),
            );
    },
  );

  Widget _page(BuildContext context, Preparation p) {
    final f = p.fixture, own = p.team, open = f.result == null && f.startedAt == null;
    final home = room.cup.team(f.home), away = room.cup.team(f.away);
    final teams = [?home, ?away];
    final go = _go(context, p);
    return ScenePage(
      title: stageText(f),
      bar: go == null
          ? null
          : Night(
              floats: true,
              padding: const EdgeInsets.all(12),
              child: SizedBox(width: double.infinity, child: go),
            ),
      body: Coast(
        'fixture $id',
        refresh: null,
        high: Meeting.height - 20,
        scene: (_, _) =>
            Meeting([for (final t in teams) (t == away && t.jersey == home?.jersey ? t.backupJersey ?? t.jersey : t.jersey, t.computer)]),
        sand: [
          if (teams.length == 2)
            Opponents([
              for (final (i, t) in teams.indexed)
                (
                  name: t.name,
                  about: [
                    if (f.result?.played ?? false) f.result!.side(i),
                    if (f.host == t.id) 'at home',
                  ].join(', ').replaceFirst(RegExp('^at'), 'At'),
                  mark: null,
                ),
            ]),
          const SizedBox(height: 18),
          Text(
            f.result?.text ??
                (f.startedAt != null
                    ? 'Being played now'
                    : f.startsAt == null
                    ? 'No date yet'
                    : when(context, f.startsAt!)),
            textAlign: TextAlign.center,
            style: big(27),
          ),
          const SizedBox(height: 4),
          Text(
            '${f.ground}, ${f.day ? 'in daylight' : 'under lights'}',
            textAlign: TextAlign.center,
            style: sandText.copyWith(fontSize: 15),
          ),
          if (f.playsAt case final at? when open)
            Text(
              'If nobody starts it by ${whenMid(context, at)}, it is played with the saved teams.',
              textAlign: TextAlign.center,
              style: sandText,
            ),
          if (open) ..._time(context, p),
          if (open && room.you.organiser && f.startsAt != null && f.startsAt!.isBefore(DateTime.now())) ...[
            const SizedBox(height: 8),
            Go('Play it without the managers', () async {
              final sure = await confirm(
                context,
                title: 'Play it without the managers?',
                body: 'The saved teams play at once, led by their captains. This can be done 15 minutes after the time of the match.',
                yes: 'Play it',
              );
              if (sure) await room.api.call('POST', '/v1/cups/${room.id}/fixtures/$id/settle');
            }, primary: false),
          ],
          if (open && p.can('chooseStrip')) ..._strip(context, p),
          if (own != null && f.result == null) ..._team(context, p),
          if (open) ...[_Weather(p), if (!p.can('chooseStrip')) ..._strip(context, p)],
          if (f.result == null)
            for (final c in p.teams) _Side(room, c),
        ],
      ),
    );
  }

  /// The way into the match, which stays in reach of the thumb.
  Widget? _go(BuildContext context, Preparation p) {
    final f = p.fixture;
    if (f.match case final match?) {
      return FilledButton(
        onPressed: () => openPage(context, match),
        child: Text(f.result != null ? 'Scorecard and report' : (p.team == null ? 'Watch the match' : 'Go to the match')),
      );
    }
    if (p.team == null || f.result != null || f.startedAt != null) return null;
    return Go('Play this match', () async {
      final Json made = await room.api.call('POST', '/v1/cups/${room.id}/fixtures/$id/match');
      if (context.mounted) openPage(context, made['id']);
    });
  }

  void openPage(BuildContext context, int match) => open<void>(context, MatchPage(match)).ignore();

  List<Widget> _time(BuildContext context, Preparation p) {
    final f = p.fixture, asked = f.askedFor;
    Future<void> Function()? answer(String a) =>
        p.can(a) ? () => room.act('move', 'POST', 'fixtures/$id/move/answer', {'at': asked!.toUtc().toIso8601String(), 'answer': a}) : null;
    return [
      if (asked != null) ...[
        const SizedBox(height: 12),
        Notice(
          '${f.askedBy == p.team ? 'You ask' : '${room.cup.team(f.askedBy)?.name} ask'} to play ${whenMid(context, asked)} instead.',
          warn: true,
        ),
      ],
      const SizedBox(height: 12),
      if (p.can('declineMove') && !p.can('acceptMove'))
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(inLocal(context, p.why('acceptMove') ?? '', p.whyAt('acceptMove')), style: sandText),
        ),
      if (p.can('declineMove'))
        Abreast([Go('Accept new time', answer('acceptMove')), Go('Decline', answer('declineMove'), primary: false)])
      else if (p.can('withdrawMove'))
        Go('Withdraw request', answer('withdrawMove'), primary: false)
      else if (p.can('move'))
        FilledButton(style: secondOnSand, onPressed: () => moveMatch(context, room, f), child: const Text('Change time')),
    ];
  }

  List<Widget> _team(BuildContext context, Preparation p) {
    final pool = context.session.players;
    return [
      SandHead(
        'Your team',
        aside: p.saved != null
            ? const Judged('Saved', good: true)
            : p.draft != null
            ? const Judged('Draft')
            : const Judged('Not picked'),
      ),
      Text(
        p.saved != null
            ? 'It plays even when you are not there.${jsonEncode(p.draft) == jsonEncode(p.saved) ? '' : ' You have changes that are not saved yet.'}'
            : 'Without a saved team the computer picks for you.',
        style: sandText,
      ),
      for (final s in p.swaps)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Notice('${pool[s['in']]?.name ?? ''} comes in for ${pool[s['out']]?.name ?? ''}. ${s['text']}', warn: true),
        ),
      const SizedBox(height: 10),
      FilledButton(
        onPressed: p.can('saveTeam') ? () => open<void>(context, TeamSheetPage.fixture(room, p)) : null,
        child: Text(p.saved == null && p.draft == null ? 'Pick your XI' : 'Open your team'),
      ),
      if (p.why('saveTeam') case final why? when !p.can('saveTeam'))
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(why, style: sandText),
        ),
    ];
  }

  List<Widget> _strip(BuildContext context, Preparation p) {
    final r = p.report, chosen = p.ground.strips.where((s) => s.id == r?['strip']).firstOrNull;
    if (chosen != null) return [const SizedBox(height: 20), StripCard(p.ground, chosen)];
    if (p.can('chooseStrip')) {
      return [
        const SandHead('You are at home'),
        const Text('Choose the strip before you save a team. Afterwards you cannot.', style: sandText),
        const SizedBox(height: 10),
        FilledButton(onPressed: () => open<void>(context, _Strips(room, id)), child: const Text('Choose the strip')),
      ];
    }
    final (name, about) = pitches[p.fixture.pitch]!;
    return [
      SandHead(r == null ? name : 'The tournament’s own ground'),
      Text(about, style: sandText),
      if (r == null)
        Text(p.fixture.host == p.team ? p.why('chooseStrip') ?? '' : 'The home side has not chosen the strip yet.', style: sandText),
    ];
  }
}

/// The strips of the home side, to choose one for a match.
class _Strips extends StatelessWidget {
  const _Strips(this.room, this.id);
  final Room room;
  final int id;

  @override
  Widget build(BuildContext context) => ScenePage(
    title: 'Choose the strip',
    body: ListenableBuilder(
      listenable: room,
      builder: (context, _) =>
          Fetch('/v1/cups/${room.id}/fixtures/$id', version: room.version, around: (blank) => Beach(child: blank), (context, answer, _) {
            final p = Preparation(answer);
            return SandList('strips', [
              const Text('Each home match wears the strip it is played on, and that strip then rests.', style: sandText),
              for (final s in p.ground.strips)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: StripCard(
                    p.ground,
                    s,
                    end: Go(
                      'Use this strip',
                      s.usable && p.can('chooseStrip')
                          ? () async {
                              if (await useStrip(context, room, id, s) && context.mounted) Navigator.pop(context);
                            }
                          : null,
                      primary: false,
                    ),
                  ),
                ),
            ]);
          }),
    ),
  );
}

class _Weather extends StatelessWidget {
  const _Weather(this.p);
  final Preparation p;

  static const _compass = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];

  @override
  Widget build(BuildContext context) {
    final w = p.forecast;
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
        Grid(
          columns: largeText(context) ? 2 : 3,
          gap: 12,
          children: [
            for (final (name, value) in [
              ('Wind', wind < 0.8 ? 'Still' : '${(wind * 3.6).round()} km/h ${_compass[((w['windTowards'] as num) / 45).round() % 8]}'),
              ('Rain chance', percent('rainChance')),
              ('Dew chance', percent('dewChance')),
              ('Humidity', percent('humidity')),
              ...groundFacts(p.ground),
            ])
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value, style: big(20)),
                  Text(name, style: sandText.copyWith(fontSize: 13)),
                ],
              ),
          ],
        ),
        const WeatherCredit(),
      ],
    );
  }
}

/// How a team is: its mood, and who is hurt or tired.
class _Side extends StatelessWidget {
  const _Side(this.room, this.side);
  final Room room;
  final Condition side;

  static const Columns _fit = [('Fitness', 60)];

  @override
  Widget build(BuildContext context) {
    final pool = context.session.players, team = room.cup.team(side.team);
    final hurt = side.players.where((c) => c.injury != null).length;
    final players = [...side.players]
      ..sort((a, b) => a.injury != null || b.injury != null ? (a.injury == null ? 1 : -1) : a.fitness.compareTo(b.fitness));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SandHead(team?.name ?? '', aside: Text('Morale: ${side.morale.toLowerCase()}')),
        if (side.lifts.isNotEmpty) Text(side.lifts.join(', '), style: sandText),
        SandMore(
          'Fitness and form',
          about: hurt == 0 ? 'Nobody is hurt' : count(hurt, 'injury', 'injuries'),
          name: 'fitness ${side.team}',
          last: true,
          [
            const FigureHead('', _fit, above: 0),
            for (final c in players)
              if (pool[c.player] case final player?)
                PlayerRow(
                  player,
                  columns: _fit,
                  cells: ['${c.fitness.round()}%'],
                  about: '${c.band}, ${(c.injury ?? c.form).toLowerCase()}',
                  tags: [if (c.injury != null) const Tag('Hurt', color: Tone.dangerFill)],
                  lines: 2,
                ),
          ],
        ),
      ],
    );
  }
}
