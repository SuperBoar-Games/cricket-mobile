/// Players: a row, a sheet with everything about one, and the pool of an auction.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'career.dart';
import 'compare.dart';
import 'friendly_shortlist.dart';
import 'game.dart' show lastName;
import 'models.dart';
import 'motion.dart';
import 'room.dart';
import 'scene.dart';
import 'sections.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

typedef Rated = (String, num);

List<Rated> batRatings(Player p) => [
  ('Timing', p.bat['timing']),
  ('Power', p.bat['power']),
  ('v pace', p.bat['pace']),
  ('v spin', p.bat['spin']),
  ('Rotation', p.bat['rotation']),
  ('Defence', p.bat['defence']),
];

List<Rated> bowlRatings(Player p) => [
  for (final (label, key) in [
    ...p.spins
        ? const [('Turn', 'turn'), ('Flight', 'flight'), ('Drift', 'drift')]
        : const [('Pace', 'pace'), ('Swing', 'swing'), ('Seam', 'seam')],
    ('Control', 'control'),
    ('Variations', 'variations'),
    ('Threat', 'wicketThreat'),
  ])
    (label, p.bowl![key] ?? 0),
];

List<Rated> fieldingRatings(Player p, {bool? includeKeeping}) => [
  ('Catching', p.details['fielding']['catching']),
  ('Ground', p.details['fielding']['ground']),
  if (includeKeeping ?? (p.role == 'Keeper' || p.details['fielding']['keeping'] > 0)) ('Keeping', p.details['fielding']['keeping']),
];

List<Rated> personalityRatings(Player p) => [('Composure', p.details['composure']), ('Leadership', p.details['leadership'])];

/// Rating groups shared by the live lot and the full player profile.
List<Widget> playerRatingGroups(Player p, {Player? average, Widget? averageKey}) {
  final batsFirst = p.role != 'Bowler', fielding = fieldingRatings(p);
  final batting = Ratings(
    'Batting ratings',
    batRatings(p),
    average: average == null ? null : batRatings(average),
    aside: batsFirst ? averageKey : null,
  );
  final bowling = p.bowl == null
      ? const Text('No bowling ratings recorded.')
      : Ratings(
          p.spins ? 'Spin bowling ratings' : 'Pace bowling ratings',
          bowlRatings(p),
          average: average?.bowl == null ? null : bowlRatings(average!),
          aside: batsFirst ? null : averageKey,
        );
  return [
    if (batsFirst) ...[batting, bowling] else ...[bowling, batting],
    Ratings(
      'Fielding ratings',
      fielding,
      average: average == null ? null : fieldingRatings(average, includeKeeping: fielding.any((r) => r.$1 == 'Keeping')),
    ),
    Ratings('Personality', personalityRatings(p), average: average == null ? null : personalityRatings(average)),
  ];
}

/// Ratings from 0 to 100, three in a row, each with its bar and, where it is known, a mark at the average.
class Ratings extends StatelessWidget {
  const Ratings(this.title, this.rows, {super.key, this.average, this.aside});

  /// Null where nothing else stands beside them.
  final String? title;
  final List<Rated> rows;

  /// The same ratings in the same order.
  final List<Rated>? average;

