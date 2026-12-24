/// Gully Buzz: the news of a cup, its rivalries, what the managers say, and what they are known for. The server writes all of
/// it from what happened; here it is read, and the managers have their say.
library;

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'ground.dart';
import 'match.dart';
import 'models.dart';
import 'motion.dart';
import 'room.dart';
import 'scene.dart';
import 'theme.dart';
import 'widgets.dart';

const _longest = 280;

String _capital(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

class BuzzPage extends StatelessWidget {
  const BuzzPage(this.room, {super.key});
  final Room room;

  static const _parts = {'Newsroom': _news, 'Rivalries': _rivalries, 'Press room': _press, 'Legacy': _legacy};

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: room.news,
    builder: (_, version, _) => Fetch(
      '/v1/cups/${room.id}/buzz',
      version: version,
      around: (blank) => ScenePage.parts({for (final name in _parts.keys) name: Beach(child: blank)}, title: 'Gully Buzz'),
      (context, answer, again) {
        final view = _View(room, answer, again);
        return ScenePage.parts({
          for (final MapEntry(key: name, value: rows) in _parts.entries) name: SandList(name, rows(context, view), refresh: again),
        }, title: 'Gully Buzz');
      },
    ),
  );

  // ---------- The four pages ----------

  static List<Widget> _news(BuildContext context, _View v) {
    final stories = v.list('stories');
    return [
      if (stories.isEmpty) ...const [
        SandHead('The stage is set'),
        Text('Headlines appear as things happen in the cup.', style: sandText),
      ] else
        _Story(v, stories.first, lead: true),
      if (v.canSpeak) _Below(Go('Make a manager statement', () => _speak(context, v))),
      if (v.previews.isNotEmpty) ...[const SandHead('Next in the spotlight'), for (final p in v.previews.take(2)) _Preview(v, p)],
      if (stories.length > 1) ...[const SandHead('Latest headlines'), for (final s in stories.skip(1)) _Story(v, s)],
      if (!v.muted && v.list('computerQuotes').isNotEmpty) ...[
        const SandHead('Computer managers', aside: Text('Made up')),
        for (final q in v.list('computerQuotes').take(4)) _Quote(v, q),
      ],
      if (!v.muted && v.list('fans').isNotEmpty) ...[
        const SandHead('Fans', aside: Text('Made up')),
        for (final f in v.list('fans').take(6)) _fan(v, f),
      ],
      const _Below(Text('Headlines are written from what happened in the cup.', style: sandText)),
      const WeatherCredit(),
    ];
  }

  static Widget _fan(_View v, Json f) => SandRow(
    f['handle'],
    about: '${f['body']}\n${f['personality']}, ${count(f['reactions'], 'reaction')}',
    lead: _shirt(v, f['team'], 45),
  );

  static List<Widget> _rivalries(BuildContext context, _View v) => [
    if (v.muted) ...const [
      SandHead('Rivalries muted'),
      Text('You see no rivalries, no banter of the managers and no fans.', style: sandText),
    ] else if (v.list('rivalries').isEmpty)
      const Text('Rivalries develop when teams join and compete.', style: sandText)
    else
      for (final r in v.list('rivalries')) _Rivalry(v, r),
    _Below(Go(v.muted ? 'Unmute rivalries' : 'Mute rivalries', () => v.write('PUT', 'mute', {'muted': !v.muted}), primary: v.muted)),
  ];

  static List<Widget> _press(BuildContext context, _View v) => [
    if (v.canSpeak) ...[const SandHead('Manager mind games'), Go('Make a statement', () => _speak(context, v))],
    const SandHead('Press conference'),
    if (!v.canPost)
      const Text('Registered managers can answer questions after their matches.', style: sandText)
    else if (v.list('conferences').isEmpty)
      const Text('The press room opens after your first completed match.', style: sandText),
    for (final c in v.list('conferences')) ...[
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(c['title'], style: sandText),
      ),
      for (final q in (c['questions'] as List).cast<Json>())
        SandRow(
          q['prompt'],
          about: q['answer'] == null ? 'Not answered' : '“${q['answer']['body']}”',
          lead: Icon(q['answer'] == null ? Icons.mic_none : Icons.mic),
          onTap: q['answer'] == null && v.canPost ? () => openSheet<void>(context, _Answer(v, c, q)) : null,
        ),
    ],
  ];

  static List<Widget> _legacy(BuildContext context, _View v) {
    final Json? legacy = v.j['legacy'];
    final moments =
        (legacy?['moments'] as List?)?.cast<Json>() ??
        [
          for (final s in v.list('stories'))
            if (s['importance'] >= 70 || s['type'] == 'Manager statement') s,
        ];
    return [
      if (legacy != null) ...[SandHead(legacy['title']), Text(legacy['body'], style: sandText)],
      const SandHead('Manager reputation'),
      if (v.list('reputations').isEmpty) const Text('A manager’s reputation starts when a team joins.', style: sandText),
      for (final p in v.list('reputations'))
        SandRow(
          v.room.cup.team(p['team'])?.name ?? 'Former team',
          about:
              '${p['label']}\n${p['reason']}\n'
              '${count(p['played'], 'match', 'matches')}, ${count(p['won'], 'win')}, ${count(p['titles'], 'title')}',
          lead: _shirt(v, p['team'], 56),
        ),
      const SandHead('Season history'),
      if (moments.isEmpty) const Text('Great victories, records and titles are kept here as they happen.', style: sandText),
      for (final s in moments) _Story(v, s),
    ];
  }

  static Widget _shirt(_View v, int? id, double size) {
    final team = v.room.cup.team(id);
    return team == null ? const Disc(Icon(Icons.groups)) : Shirt(team.jersey, team.emblem, size: size);
  }

  static Future<void> _speak(BuildContext context, _View v, {int? to, Json? post, Json? quote}) =>
      openSheet<void>(context, _Statement(v, to: to, post: post, quote: quote));
}

