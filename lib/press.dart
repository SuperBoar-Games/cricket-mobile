/// The forms of Gully Buzz: a statement to another manager, and the answer to a question of the press. What is typed stays
/// when a form is closed, until it is published.
library;

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'buzz.dart';
import 'models.dart';
import 'motion.dart';
import 'scene.dart';
import 'speech.dart';
import 'theme.dart';
import 'widgets.dart';

const _longest = 280;

/// The questions that belong to a campaign and not to a match.
bool ofCampaign(Json question) => const {'arrival', 'squad', 'matchday'}.contains(question['key']);

/// The tones of an answer to one of them.
const _tones = {
  'confident': 'Fearless',
  'aggressive': 'Defiant',
  'respectful': 'Respectful',
  'sarcastic': 'Sarcastic',
  'cold': 'Strategic',
  'underdog': 'Humble',
};

String _capital(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// A statement to the team [to], as an answer to its [post] or [quote] where there is one.
void speak(BuildContext context, BuzzView v, {int? to, Json? post, Json? quote}) =>
    openSheet<void>(context, _Statement(v, to: to, post: post, quote: quote)).ignore();

void answer(BuildContext context, BuzzView v, Json conference, Json question) =>
    openSheet<void>(context, _Answer(v, conference, question)).ignore();

/// One of a few teams by their jerseys, with the name of the chosen one below.
class ShirtChoice extends StatelessWidget {
  const ShirtChoice(this.teams, this.chosen, this.choose, {super.key});
  final List<Team> teams;
  final int chosen;
  final void Function(int team) choose;

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        SingleChildScrollView(
          key: const PageStorageKey('shirts'),
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 6,
            children: [
              for (final t in teams)
                Semantics(
                  selected: t.id == chosen,
                  child: Press(
                    onTap: () => choose(t.id),
                    color: t.id == chosen ? colours.primary : Around.of(context).menu,
                    radius: 12,
                    label: t.name,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                      child: Shirt(t.jersey, t.emblem, size: 44),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Text(teams.where((t) => t.id == chosen).firstOrNull?.name ?? '', style: big(20, color: colours.onSurface)),
      ],
    );
  }
}

/// A challenge to another manager, or an answer to what one said.
class _Statement extends StatefulWidget {
  const _Statement(this.view, {this.to, this.post, this.quote});
  final BuzzView view;
  final int? to;
  final Json? post, quote;

  @override
  State<_Statement> createState() => _StatementState();
}

class _StatementState extends State<_Statement> {
  late final _v = widget.view;
  late final _said = widget.post ?? widget.quote;
  late final _draft = 'draft ${_said?['id']}';
  late final Map<String, List<dynamic>> _drafts = (_v.j['drafts'] as Json).cast();
  late final _teams = [..._v.cup.teams.where((t) => t.id != _v.own && !t.removed)];
  late int _to = widget.to ?? _teams.first.id;
  late String _style = _drafts.containsKey('confident') ? 'confident' : _drafts.keys.first;
  late final _text = TextEditingController(text: _v.kept(_draft, ''));
  final _id = newId();
  int _next = 0;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _suggest() {
    final all = _drafts[_style]!;
    _text.text = all[_next++ % all.length];
    _typed();
  }

  void _typed() {
    _v.keep(_draft, _text.text);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final said = _said, author = said?['author'] as String?;
    return Sheet(said == null ? 'Make a statement' : 'Respond to a statement', [
      if (said != null)
        Speech(said['body'], name: _v.nameOf(widget.to), about: author, shirt: _v.shirtOf(widget.to), dark: true)
      else
        Named('To', ShirtChoice(_teams, _to, (id) => setState(() => _to = id))),
      Pick<String>(_style, {for (final s in _drafts.keys) s: _capital(s)}, (s) {
        final own = _text.text.isNotEmpty && !_drafts[_style]!.contains(_text.text);
        setState(() => _style = s);
        _next = 0;
        if (!own) _suggest();
      }, label: 'Tone'),
      _Words(_text, 'Your statement', _typed),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton(style: Around.of(context).second, onPressed: _suggest, child: const Text('Suggest a statement')),
      ),
      Go(
        'Publish',
        _text.text.trim().isEmpty
            ? null
            : () => _publish(context, _v, _draft, {
                'id': _id,
                'kind': said == null ? 'challenge' : 'response',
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

/// One question of the press.
class _Answer extends StatefulWidget {
  const _Answer(this.view, this.conference, this.question);
  final BuzzView view;
  final Json conference, question;

  @override
  State<_Answer> createState() => _AnswerState();
}

class _AnswerState extends State<_Answer> {
  late final _draft = 'answer ${widget.conference['fixture']} ${widget.question['key']}';
  late final _text = TextEditingController(text: widget.view.kept(_draft, ''));
  final _id = newId();
  String _tone = 'respectful';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _typed() {
    widget.view.keep(_draft, _text.text);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => Sheet(widget.question['prompt'], [
    for (final String s in widget.question['suggestions'])
      Press(
        onTap: () {
          _text.text = s;
          _typed();
        },
        color: _text.text == s ? Shade.gold : Shade.dark2,
        radius: 12,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Text(s, style: TextStyle(fontSize: 16, height: 1.35, color: _text.text == s ? Shade.dark : Shade.cream)),
        ),
      ),
    if (ofCampaign(widget.question)) Pick<String>(_tone, _tones, (t) => setState(() => _tone = t), label: 'Response style'),
    _Words(_text, 'Or in your own words', _typed),
    Go(
      'Publish answer',
      _text.text.trim().isEmpty
          ? null
          : () => _publish(context, widget.view, _draft, {
              'id': _id,
              'kind': 'press',
              'style': _tone,
              'body': _text.text.trim(),
              'fixture': ?widget.conference['fixture'],
              'question': widget.question['key'],
            }),
      inline: true,
    ),
  ]);
}

Future<void> _publish(BuildContext context, BuzzView v, String draft, Json post) async {
  final page = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
  await v.write('POST', 'posts', post);
  v.keep(draft, null);
  if (!context.mounted) return;
  page.pop();
  tell(messenger, 'Statement published');
}

class _Words extends StatelessWidget {
  const _Words(this.text, this.label, this.changed);
  final TextEditingController text;
  final String label;
  final VoidCallback changed;

  @override
  Widget build(BuildContext context) => Named(
    label,
    TextField(
      controller: text,
      minLines: 3,
      maxLines: 6,
      maxLength: _longest,
      textCapitalization: TextCapitalization.sentences,
      onChanged: (_) => changed(),
      buildCounter: (_, {required currentLength, required isFocused, maxLength}) => Text('$currentLength of $maxLength', style: seaText),
      decoration: const InputDecoration(hintText: 'Keep it about the cricket.'),
    ),
  );
}