  /// At the end of the line of the [title].
  final Widget? aside;

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme, soft = colours.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (title != null)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                title!,
                style: small.copyWith(color: soft, fontWeight: FontWeight.w600),
              ),
              ?aside,
            ],
          ),
        Grid(
          columns: switch (MediaQuery.textScalerOf(context).scale(10)) {
            > 18 => 1,
            > 13 => 2,
            _ => rows.length == 4 ? 2 : 3,
          },
          gap: 12,
          children: [
            for (final (i, (label, value)) in rows.indexed)
              Column(
                spacing: 3,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Whole(label, lines: 1, style: small.copyWith(color: soft, height: 1.2)),
                      ),
                      Text('${value.round()}', style: big(19, color: colours.onSurface)),
                    ],
                  ),
                  Semantics(
                    label: average == null ? null : 'average ${average![i].$2.round()}',
                    child: CustomPaint(
                      foregroundPainter: average == null ? null : AverageMark(average![i].$2 / 100, colours.onSurface, colours.surface),
                      child: LinearProgressIndicator(value: value / 100),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

/// A short line across a bar at a share of its length, with an edge that keeps it apart from both parts of the bar.
class AverageMark extends CustomPainter {
  const AverageMark(this.at, this.ink, this.edge);
  final num at;
  final Color ink, edge;

  @override
  void paint(Canvas canvas, Size size) {
    final x = (size.width * at).clamp(1.5, size.width - 1.5);
    canvas
      ..drawRect(Rect.fromLTRB(x - 3, 0, x + 3, size.height), Paint()..color = edge)
      ..drawRRect(RRect.fromLTRBR(x - 1.5, -2, x + 1.5, size.height + 2, const Radius.circular(1.5)), Paint()..color = ink);
  }

  @override
  bool shouldRepaint(AverageMark old) => old.at != at || old.ink != ink || old.edge != edge;
}

/// How something went from one time to the next: a column for each with its figure on top, the latest at the right.
class Course extends StatelessWidget {
  const Course(this.about, this.times, {super.key, required this.full, this.latest = true});
  final String about;

  /// Whether the last column is the newest of all.
  final bool latest;
  final List<({num value, String text, Widget? foot})> times;

  /// The least that fills the height.
  final num full;

  static const _high = 72.0;

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme, most = times.fold(full, (n, t) => max(n, t.value));
    return Semantics(
      label: '$about, ${latest ? 'the latest' : 'the newest of them'} last: ${times.map((t) => t.text).join(', ')}',
      excludeSemantics: true,
      child: Column(
        spacing: 4,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 6,
            children: [
              for (final t in times)
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(t.text.replaceFirst('-', '−'), style: big(18, color: colours.onSurface)),
                      ),
                      const SizedBox(height: 3),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: colours.primary,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                        ),
                        child: SizedBox(width: 44, height: max(3, _high * t.value / most)),
                      ),
                      if (t.foot != null) Padding(padding: const EdgeInsets.only(top: 4), child: t.foot),
                    ],
                  ),
                ),
            ],
          ),
          DefaultTextStyle.merge(
            style: tiny.copyWith(color: colours.onSurfaceVariant),
            child: Row(
              children: [
                Expanded(child: Text(about)),
                if (latest) const Text('Latest'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The shirt of a player from behind, that of the last team of the [career] in this game.
class PlayerShirt extends StatelessWidget {
  const PlayerShirt(this.player, this.career, {super.key, required this.size});
  final Player player;

  /// The server's answer, once it is there.
  final Json? career;
  final double size;

  @override
  Widget build(BuildContext context) {
    final last = (career?['cups'] as List?)?.firstOrNull?['team'];
    final team = last == null ? null : (career!['teams'] as List).where((t) => t['id'] == last).firstOrNull;
    return ShirtBack(team?['jersey'], size: size, name: lastName(player.name), number: player.shirt);
  }
}

/// Who a player is, over the career.
class PlayerHead extends StatelessWidget {
  const PlayerHead(this.player, {super.key, required this.shirt});
  final Player player;
  final Widget shirt;

  @override
  Widget build(BuildContext context) {
    final p = player, colours = Theme.of(context).colorScheme, large = largeText(context);
    final name = Text(p.name, style: big(large ? 23 : 30, color: colours.onSurface, height: 1.1));
    final details = Row(
      spacing: 14,
      children: [
        shirt,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              if (!large) name,
              Text(
                '${roleText(p)}, ${p.age}, ${p.nation}',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: colours.onSurface),
              ),
              Text(
                '${p.capped ? 'Capped' : 'Uncapped'}${p.overseas ? ', overseas' : ''}, form ${(p.details['form'] as num).toStringAsFixed(1)}',
                style: small.copyWith(color: colours.onSurface),
              ),
            ],
          ),
        ),
      ],
    );
    if (!large) return details;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [name, details]);
  }
}

