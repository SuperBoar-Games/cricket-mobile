/// What is told about a franchise over all its tournaments: the headlines, its supporters and its rivals.
library;

import 'package:material_ui/material_ui.dart';

import 'buzz.dart';
import 'cup.dart';
import 'legacy.dart';
import 'models.dart';
import 'pages.dart';
import 'scene.dart';
import 'widgets.dart';

void _open(BuildContext context, int cup) => open<void>(context, CupPage(CupLink(cup))).ignore();

/// The entries of all [pages] by their id, such as the teams that are mentioned.
Map<dynamic, Json> _byId(List<Json> pages, String list) => {
  for (final page in pages)
    for (final Json one in page[list] as List) one['id']: one,
};

class NewsPage extends StatelessWidget {
  const NewsPage({super.key});

  @override
  Widget build(BuildContext context) => const ScenePage.parts({
    'Headlines': Paged('/v1/gullyverse/stories', 'stories', _stories, sand: true),
    'Supporters': Paged('/v1/gullyverse/supporters', 'supporters', _supporters, sand: true),
  }, title: 'News');

  static List<Widget> _stories(BuildContext context, List<Json> pages) {
    final cups = _byId(pages, 'cups'), teams = _byId(pages, 'teams');
    final all = [for (final page in pages) ...(page['stories'] as List).cast<Json>()];
    if (all.isEmpty) return const [Nothing('No headlines yet', 'They are written from what happens in your tournaments.')];
    return [
      for (final s in all)
        Headline(
          s['title'],
          s['post'] == null ? s['body'] : '“${s['body']}”',
          kind: s['type'],
          at: s['at'],
          by: [
            if (s['post'] case final Json post?) '${post['author']}, ${teams[post['team']]?['name'] ?? 'former team'}',
            if (cups[s['cup']] case final cup?) '${cup['name']}',
          ].join(', '),
          shirts: [
            for (final id in ((s['teams'] as List?) ?? const []).take(2))
              if (teams[id] case final team?) (team['jersey'], team['emblem']),
          ],
          lead: s == all.first,
          onTap: s['cup'] == null ? null : () => _open(context, s['cup']),
        ),
    ];
  }

  static List<Widget> _supporters(BuildContext context, List<Json> pages) {
    final cups = _byId(pages, 'cups'), teams = _byId(pages, 'teams');
    final all = [for (final page in pages) ...(page['supporters'] as List).cast<Json>()];
    if (all.isEmpty) return const [Nothing('Nobody has spoken yet', 'Supporters react to your matches once the first one is over.')];
    return [
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text('The supporters are made up, the results are real.', style: sandText),
      ),
      for (final f in all)
        SandRow(
          f['handle'],
          about: [
            f['body'],
            [f['personality'], ?cups[f['cup']]?['name']].join(', '),
          ].join('\n'),
          lead: switch (teams[f['team']]) {
            final team? => Shirt(team['jersey'], team['emblem'], size: 45),
            null => const Disc(Icon(Icons.groups)),
          },
        ),
    ];
  }
}

class RivalsPage extends StatelessWidget {
  const RivalsPage({super.key});

  @override
  Widget build(BuildContext context) => ScenePage(
    title: 'Rivals',
    body: Listed('/v1/gullyverse/rivals', (context, answer) {
      final all = (answer['rivals'] as List).cast<Json>();
      return [
        if (all.isEmpty) const Nothing('No rivals yet', 'Rivalries grow with every match against the same opponent, and fade without one.'),
        for (final r in all) ...[
          SandRow(
            r['name'],
            about: [
              [
                if (r['manager'] != '') r['manager'],
                if (r['computer']) 'computer',
                if (r['mode'] == 'glory') 'Glory' else 'Immortal',
              ].join(', '),
              'You won ${r['wins']}, lost ${r['losses']}${r['ties'] > 0 ? ' and tied ${r['ties']}' : ''}',
            ].join('\n'),
            lead: Shirt(r['jersey'], r['emblem'], size: 72),
            last: true,
          ),
          Heat(r['status'], r['intensity']),
          Happened('${r['id']}', (r['events'] as List).cast<Json>()),
        ],
      ];
    }),
  );
}