/// What the server sent, and the ways to change it.
class _View {
  _View(this.room, this.j, this.again);
  final Room room;
  final Json j;
  final Future<void> Function() again;

  bool get muted => j['muted'];
  bool get canPost => j['canPost'];
  bool get canSpeak => canPost && !muted && room.cup.teams.length > 1;
  int? get own => room.you.team;
  List<Json> list(String key) => (j[key] as List).cast();

  /// Your own next match first.
  List<Json> get previews {
    final all = list('previews');
    bool mine(Json p) => (p['teams'] as List).contains(own);
    return [...all.where(mine), ...all.where((p) => !mine(p))];
  }

  Future<void> write(String method, String path, [Json? body]) async {
    await room.api.call(method, '/v1/cups/${room.id}/buzz/$path', body: body);
    await again();
  }
}

// ---------- Its parts ----------

class _Below extends StatelessWidget {
  const _Below(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(top: 16), child: child);
}

/// One piece of news. The [lead] is a sheet of paper with the [shirts] of those it is about, the others are rows.
class Headline extends StatelessWidget {
  const Headline(
    this.title,
    this.body, {
    super.key,
    required this.kind,
    this.at,
    this.by,
    this.shirts = const [],
    this.lead = false,
    this.onTap,
    this.buttons = const [],
  });
  final String title, body, kind;
  final String? at, by;
  final List<(String jersey, String? emblem)> shirts;
  final bool lead;
  final VoidCallback? onTap;
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) {
    final large = largeText(context);
    final name = Text(title, style: big(lead ? 27 : 19));
    final day = at == null ? null : dayText(context, DateTime.parse(at!).toLocal());
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        if (lead && shirts.isNotEmpty)
          Flex(
            direction: large ? Axis.vertical : Axis.horizontal,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: large ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              large ? name : Expanded(child: name),
              Row(mainAxisSize: MainAxisSize.min, children: [for (final (jersey, emblem) in shirts) Shirt(jersey, emblem, size: 72)]),
            ],
          )
        else
          name,
        Text(body, style: sandText.copyWith(fontSize: 15)),
        Text([kind, ?day, ?by].join(', '), style: sandText.copyWith(fontSize: 13)),
        if (buttons.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: buttons),
      ],
    );
    if (!lead) {
      return SandLine(
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: words),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Press(
        onTap: onTap,
        color: Around.of(context).menu,
        radius: 18,
        child: Padding(padding: const EdgeInsets.all(16), child: words),
      ),
    );
  }
}

class _Story extends StatelessWidget {
  const _Story(this.view, this.j, {this.lead = false});
  final _View view;
  final Json j;
  final bool lead;