void showPlayer(BuildContext context, Player player) => openSheet<void>(context, OnSea(child: _PlayerSheet(player))).ignore();

class _PlayerSheet extends StatelessWidget {
  const _PlayerSheet(this.player);
  final Player player;

  /// The shirt is that of the last team in this game, and everything else is there without the answer.
  @override
  Widget build(BuildContext context) => Fetch(
    '/v1/players/${Uri.encodeComponent(player.id)}/career',
    instead: (context, _) => _sheet(context, null),
    (context, answer, _) => _sheet(context, answer),
  );

  Widget _sheet(BuildContext context, Json? here) {
    final p = player, career = p.career;
    final Json? average = here?['average'];
    final num? india = p.details['conditions']?['indianConditionsAdaptability'];
    String one(Object? n) => (n as num).toStringAsFixed(1);
    // An average has the fields of a player's own ratings, but not how such a player bowls.
    final usual = average == null
        ? null
        : Player({
            'details': {
              ...average,
              'bowl': average['bowl'] == null ? null : <String, dynamic>{...average['bowl'], 'style': p.bowl?['style']},
            },
          });
    final key = usual == null ? null : _Key('Average of all ${Player.kinds[p.kind].toLowerCase()}');
    final parts = <Widget>[
      _Hero(p, here),
      Facts(
        [
          ('Base price', shortMoney(p.basePrice)),
          ('T20 matches', '${career?['matches'] ?? 0}'),
          if (p.overseas && india != null) ('In India', '${one(india)} / 10'),
        ],
        columns: p.overseas && india != null ? 3 : 2,
        color: Shade.dark2,
      ),
      _Form(p),
      ...playerRatingGroups(p, average: usual, averageKey: key),
      ...playerCareerRecords(p),
      Give(FilledButton(style: second, onPressed: () => open<void>(context, CareerPage(p)), child: const Text('Matches in this game'))),
    ];
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.viewPaddingOf(context).bottom),
      itemCount: parts.length,
      separatorBuilder: (_, _) => const SizedBox(height: 20),
      itemBuilder: (_, i) => parts[i],
    );
  }
}

String playerStyle(Player p) => [
  p.leftHanded ? 'Left-hand bat' : 'Right-hand bat',
  if (p.plays.isNotEmpty) p.plays.toLowerCase(),
  if (p.bowl != null) '${p.bowl!['leftArm'] ? 'left' : 'right'}-arm ${p.bowl!['type']}',
  if (p.phase.isNotEmpty) 'best in the ${p.phase.toLowerCase()}',
].join(', ');

List<Widget> playerCareerRecords(Player p) {
  final Json? bat = p.career?['batting'], bowl = p.career?['bowling'];
  String one(num n) => n.toStringAsFixed(1);
  final facts = [
    if (bat != null && bat['innings'] > 0)
      _Career('T20 batting', [
        ('Innings', '${bat['innings']}'),
        ('Runs', '${bat['runs']}'),
        ('Average', one(bat['average'])),
        ('Strike rate', one(bat['strikeRate'])),
        ('Highest', '${bat['best']}'),
        ('50s / 100s', '${bat['fifties']} / ${bat['hundreds']}'),
      ]),
    if (bowl != null && bowl['wickets'] > 0)
      _Career('T20 bowling', [
        ('Overs', '${bowl['overs']}'),
        ('Wickets', '${bowl['wickets']}'),
        ('Economy', one(bowl['economy'])),
        ('Average', one(bowl['average'])),
        ('Strike rate', one(bowl['strikeRate'])),
        ('Best', '${bowl['best']}'),
      ]),
  ];
  if (facts.isEmpty) return [const Text('No T20 record yet.', style: small)];
  return p.role == 'Bowler' ? facts.reversed.toList() : facts;
}

