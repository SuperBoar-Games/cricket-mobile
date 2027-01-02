/// One match of a cup: before it is played its time, your team, both sides against each other and the ground, and after it
/// how it was won. The match itself opens from here.
library;

import 'package:material_ui/material_ui.dart';

import 'calendar.dart';
import 'cup.dart';
import 'fixtures.dart';
import 'ground.dart';
import 'immortal_playbook.dart';
import 'match.dart';
import 'models.dart';
import 'players.dart';
import 'report.dart';
import 'room.dart';
import 'scene.dart';
import 'session.dart';
import 'team_sheet.dart';
import 'theme.dart';
import 'versus.dart';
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
      if (room.error case final error?) {
        return around(Blank.failed(error, gone: room.gone, again: () => room.link.catchUp(room)));
      }
      return f == null
          ? around(const Blank.broken('This match is gone. The fixtures have changed.'))
          : Fetch(
              '/v1/cups/${room.id}/fixtures/$id',
              version: room.version,
              loading: const Loading('Loading the match', [Pale.list], scene: Meeting.height),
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
                    if (f.host == t.id && !(f.calendar?.neutral ?? false)) 'At home',
                  ].join('\n'),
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
          if (f.calendar == null)
            Text('${f.ground}\n${venueTime(context, f)}', textAlign: TextAlign.center, style: sandText.copyWith(fontSize: 15))
          else
            ..._place(context, f, open),
          if (f.playsAt case final at? when open)
            Text(
              'If nobody starts it by ${whenMid(context, at)}, it is played with the saved teams.',
              textAlign: TextAlign.center,
              style: sandText,
            ),
          if (f.early(room.cup, room.you.team) case final words? when open) Text(words, textAlign: TextAlign.center, style: sandText),
          if (open) ..._time(context, p),
          if (f.calendar?.region case final region? when open && own != null && room.cup.immortal)
            RegionPlaybook(region, dominion: !room.cup.ownerOnly),
          if (open && room.you.organiser && f.startsAt != null && f.startsAt!.isBefore(DateTime.now())) ...[
            const SizedBox(height: 8),
            Go('Play without the managers', () async {
              final sure = await confirm(
                context,
                title: 'Play this match without the managers?',
                body:
                    '${room.cup.team(f.home)?.name} v ${room.cup.team(f.away)?.name} is played at once with the teams they saved. '
                    'The computer picks for anyone who saved none. The result counts.',
                yes: 'Play it now',
              );
              if (sure) await room.api.call('POST', '/v1/cups/${room.id}/fixtures/$id/settle');
            }, primary: false),
          ],
          if (own != null && f.result == null) ..._team(context, p),
          if (f.result == null) ...[
            Before(room, p),
            SandPart(p.ground.name, aside: Text(skyText(p.forecast)), [_ground(p)]),
          ] else
            Played(room, f),
          ..._folds(p),
        ],
      ),
    );
  }

  /// Where and on what it is played, for a match of the calendar.
  List<Widget> _place(BuildContext context, Fixture f, bool waits) {
    final day = f.calendar!;
    return [
      Center(
        child: TextButton(
          onPressed: () => open<void>(context, GroundPage(room, f.host)).ignore(),
          child: Text(f.ground, textAlign: TextAlign.center),
        ),
      ),
      Text(
        [
          venueTime(context, f),
          'Day ${day.day} · ${surfaceOf(f)}',
          if (day.neutral) 'Neutral ground',
          if (waits && day.locked) 'Opens for play once the previous fixture finishes.',
          if (day.reassigned) 'The curator reassigned this fixture because the original strip was unavailable.',
        ].join('\n'),
        textAlign: TextAlign.center,
        style: sandText.copyWith(fontSize: 15),
      ),
    ];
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
    final label = f.playLabel(room.cup, p.team);
    if (label == null) return null;
    if (label == 'Invitation sent') return const FilledButton(onPressed: null, child: Text('Invitation sent'));
    if (f.waitsForTeam(label, p)) {
      return FilledButton(
        onPressed: p.can('saveTeam') ? () => open<void>(context, TeamSheetPage.fixture(room, p)) : null,
        child: const Text('Review and sign off'),
      );
    }
    return Go(label, () async {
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
        FilledButton(
          style: secondOnSand,
          onPressed: () => moveMatch(context, room, f),
          child: Text(rescheduled(room.cup, f) ? 'Reschedule match' : 'Change time'),
        ),
    ];
  }

  List<Widget> _team(BuildContext context, Preparation p) {
    final pool = context.session.players;
    return [
      SandHead(
        'Your team',
        aside: p.signedOff
            ? const Judged('Signed off', good: true)
            : p.draft != null
            ? const Judged('Draft')
            : const Judged('Not picked'),
      ),
      SandCard([
        Text(
          p.saved != null
              ? 'It plays even when you are not there.${p.signedOff ? '' : ' Sign off again to submit your draft changes.'}'
              : 'Without a saved team the computer picks for you.',
          style: sandText,
        ),
        for (final s in p.swaps)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Notice('${pool[s['in']]?.name ?? ''} comes in for ${pool[s['out']]?.name ?? ''}. ${s['text']}', warn: true),
          ),
        if (p.can('chooseStrip')) Text('Choose the strip before you sign off your team.', style: sandText),
        const SizedBox(height: 10),
        if (p.can('chooseStrip'))
          FilledButton(style: secondOnSand, onPressed: () => open<void>(context, _Strips(room, id)), child: const Text('Choose the strip')),
        Abreast([
          FilledButton(
            onPressed: p.can('saveTeam') ? () => open<void>(context, TeamSheetPage.fixture(room, p)) : null,
            child: const Text('Playing XI and batting order', textAlign: TextAlign.center),
          ),
          if (p.can('saveTeam'))
            FilledButton(
              style: secondOnSand,
              onPressed: () => open<void>(context, TeamSheetPage.fixture(room, p, bowling: true)),
              child: const Text('Bowling order'),
            ),
        ]),
        if (p.why('saveTeam') case final why? when !p.can('saveTeam'))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(why, style: sandText),
          ),
      ]),
    ];
  }

  Widget _ground(Preparation p) {
    final r = p.report, chosen = p.ground.strips.where((s) => s.id == r?['strip']).firstOrNull;
    final (name, about) = pitches[p.fixture.pitch]!;
    final why = r != null
        ? null
        : p.fixture.host == p.team
        ? p.why('chooseStrip')
        : 'The home side has not chosen the strip yet.';
    return MatchGround(p.ground, p.forecast, chosen: chosen?.id, [
      Text(chosen == null ? name : StripCard.nameOf(chosen), style: bold.copyWith(fontSize: 16)),
      const SizedBox(height: 2),
      if (chosen != null) ...[
        Text(stripAbout(chosen), style: sandText),
        const SizedBox(height: 10),
        StripRatings(chosen),
      ] else ...[
        Text(
          r == null ? about : '${p.fixture.calendar == null ? 'The tournament’s own ground.' : 'Replacement wicket at this venue.'} $about',
          style: sandText,
        ),
        if (why != null) Text(why, style: sandText),
      ],
      const SizedBox(height: 10),
    ]);
  }

  /// What not everybody wants to know, each behind a row.
  List<Widget> _folds(Preparation p) {
    final f = p.fixture, sides = {f.home, f.away};
    final met = [
      for (final x in room.cup.fixtures)
        if (x.id != f.id && x.result != null && sides.containsAll([x.home, x.away])) x,
    ]..sort((a, b) => (b.startsAt ?? DateTime(0)).compareTo(a.startsAt ?? DateTime(0)));
    final rows = <Widget Function(bool last)>[
      if (f.result != null) (last) => SandMore(p.ground.name, about: skyText(p.forecast), name: 'ground $id', last: last, [_ground(p)]),
      if (met.isNotEmpty)
        (last) => SandMore(met.length > 1 ? 'Last meetings' : 'Last meeting', name: 'meetings $id', last: last, [
          for (final x in met) MatchRow(room, x, of: p.team, last: x == met.last),
        ]),
      if (f.result == null)
        for (final side in p.teams) (last) => _Fitness(room, side, last: last),
    ];
    return [
      if (rows.isNotEmpty) ...[
        const SizedBox(height: 20),
        SandCard([for (final (i, row) in rows.indexed) row(i == rows.length - 1)]),
      ],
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
      builder: (context, _) => Fetch(
        '/v1/cups/${room.id}/fixtures/$id',
        version: room.version,
        loading: const Loading('Loading the strips', [Pale.cards]),
        around: (blank) => Beach(child: blank),
        (context, answer, _) {
          final p = Preparation(answer);
          return SandList('strips', [
            const SizedBox(height: 8),
            if (p.fixture.calendar?.region case final region? when room.cup.immortal) RegionPlaybook(region, dominion: !room.cup.ownerOnly),
            SandCard([
              Center(child: SizedBox(width: 250, child: Field(p.ground))),
              const SizedBox(height: 10),
              Text('Each home match wears its strip, which then rests.', style: sandText),
            ]),
            for (final s in p.ground.strips)
              StripCard(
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
          ]);
        },
      ),
    ),
  );
}

