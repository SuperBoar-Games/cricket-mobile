/// What is told about a franchise over all its tournaments: the headlines, its supporters and its rivals.
library;

import 'package:material_ui/material_ui.dart';

import 'buzz.dart';
import 'cup.dart';
import 'cup_matches.dart' show StageCard;
import 'legacy.dart';
import 'models.dart';
import 'pages.dart';
import 'scene.dart';
import 'speech.dart';
import 'stories.dart';
import 'theme.dart';
import 'widgets.dart';

void _open(BuildContext context, int cup) => open<void>(context, CupPage(CupLink(cup))).ignore();

/// The entries of all [pages] by their id, such as the teams that are mentioned.
Map<dynamic, Json> _byId(List<Json> pages, String list) => {
  for (final page in pages)
    for (final Json one in page[list] as List) one['id']: one,
};

Widget _shirt(Json? team, double size) => team == null ? const Disc(Icon(Icons.groups)) : Shirt(team['jersey'], team['emblem'], size: size);

class NewsPage extends StatelessWidget {
  const NewsPage({super.key});

  @override
  Widget build(BuildContext context) => const ScenePage.parts({
    'Headlines': Paged(
      '/v1/gullyverse/stories',
      'stories',
      _stories,
      sand: true,
      loading: Loading('Opening the news', [Pale.match, Pale.list]),
    ),
    'Supporters': Paged(
      '/v1/gullyverse/supporters',
      'supporters',
      _supporters,
      sand: true,
      loading: Loading('Loading the supporters', [Pale.list]),
    ),
  }, title: 'News');

  /// The most important of the newest first, and then a card for each day.
  static List<Widget> _stories(BuildContext context, List<Json> pages) {
    final cups = _byId(pages, 'cups'), teams = _byId(pages, 'teams');
    final all = [for (final page in pages) ...storiesOf(page['stories'])];
    if (all.isEmpty) return const [Nothing('No headlines yet', 'They are written from what happens in your tournaments.')];
    final lead = frontPage(all).lead, days = <String, List<Story>>{};
    for (final s in all) {
      if (s.id != lead?.id) (days[s.at == null ? '' : dayText(context, s.at!)] ??= []).add(s);
    }
    return [
      if (lead != null) _Lead(lead, teams, cups),
      for (final (day, groups) in days.entries.map((e) => (e.key, inGroups(e.value))))
        SandPart(day, [
          for (final group in groups)
            if (group.length > 1)
              AlikeStories(
                group,
                storyTable(
                  context,
                  group,
                  shirt: (id) => _shirt(teams[id], 40),
                  team: (id) => teams[id]?['name'] ?? 'Former team',
                  way: (s) =>
                      () => _open(context, s.j['cup']),
                ),
                name: '$day ${group.first.kind}',
                lead: _shirt(teams[group.first.teams.firstOrNull], 45),
                last: group == groups.last,
              )
            else
              _Row(group.first, teams, cups, last: group == groups.last),
        ]),
    ];
  }

  static List<Widget> _supporters(BuildContext context, List<Json> pages) {
    final cups = _byId(pages, 'cups'), teams = _byId(pages, 'teams');
    final all = [for (final page in pages) ...(page['supporters'] as List).cast<Json>()];
    if (all.isEmpty) return const [Nothing('Nobody has spoken yet', 'Supporters react to your matches once the first one is over.')];
    return [
      SandPart('Supporters', aside: const Text('Made up from the results'), [
        for (final f in saidOnce(all))
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 8),
            child: Speech(
              f['body'],
              name: f['handle'],
              about: [f['personality'], ?cups[f['cup']]?['name']].join(', '),
              shirt: switch (teams[f['team']]) {
                final t? => (t['jersey'], t['emblem']),
                null => null,
              },
            ),
          ),
      ]),
    ];
  }
}

/// Who wrote a statement, and the tournament it is from.
String _from(Story s, Map<dynamic, Json> teams, Map<dynamic, Json> cups) => [
  if (s.post case final post?) '${post['author']}, ${teams[post['team']]?['name'] ?? 'former team'}',
  ?cups[s.j['cup']]?['name'],
].join(', ');

String _bodyOf(Story s) => s.post == null ? s.body : '“${s.body}”';

class _Lead extends StatelessWidget {
  const _Lead(this.story, this.teams, this.cups);
  final Story story;
  final Map<dynamic, Json> teams, cups;

  @override
  Widget build(BuildContext context) {
    final s = story, scores = s.scores, sides = [for (final id in s.teams.take(2)) ?teams[id]], cup = s.j['cup'];
    final about = [_from(s, teams, cups), if (s.at case final at?) dayMid(context, at)].where((t) => t.isNotEmpty).join(', ');
    return StageCard(
      [for (final t in sides) (t['jersey'], t['emblem'])],
      s.fixture != null,
      [
        Text(s.title, style: big(28, color: Shade.cream)),
        const SizedBox(height: 6),
        Text(_bodyOf(s), style: seaText.copyWith(fontSize: 16)),
        const SizedBox(height: 8),
        Text(about, style: seaText),
      ],
      signs: scores.length == sides.length ? [for (final score in scores) Sign(score)] : [signOf(context, s)],
      onTap: cup == null ? null : () => _open(context, cup),
    );
  }
}