/// The player's shirt from behind, and beside it who wears it.
class _Hero extends StatelessWidget {
  const _Hero(this.player, this.career);
  final Player player;
  final Json? career;

  @override
  Widget build(BuildContext context) {
    final p = player, large = largeText(context);
    final person = [
      if (p.details['height'] case final num tall) '${tall.round()} cm tall',
      if (p.details['birthday'] case [final int month, final int day])
        'birthday ${MaterialLocalizations.of(context).formatShortMonthDay(DateTime(2000, month, day))}',
    ].join(', ');
    final who = [
      Text(p.name, style: big(large ? 23 : 30, height: 1.05)),
      Text('${roleText(p)}, ${p.age}, ${p.nation}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
    ];
    final about = [
      Text('${p.capped ? 'Capped' : 'Uncapped'}${p.overseas ? ', overseas' : ''}', style: small.copyWith(color: Shade.cream)),
      Text(playerStyle(p), style: small),
      if (person.isNotEmpty) Text(person, style: small),
    ];
    Widget words(List<Widget> lines) => Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: lines);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          spacing: 14,
          children: [
            PlayerShirt(p, career, size: large ? 112 : 160),
            Expanded(child: words([...who, if (!large) ...about])),
          ],
        ),
        if (large) words(about),
      ],
    );
  }
}

/// How the player did in the last matches before this game, and the figure the game has made of it.
class _Form extends StatelessWidget {
  const _Form(this.player);
  final Player player;

  @override
  Widget build(BuildContext context) {
    // The server has the latest first.
    final recent = [...(player.career?['form'] as List? ?? const []).cast<String>().reversed];
    return DecoratedBox(
      decoration: BoxDecoration(color: Shade.dark2, borderRadius: BorderRadius.circular(10)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Form', style: small.copyWith(fontWeight: FontWeight.w600)),
                ),
                Text.rich(
                  TextSpan(
                    text: (player.details['form'] as num).toStringAsFixed(1),
                    children: const [TextSpan(text: ' / 10', style: small)],
                  ),
                  style: big(22),
                ),
              ],
            ),
            if (recent.isEmpty)
              const Text('No T20 match yet.', style: small)
            else
              Course(
                'Last T20 matches',
                // A short innings or a day without wickets has to look like one, also when all five were.
                full: recent.any((f) => f.contains('/')) ? 4 : 60,
                [for (final f in recent) (value: int.parse(RegExp(r'^\d+').stringMatch(f) ?? '0'), text: f, foot: null)],
              ),
          ],
        ),
      ),
    );
  }
}

/// What the marks on the bars are.
class _Key extends StatelessWidget {
  const _Key(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      const DecoratedBox(
        decoration: BoxDecoration(color: Shade.cream, borderRadius: BorderRadius.all(Radius.circular(1.5))),
        child: SizedBox(width: 3, height: 12),
      ),
      Flexible(child: Text(text, style: tiny)),
    ],
  );
}

class _Career extends StatelessWidget {
  const _Career(this.title, this.rows);
  final String title;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      Text(title, style: small.copyWith(fontWeight: FontWeight.w600)),
      Facts(rows),
    ],
  );
}

/// What each part of the game brought a player, in a match or in all of them.
class PointsRow extends StatelessWidget {
  const PointsRow(this.name, this.points, {super.key, required this.shirt, required this.team, this.onTap});
  final String name;
  final Json points;

  /// The [shirt] shows the [team], and a screen reader says it.
  final Widget shirt;
  final String team;
  final VoidCallback? onTap;

  static const Columns columns = [('Batting', 56), ('Bowling', 60), ('Fielding', 60), ('Points', 52)];