/// Who of a team is hurt or tired.
class _Fitness extends StatelessWidget {
  const _Fitness(this.room, this.side, {required this.last});
  final Room room;
  final Condition side;
  final bool last;

  static const Columns _fit = [('Fitness', 60)];

  @override
  Widget build(BuildContext context) {
    final pool = context.session.players;
    final hurt = side.players.where((c) => c.injury != null).length;
    final players = [...side.players]
      ..sort((a, b) => a.injury != null || b.injury != null ? (a.injury == null ? 1 : -1) : a.fitness.compareTo(b.fitness));
    return SandMore(
      'Fitness of ${room.cup.team(side.team)?.name ?? ''}',
      about: hurt == 0 ? 'Nobody is hurt' : count(hurt, 'injury', 'injuries'),
      name: 'fitness ${side.team}',
      last: last,
      [
        const FigureHead('', _fit, above: 0, inset: 0),
        for (final c in players)
          if (pool[c.player] case final player?)
            LastRow(
              c == players.last,
              child: PlayerRow(
                player,
                columns: _fit,
                cells: ['${c.fitness.round()}%'],
                about: '${c.band}, ${(c.injury ?? c.form).toLowerCase()}',
                tags: [if (c.injury != null) const Tag('Hurt', color: Tone.dangerFill)],
                lines: 2,
              ),
            ),
      ],
    );
  }
}