  @override
  Widget build(BuildContext context) {
    final Json? post = j['post'];
    final cup = view.room.cup, fixture = cup.fixtures.where((f) => f.id == j['fixture']).firstOrNull;
    final toYou = post != null && post['target'] == view.own && post['kind'] != 'press';
    final teams = [for (final id in (j['teams'] as List).take(2)) cup.team(id)].nonNulls;
    return Headline(
      j['title'],
      post == null ? j['body'] : '“${j['body']}”',
      kind: j['type'],
      at: j['at'],
      by: post == null ? null : '${post['author']}, ${cup.team(post['team'])?.name ?? 'former team'}',
      shirts: [for (final t in teams) (t.jersey, t.emblem)],
      lead: lead,
      buttons: [
        if (fixture?.match case final match?)
          FilledButton(style: second, onPressed: () => open<void>(context, MatchPage(match)), child: const Text('Scorecard')),
        if (view.canSpeak && toYou)
          FilledButton(
            onPressed: () => BuzzPage._speak(context, view, to: post['team'], post: post),
            child: const Text('Respond'),
          ),
        if (post != null && view.j['canModerate'])
          FilledButton(
            style: second,
            onPressed: () async {
              final sure = await confirm(
                context,
                title: 'Hide this statement?',
                body: 'The statement will be hidden from the Gully Buzz feed.',
                yes: 'Hide statement',
                danger: true,
              );
              if (sure && context.mounted) await attempt(context, () => view.write('DELETE', 'posts/${post['id']}'));
            },
            child: const Text('Hide statement'),
          ),
      ],
    );
  }
}

/// Two teams facing each other, with what stands [between] them.
class _Sides extends StatelessWidget {
  const _Sides(this.view, this.teams, this.between);
  final _View view;
  final List<dynamic> teams;
  final Widget between;

  @override
  Widget build(BuildContext context) {
    Widget side(int? id) => Expanded(
      child: Column(
        spacing: 4,
        children: [
          BuzzPage._shirt(view, id, 72),
          Text(view.room.cup.team(id)?.name ?? 'Former team', textAlign: TextAlign.center, style: bold),
        ],
      ),
    );
    // Three columns leave a name no room for very large letters.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.35,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [side(teams[0]), between, side(teams[1])]),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview(this.view, this.j);
  final _View view;
  final Json j;

  @override
  Widget build(BuildContext context) => SandLine(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        _Sides(
          view,
          j['teams'],
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text('v', style: big(26)),
          ),
        ),
        Text(j['title'], style: big(19)),
        if (j['body'] != '') Text(j['body'], style: sandText.copyWith(fontSize: 15)),
        if (j['stakes'] != '') Text(j['stakes'], style: bold),
        if (j['quote'] case final Json quote?) Text('“${quote['body']}” ${quote['author']}', style: sandText),
        if (!view.muted) Heat('Rivalry', j['rivalry']),
        Text(
          [j['stage'], if (j['at'] != null) dayText(context, DateTime.parse(j['at']).toLocal())].join(', '),
          style: sandText.copyWith(fontSize: 13),
        ),
      ],
    ),
  );
}

/// How strong a rivalry is, up to 100.
class Heat extends StatelessWidget {
  const Heat(this.label, this.value, {super.key});
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      Row(
        spacing: 12,
        children: [
          Expanded(child: Text(label, style: sandText)),
          Text('$value of 100', style: sandText),
        ],
      ),
      TweenAnimationBuilder(
        tween: Tween(begin: Motion.still ? value / 100 : 0.0, end: value / 100),
        duration: Motion.long,
        curve: Curves.easeOutCubic,
        builder: (_, share, _) => LinearProgressIndicator(value: share, color: const Color(0xffc4352c), semanticsLabel: label),
      ),
    ],
  );
}

class _Rivalry extends StatelessWidget {
  const _Rivalry(this.view, this.j);
  final _View view;
  final Json j;

  @override
  Widget build(BuildContext context) {
    final events = (j['events'] as List).cast<Json>(), wins = j['wins'] as List;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          _Sides(
            view,
            j['teams'],
            Column(
              children: [
                Text('${wins[0]} – ${wins[1]}', style: big(34), semanticsLabel: 'Head-to-head wins ${wins[0]} – ${wins[1]}'),
                const ExcludeSemantics(child: Text('wins', style: sandText)),
                if (j['ties'] > 0) Text('${j['ties']} tied', style: sandText),
              ],
            ),
          ),
          Heat(j['status'], j['intensity']),
          Happened('${j['teams']}', events.reversed),
        ],
      ),
    );
  }
}

/// What made a rivalry, behind a tap.
class Happened extends StatelessWidget {
  const Happened(this.rivals, this.events, {super.key});
  final String rivals;
  final Iterable<Json> events;

  @override
  Widget build(BuildContext context) => SandMore('What happened', name: rivals, [
    for (final e in events)
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          spacing: 12,
          children: [
            Expanded(child: Text(e['label'], style: sandText)),
            Text('+${e['points']}', style: figures),
          ],
        ),
      ),
  ]);
}

class _Quote extends StatelessWidget {
  const _Quote(this.view, this.j);
  final _View view;
  final Json j;