  @override
  Widget build(BuildContext context) => FigureRow(
    name,
    columns,
    [
      for (final part in const ['batPoints', 'bowlPoints', 'fieldPoints', 'points']) '${(points[part] as num?)?.round() ?? ''}',
    ],
    main: 3,
    about: '',
    aboutLabel: team,
    lead: shirt,
    onTap: onTap,
  );
}

/// The one figure of a list that only says what players cost.
const Columns priced = [('Price', 84)];

class PlayerRow extends StatelessWidget {
  const PlayerRow(
    this.player, {
    super.key,
    this.columns = priced,
    required this.cells,
    this.main,
    this.lead,
    this.disc = true,
    this.tags = const [],
    this.about,
    this.lines = 1,
    this.more,
    this.strip,
    this.after = const [],
    this.onTap,
    this.last = false,
  });

  PlayerRow.price(
    this.player,
    int? price, {
    super.key,
    this.about,
    this.lines = 1,
    this.tags = const [],
    this.more,
    this.strip,
    this.after = const [],
    this.onTap,
  }) : columns = priced,
       cells = [price == null ? '' : shortMoney(price)],
       main = null,
       lead = null,
       disc = true,
       last = false;

  final Player player;
  final Columns columns;
  final List<String> cells;
  final int? main;

  /// Before the sign of the role.
  final Widget? lead;

  /// Shows the sign of the role. Without it [about] names the role.
  final bool disc;
  final List<Widget> tags;

  /// In place of the country and the age.
  final String? about;
  final int lines;

  /// Under the row.
  final Widget? more;

  /// Below the whole row.
  final Widget? strip;
  final List<Widget> after;

  /// Without it the player opens.
  final VoidCallback? onTap;
  final bool last;

  static Widget get _overseas => Icon(Icons.flight, size: 15, color: Shade.onSand, semanticLabel: 'Overseas');

  @override
  Widget build(BuildContext context) => FigureRow(
    player.name,
    columns,
    cells,
    main: main,
    lead: Row(mainAxisSize: MainAxisSize.min, children: [?lead, if (disc) RoleDisc(player.kind, size: 36)]),
    mark: player.overseas ? _overseas : null,
    tags: tags,
    about: about ?? '${player.nation}, ${player.age}',
    aboutLabel: [
      if (disc) roleText(player),
      if (about case final about? when about.isNotEmpty) about,
      player.nation,
      player.age,
    ].join(', '),
    lines: lines,
    more: more,
    strip: strip,
    after: after,
    last: last,
    onTap: onTap ?? () => showPlayer(context, player),
  );
}

/// Every rating of a player, each under its name.
class AllRatings extends StatelessWidget {
  const AllRatings(this.player, {super.key});
  final Player player;

  static const _names = {
    'Form': 'Form',
    'Timing': 'Timing',
    'Power': 'Power',
    'v pace': 'v pace',
    'v spin': 'v spin',
    'Rotation': 'Rotation',
    'Defence': 'Defence',
    'Threat': 'Threat',
    'Control': 'Control',
    'Variety': 'Variations',
    'Keeping': 'Keeping',
    'Catching': 'Catching',
    'Ground': 'Ground',
  };