/// A headline. A match has its scores under it as fields, and nothing says them again.
class _Row extends StatelessWidget {
  const _Row(this.story, this.teams, this.cups, {required this.last});
  final Story story;
  final Map<dynamic, Json> teams, cups;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final s = story, scores = s.scores, cup = s.j['cup'], from = _from(s, teams, cups);
    final VoidCallback? go = cup == null ? null : () => _open(context, cup);
    if (scores.length != s.teams.length || scores.isEmpty) {
      return SandRow(
        s.title,
        about: _bodyOf(s),
        more: Text(from, style: sandText.copyWith(fontSize: 13)),
        lead: _shirt(teams[s.teams.firstOrNull], 45),
        onTap: go,
        last: last,
      );
    }
    return SandLine(
      onTap: go,
      last: last,
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                Text(s.title, style: bold.copyWith(fontSize: 16)),
                for (final (i, id) in s.teams.indexed)
                  Row(
                    spacing: 10,
                    children: [
                      _shirt(teams[id], 32),
                      Expanded(
                        child: Text(
                          teams[id]?['name'] ?? 'Former team',
                          style: TextStyle(fontSize: 15, fontWeight: i == 0 ? FontWeight.w600 : null),
                        ),
                      ),
                      Text(scores[i], style: big(18, color: i == 0 ? Shade.dark : Shade.onSand)),
                    ],
                  ),
                Text([_margin(s), from].where((t) => t.isNotEmpty).join(', '), style: sandText.copyWith(fontSize: 13)),
              ],
            ),
          ),
          if (go != null) const Icon(Icons.chevron_right, color: Shade.onSand),
        ],
      ),
    );
  }

  static String _margin(Story s) {
    final Json margin = s.facts['margin'] ?? const {};
    final runs = margin['runs'], wickets = margin['wickets'];
    return runs != null
        ? 'Won by ${count(runs, 'run')}'
        : wickets != null
        ? 'Won by ${count(wickets, 'wicket')}'
        : '';
  }
}

// ---------- Rivals ----------

class RivalsPage extends StatelessWidget {
  const RivalsPage({super.key});

  @override
  Widget build(BuildContext context) => ScenePage(
    title: 'Rivals',
    body: Listed('/v1/gullyverse/rivals', loading: const Loading('Looking for your rivals', [Pale.match, Pale.list]), (context, answer) {
      final all = (answer['rivals'] as List).cast<Json>();
      if (all.isEmpty) {
        return const [Nothing('No rivals yet', 'Rivalries grow with every match against the same opponent, and fade without one.')];
      }
      return [
        _duel(context, all.first, named: true),
        if (all.length > 1)
          SandPart('More rivals', [
            for (final r in all.skip(1))
              SandRow(
                r['name'],
                about: '${r['status']}, ${_modeOf(r)}',
                lead: Shirt(r['jersey'], r['emblem'], size: 45),
                end: Warmth(r['intensity']),
                onTap: () => openSheet<void>(context, Sheet(r['name'], [_duel(context, r)])),
                last: r == all.last,
              ),
          ]),
      ];
    }),
  );

  static String _modeOf(Json r) => r['mode'] == 'glory' ? 'Glory' : 'Immortal';
  static String _who(Json r) => [if (r['manager'] != '') r['manager'], if (r['computer']) 'computer', _modeOf(r)].join(', ');

  /// Where the page tells the name already, it is not [named].
  static Widget _duel(BuildContext context, Json r, {bool named = false}) {
    final events = (r['events'] as List).cast<Json>();
    final bids = [...events.where((e) => '${e['id']}'.startsWith('auction:'))];
    return StageCard(
      [(r['jersey'], r['emblem'])],
      false,
      [
        if (named) Text(r['name'], style: big(28, color: Shade.cream)),
        Text(_who(r), style: seaText),
        const SizedBox(height: 12),
        Heat(r['status'], r['intensity']),
        const SizedBox(height: 12),
        Facts([('Won', '${r['wins']}'), ('Lost', '${r['losses']}'), ('Tied', '${r['ties']}')]),
        const SizedBox(height: 6),
        for (final e in events)
          if (!bids.contains(e))
            Happening(
              e['label'],
              switch (DateTime.tryParse(e['at'] ?? '')) {
                final at? => dayText(context, at.toLocal()),
                null => '',
              },
              points: e['points'],
              onTap: e['cup'] == null ? null : () => _open(context, e['cup']),
            ),
        if (bids.isNotEmpty)
          Happening(
            count(bids.length, 'bidding duel'),
            bothBid([for (final e in bids) '${e['label']}'.replaceFirst('Bidding duel for ', '')]),
            points: bids.fold<int>(0, (n, e) => n + (e['points'] as int)),
          ),
      ],
    );
  }
}