  @override
  Widget build(BuildContext context) => SandRow(
    view.room.cup.team(j['team'])?.name ?? 'Former team',
    about: '“${j['body']}”\n${_capital(j['style'])}',
    lead: BuzzPage._shirt(view, j['team'], 45),
    more: view.canSpeak && j['target'] == view.own
        ? Padding(
            padding: const EdgeInsets.only(top: 8),
            child: FilledButton(
              onPressed: () => BuzzPage._speak(context, view, to: j['team'], quote: j),
              child: const Text('Respond'),
            ),
          )
        : null,
  );
}

// ---------- Having a say ----------

/// A challenge to another manager, or an answer to what one said.
class _Statement extends StatefulWidget {
  const _Statement(this.view, {this.to, this.post, this.quote});
  final _View view;
  final int? to;
  final Json? post, quote;

  @override
  State<_Statement> createState() => _StatementState();
}

class _StatementState extends State<_Statement> {
  late final Map<String, List<dynamic>> _drafts = (widget.view.j['drafts'] as Json).cast();
  late final _teams = widget.view.room.cup.teams.where((t) => t.id != widget.view.own).toList();
  late int _to = widget.to ?? _teams.first.id;
  late String _style = _drafts.containsKey('confident') ? 'confident' : _drafts.keys.first;
  final _text = TextEditingController(), _id = newId();
  int _next = 0;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _suggest() => setState(() {
    final all = _drafts[_style]!;
    _text.text = all[_next++ % all.length];
  });

  @override
  Widget build(BuildContext context) {
    final said = widget.post ?? widget.quote, answer = said != null;
    return Sheet(answer ? 'Respond to a statement' : 'Manager mind games', [
      if (said != null)
        Text('“${said['body']}” ${said['author'] ?? widget.view.room.cup.team(widget.to)?.name ?? ''}', style: seaText)
      else
        Pick<int>(_to, {for (final t in _teams) t.id: t.name}, (id) => setState(() => _to = id), label: 'Opponent'),
      Pick<String>(_style, {for (final s in _drafts.keys) s: _capital(s)}, (s) {
        _style = s;
        _next = 0;
        _suggest();
      }, label: 'Communication style'),
      _Words(_text, 'Your statement', () => setState(() {})),
      FilledButton(style: second, onPressed: _suggest, child: const Text('Suggest a statement')),
      Go(
        answer ? 'Publish response' : 'Publish challenge',
        _text.text.trim().isEmpty
            ? null
            : () => _publish(context, widget.view, {
                'id': _id,
                'kind': answer ? 'response' : 'challenge',
                'style': _style,
                'body': _text.text.trim(),
                'target': _to,
                'fixture': ?widget.quote?['fixture'],
                'replyTo': ?widget.post?['id'],
              }),
        inline: true,
      ),
    ]);
  }
}

/// One question after a match.
class _Answer extends StatefulWidget {
  const _Answer(this.view, this.conference, this.question);
  final _View view;
  final Json conference, question;

  @override
  State<_Answer> createState() => _AnswerState();
}

class _AnswerState extends State<_Answer> {
  final _text = TextEditingController(), _id = newId();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Sheet(widget.question['prompt'], [
    for (final String s in widget.question['suggestions'])
      Press(
        onTap: () => setState(() => _text.text = s),
        color: _text.text == s ? Shade.gold : Shade.dark2,
        radius: 10,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Text(s, style: seaText.copyWith(color: _text.text == s ? Shade.dark : Shade.cream)),
        ),
      ),
    _Words(_text, 'Or write your own response', () => setState(() {})),
    Go(
      'Publish response',
      _text.text.trim().isEmpty
          ? null
          : () => _publish(context, widget.view, {
              'id': _id,
              'kind': 'press',
              'style': 'respectful',
              'body': _text.text.trim(),
              'fixture': widget.conference['fixture'],
              'question': widget.question['key'],
            }),
      inline: true,
    ),
  ]);
}

Future<void> _publish(BuildContext context, _View view, Json post) async {
  final page = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
  await view.write('POST', 'posts', post);
  if (!context.mounted) return;
  page.pop();
  messenger.showSnackBar(const SnackBar(content: Text('Statement published')));
}

class _Words extends StatelessWidget {
  const _Words(this.text, this.label, this.changed);
  final TextEditingController text;
  final String label;
  final VoidCallback changed;

  @override
  Widget build(BuildContext context) => TextField(
    controller: text,
    minLines: 3,
    maxLines: 6,
    maxLength: _longest,
    textCapitalization: TextCapitalization.sentences,
    onChanged: (_) => changed(),
    decoration: InputDecoration(labelText: label, hintText: 'Keep it about the cricket.', alignLabelWithHint: true),
  );
}