  @override
  Widget build(BuildContext context) {
    final ica = !player.overseas ? null : player.details['conditions']?['indianConditionsAdaptability'];
    final cells = [
      for (final MapEntry(key: name, value: said) in _names.entries)
        if (measured(name, player) case final text when text.isNotEmpty) (said, text, said),
      if (ica is num && ica > 0) ('ICA', ica.toStringAsFixed(1), 'Indian Conditions Adaptability out of 10'),
    ];
    return Grid(
      columns: largeText(context) ? 3 : 5,
      gap: 6,
      children: [
        for (final (name, text, said) in cells)
          Semantics(
            label: '$said $text',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(name, style: sandText.copyWith(fontSize: 12.5, height: 1.25)),
                ),
                Text(text, style: figures.copyWith(fontSize: 15, height: 1.3, color: Shade.ink)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Scouting information applies to the manager's chosen home pitch.
class AuctionScout extends StatelessWidget {
  const AuctionScout(this.player, this.pitch, {super.key, this.by = 'Price', this.featured = false});
  final Player player;

  /// What the list is sorted by, which is then one of the figures.
  final String by;
  final String? pitch;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final form = player.details['form'], ica = player.details['conditions']?['indianConditionsAdaptability'];
    final metrics = [
      if (form is num) _ScoutRating('Form', form, featured: featured),
      if (player.overseas && ica is num)
        _ScoutRating(featured ? 'India adaptability (ICA)' : 'ICA', ica, featured: featured, explanation: 'Indian Conditions Adaptability'),
    ];
    final suits = player.suitsPitch(pitch);
    if (!featured) return _Strip(player, by, form, ica, suits: suits);
    final fits = suits ? const Tag('Suits your pitch', color: Color(0xff14532d)) : null;
    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          if (metrics.isNotEmpty)
            Grid(
              columns: metrics.length > 1 && box.maxWidth >= MediaQuery.textScalerOf(context).scale(155) + 75 ? 2 : 1,
              children: metrics,
            ),
          ?fits,
        ],
      ),
    );
  }
}

/// The figures that say most about a player, each under its name. Five places, so that the same one stands at the same place in
/// every row.
class _Strip extends StatelessWidget {
  const _Strip(this.player, this.by, this.form, this.ica, {required this.suits});
  final Player player;
  final String by;
  final Object? form, ica;
  final bool suits;

  @override
  Widget build(BuildContext context) {
    final own = figuresFor([player.kind], by).where((name) => name != 'Form' && name != 'Price').take(2);
    final caption = sandText.copyWith(fontSize: 12, height: 1.25);
    Widget cell(String name, String value, {bool marked = false, String? said}) => Semantics(
      label: '${said ?? name}, $value',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, style: caption),
            DecoratedBox(
              decoration: BoxDecoration(
                color: marked ? const Color(0xffd8edcb) : null,
                borderRadius: const BorderRadius.all(Radius.circular(6)),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: marked ? 5 : 0),
                child: Text(
                  value,
                  style: figures.copyWith(fontSize: marked ? 13 : 15, height: 1.3, color: marked ? const Color(0xff234a27) : Shade.ink),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    String points(Object? value) => value is num ? value.toStringAsFixed(1) : '';
    final cells = [
      if (form is num) cell('Form', points(form), said: 'Form out of 10') else null,
      for (final name in own) cell(name, measured(name, player)),
      if (player.overseas && ica is num) cell('ICA', points(ica), said: 'Indian Conditions Adaptability out of 10') else null,
      if (suits) cell('Pitch', 'Suits', marked: true, said: 'Your pitch') else null,
    ];
    return DecoratedBox(
      decoration: BoxDecoration(color: Shade.ink.withValues(alpha: 0.07), borderRadius: const BorderRadius.all(Radius.circular(10))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 5, 8, 5),
        child: Row(spacing: 6, children: [for (final c in cells) Expanded(child: c ?? const SizedBox())]),
      ),
    );
  }
}

class _ScoutRating extends StatelessWidget {
  const _ScoutRating(this.label, this.value, {required this.featured, this.explanation});
  final String label;
  final num value;
  final bool featured;
  final String? explanation;

  @override
  Widget build(BuildContext context) {
    final score = value.toStringAsFixed(1);
    final caption = sandText.copyWith(fontSize: featured ? 13 : 12);
    final points = TextSpan(
      text: score,
      style: featured ? big(23, color: Shade.ink) : figures.copyWith(color: Shade.ink),
    );
    final metric = Text.rich(
      TextSpan(
        style: caption,
        children: [
          TextSpan(text: featured ? '$label\n' : '$label '),
          points,
          const TextSpan(text: '/10'),
        ],
      ),
      semanticsLabel: '${explanation ?? label}, $score out of 10',
    );
    return explanation == null ? metric : Tooltip(message: explanation!, excludeFromSemantics: true, child: metric);
  }
}

/// [rows] under their [names], without the empty groups.
List<(String, List<T>)> groupsOf<T extends Object>(List<T> rows, List<String> names, int Function(T) groupOf) => [
  for (final (i, name) in names.indexed)
    if (rows.where((r) => groupOf(r) == i).toList() case final group when group.isNotEmpty) (name, group),
];

/// How many of each kind there are, with their icons.
class RoleCounts extends StatelessWidget {
  const RoleCounts(this.players, {super.key, this.overseasLimit});
  final List<Player> players;
  final int? overseasLimit;

  static const _names = ['Batters', 'Keepers', 'All-round', 'Fast', 'Spin'];

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.6,
    child: Grid(
      columns: largeText(context)
          ? 2
          : overseasLimit != null
          ? 3
          : _names.length,
      children: [
        for (final (kind, name) in (overseasLimit == null ? _names : ['Batters', 'Keepers', 'All-rounders', 'Bowlers', 'Overseas']).indexed)
          MergeSemantics(
            // A tile for each: in one line nobody could tell whose number is whose.
            child: Container(
              padding: const EdgeInsets.fromLTRB(2, 8, 2, 6),
              decoration: BoxDecoration(color: Color.lerp(SandCard.ground.color, Shade.sand, 0.6), borderRadius: BorderRadius.circular(10)),
              child: Column(
                spacing: 4,
                children: [
                  if (kind == 4 && overseasLimit != null)
                    const SizedBox(height: 30, child: Icon(Icons.flight, semanticLabel: 'Overseas'))
                  else
                    RoleDisc(kind, size: 30),
                  Text(
                    kind == 4 && overseasLimit != null
                        ? '${players.where((p) => p.overseas).length}/$overseasLimit'
                        : '${players.where((p) => kind == 3 && overseasLimit != null ? p.kind >= 3 : p.kind == kind).length}',
                    style: big(24, height: 1),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(name, softWrap: false, style: sandText.copyWith(fontSize: 12)),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

enum _List { coming, sold, unsold }

/// The players still to come, sold and unsold.
class PlayersPage extends StatefulWidget {
  const PlayersPage(this.room, {super.key});
  final Room room;

  @override
  State<PlayersPage> createState() => _PlayersPageState();
}

class _PlayersPageState extends State<PlayersPage> with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: _List.values.length, vsync: this)..addListener(() => setState(() => _savedOnly = false));
  _List get _shown => _List.values[_tabs.index];
  final _finder = Finder('Price');
  bool _savedOnly = false;
  void _changed() => setState(() {});

  @override
  void initState() {
    super.initState();
    widget.room.shortlist.addListener(_changed);
  }

  @override
  void dispose() {
    widget.room.shortlist.removeListener(_changed);
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.session, cup = widget.room.cup, lot = cup.auction;
    final results = {
      for (final r in cup.results)
        if (r.team != null) r.player: r,
    };
    final counts = {_List.coming: lot?.coming.length ?? 0, _List.sold: results.length, _List.unsold: lot?.unsold.length ?? 0};
    final watch = cup.friendly && widget.room.you.team != null && lot != null, saved = widget.room.shortlist.value;
    final showingSaved = watch && _savedOnly;
    final allowBookmarks = watch && (showingSaved || _shown == _List.coming || lot.phase == 'nominating');
    final Iterable<String> ids = showingSaved
        ? (saved ?? <String>{})
        : switch (_shown) {
            _List.coming => lot?.coming ?? const <String>[],
            _List.sold => results.keys,
            _List.unsold => lot?.unsold ?? const <String>[],
          };
    final sold = !showingSaved && _shown == _List.sold;
    int price(Player p) => results[p.id]?.price ?? p.basePrice;
    final players = [
      for (final id in ids)
        if (session.players[id] case final p? when _finder.fits(p)) p,
    ]..sort((a, b) => sold && _finder.by == 'Price' && price(a) != price(b) ? price(b) - price(a) : _finder.order(a, b));
    final bySet = !showingSaved && _shown == _List.coming && lot?.round == 0;
    final groups = bySet ? groupsOf(players, session.sets, (p) => p.set) : groupsOf(players, Player.kinds, (p) => p.kind);
    return OpenSky(
      child: Pull(
        widget.room.ask,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: _bay - 54 + NameBar.highWithFigures(context),
              child: CustomPaint(
                painter: const FarShore(Offset(258, -26), 20),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: NameBar(
                      const ['To come', 'Sold', 'Unsold'],
                      figures: [for (final l in _List.values) '${counts[l]}'],
                      controller: _tabs,
                      height: NameBar.highWithFigures(context),
                      ground: nameGround,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Shore(
                child: Column(
                  children: [
                    const SizedBox(height: 14),
                    FinderBar(_finder, () => setState(() {})),
                    if (watch)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: saved == null
                              ? TextButton.icon(
                                  onPressed: () => attempt(context, widget.room.loadShortlist),
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('Load shortlist'),
                                )
                              : FilterChip(
                                  selected: _savedOnly,
                                  avatar: const Icon(Icons.bookmark_outline, size: 18),
                                  label: Text('Shortlist ${widget.room.activeShortlist.length}/$auctionShortlistLimit'),
                                  onSelected: (on) => setState(() => _savedOnly = on),
                                ),
                        ),
                      ),
                    Expanded(
                      child: groups.isEmpty
                          ? EmptyList(
                              Nothing(
                                showingSaved && (saved?.isEmpty ?? true)
                                    ? 'Your shortlist is empty'
                                    : showingSaved || counts[_shown]! > 0
                                    ? 'No player fits'
                                    : switch (_shown) {
                                        _List.coming => 'Nobody is left to come',
                                        _List.sold => 'Nobody is sold yet',
                                        _List.unsold => 'Nobody is unsold',
                                      },
                                null,
                              ),
                              padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
                            )
                          : PinnedLists(key: PageStorageKey(_shown), bottom: 24 + MediaQuery.paddingOf(context).bottom, [
                              for (final (name, group) in groups)
                                if (sold)
                                  (
                                    FigureHead(name, priced, count: group.length, size: 20, above: 12),
                                    group.length,
                                    (i) => PlayerRow.price(
                                      group[i],
                                      results[group[i].id]!.price,
                                      about: cup.team(results[group[i].id]!.team)?.name,
                                    ),
                                  )
                                else if (cup.friendly)
                                  (
                                    FigureHead(name, priced, count: group.length, size: 20, above: 12, after: allowBookmarks ? 48 : 0),
                                    group.length,
                                    (i) => PlayerRow.price(
                                      group[i],
                                      group[i].basePrice,
                                      strip: AuctionScout(group[i], widget.room.own?.pitch, by: _finder.by),
                                      after: [if (allowBookmarks) ShortlistButton(widget.room, group[i])],
                                    ),
                                  )
                                else if (figuresFor(group.map((p) => p.kind), _finder.by) case final names)
                                  (
                                    FigureHead(
                                      name,
                                      columnsOf(names),
                                      count: group.length,
                                      size: 20,
                                      above: 12,
                                      after: allowBookmarks ? 48 : 0,
                                    ),
                                    group.length,
                                    (i) => compared(
                                      group[i],
                                      names,
                                      _finder.by,
                                      after: [if (allowBookmarks) ShortlistButton(widget.room, group[i])],
                                    ),
                                  ),
                            ]),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// How high the strip of the [FarShore] is above the sand of the players, in letters of usual size.
const _bay = 98.0;

String mostText(int most) => most == 0 ? 'nothing' : shortMoney(most);
