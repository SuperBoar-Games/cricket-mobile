/// How to play, and reporting a bug.
library;

import 'dart:typed_data';
import 'dart:ui' show ImageByteFormat, instantiateImageCodec;

import 'package:material_ui/material_ui.dart';

import 'frame.dart';
import 'gullyverse.dart';
import 'legacy.dart';
import 'motion.dart';
import 'scene.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

const _guide = [
  (
    'Ways to play',
    [
      ('Glory', 'Your franchise climbs the divisions against other managers, with players who stay from season to season.'),
      (
        'Immortal',
        'Your franchise takes the crown of one region after the other from its legendary franchise. The Gullyverse page explains both.',
      ),
      (
        'Friendly',
        'A Gully Cup is one auction and one cup, with friends, other managers or computer teams. The next cup begins with a new squad.',
      ),
    ],
  ),
  (
    'A Gully Cup from start to end',
    [
      ('Register', 'Choose a name, a home ground, a pitch and a jersey. Computer teams can fill the free places.'),
      ('Auction', 'Every team has ₹100 crore. Players come up one after the other, and the highest bid gets them.'),
      (
        'Trading',
        'Exchange players with other managers. Each player keeps the auction price, which moves to the new team. Computer teams do not '
            'trade. It closes early once every manager has finished.',
      ),
      ('Signing off', 'Sign your squad with a slogan that no other team has. The first match can start once every manager has signed.'),
      (
        'League',
        'Everyone plays everyone once. A win is worth 2 points, and a match lost to rain 1 for each side. Net run rate (NRR) separates '
            'teams level on points.',
      ),
      ('Playoffs', 'The best four play on. First and second meet for a place in the final, and the loser gets a second chance.'),
    ],
  ),
  (
    'Before a match',
    [
      ('Read the pitch', 'Green helps fast bowlers, crumbling helps spin, flat helps batters, and sporting is fair to both.'),
      (
        'Pick a legal eleven',
        'At most four overseas players, a keeper, and five others who can bowl. A sixth bowler covers for an injury or a bad day.',
      ),
      (
        'Set the order',
        'Open with somebody who can face the new ball. Keep a good player of spin for the middle and a hitter for the end.',
      ),
      (
        'Plan the overs',
        'Twenty overs, at most four for each bowler, never two in a row. Keep two good finishers for the last four overs.',
      ),
    ],
  ),
  (
    'During a match',
    [
      ('Goal', 'Score more runs than the other side. Each side bats once, for 20 overs or until 10 wickets fall.'),
      ('Wickets', 'Play stops for 10 seconds. The batting side chooses who comes in, or else the next in the order does.'),
      ('Time-outs', 'One for each side in an innings: overs 6 to 9 when batting, 13 to 16 when bowling. It is the time to change tactics.'),
      (
        'Impact Player',
        'Name four reserves. One of them can replace a player once in the match, between overs, at a wicket or in a break.',
      ),
      ('Innings break', 'Two minutes to change your tactics, batting order or bowling plan. It ends early when both are ready.'),
      ('Rain', 'A long stop means fewer overs and a new target. With fewer than 5 overs for a side there is no result.'),
    ],
  ),
];

class GuidePage extends StatelessWidget {
  const GuidePage({super.key});

  static const _pictures = <String, Widget>{
    'Glory': Icon(Icons.flag),
    'Immortal': Image(image: AssetImage(Crown.gold), width: 24, excludeFromSemantics: true),
    'Friendly': Icon(Icons.groups),
    'Register': Icon(Icons.how_to_reg),
    'Auction': Art('auction'),
    'Trading': Icon(Icons.swap_horiz),
    'Signing off': Icon(Icons.draw),
    'League': Icon(Icons.format_list_numbered),
    'Playoffs': Icon(Icons.emoji_events),
    'Read the pitch': Icon(Icons.grass),
    'Pick a legal eleven': Art('squads'),
    'Set the order': Art('Batter'),
    'Plan the overs': Art('pace'),
    'Goal': Art('All-rounder'),
    'Wickets': Art('Keeper'),
    'Time-outs': Icon(Icons.timer),
    'Impact Player': Icon(Icons.person_add),
    'Innings break': Icon(Icons.pause),
    'Rain': Icon(Icons.water_drop),
  };

  @override
  Widget build(BuildContext context) => ScenePage(
    title: 'How to play',
    body: SandList('guide', [
      for (final (title, rows) in _guide) ...[
        SandHead(title),
        for (final (name, text) in rows)
          CustomPaint(
            painter: name == rows.last.$1 ? null : const Onward(),
            child: SandMore(
              name,
              [
                Padding(
                  padding: const EdgeInsets.only(left: 52),
                  child: Text(text, style: sandText.copyWith(fontSize: 15)),
                ),
                if (name == 'Read the pitch')
                  const Padding(
                    padding: EdgeInsets.only(left: 52, top: 10),
                    child: Tiles([
                      (_Pitch('green'), 'Green'),
                      (_Pitch('dry'), 'Crumbling'),
                      (_Pitch('flat'), 'Flat'),
                      (_Pitch('sporting'), 'Sporting'),
                    ]),
                  ),
              ],
              lead: Disc(_pictures[name]!),
              last: true,
            ),
          ),
      ],
    ]),
  );
}

class _Pitch extends StatelessWidget {
  const _Pitch(this.pitch);
  final String pitch;

  @override
  Widget build(BuildContext context) => CustomPaint(size: const Size.square(30), painter: PitchMark(pitch));
}

class BugPage extends StatefulWidget {
  const BugPage({super.key});

  @override
  State<BugPage> createState() => _BugPageState();
}

class _BugPageState extends State<BugPage> {
  final _text = TextEditingController();
  Uint8List? _picture;
  ({String app, String phone}) _from = (app: 'Unknown', phone: 'Unknown');

  /// The report that is there already when only its picture did not get through.
  int? _sent;

  /// The number of the report that was sent on this visit.
  int? _done;
  int _visit = -1;

  static const _most = 2 * 1024 * 1024;

  @override
  void initState() {
    super.initState();
    context.session.about().then((about) {
      if (about != null && mounted) setState(() => _from = about);
    }).ignore();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visit = Visit.of(context);
    if (visit != _visit) _done = null;
    _visit = visit;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _choose() async {
    final chosen = await context.session.pickPicture();
    if (chosen == null) return;
    try {
      final small = await _shrunk(chosen);
      if (mounted) setState(() => _picture = small);
    } on Exception {
      if (mounted) say(context, 'This picture cannot be read. Choose another one.');
    }
  }

  /// Drawn anew at the size of a small phone: the server takes 2 MB, and nothing else the file says goes along.
  static Future<Uint8List> _shrunk(Uint8List picture) async {
    for (var width = 720; ; width = width * 2 ~/ 3) {
      final codec = await instantiateImageCodec(picture, targetWidth: width, allowUpscaling: false);
      final image = (await codec.getNextFrame()).image;
      final png = (await image.toByteData(format: ImageByteFormat.png))!.buffer.asUint8List();
      image.dispose();
      codec.dispose();
      if (png.length <= _most) return png;
    }
  }

  Future<void> _send() async {
    final api = context.session.api, picture = _picture;
    _sent ??= (await api.call(
      'POST',
      '/v1/bug-reports',
      body: {'text': _text.text.trim(), 'screen': _page, 'appVersion': '${_from.app}, ${_from.phone}'},
    ))['id'];
    if (picture != null) await api.sendPicture('/v1/bug-reports/$_sent/screenshot', picture);
    _done = _sent;
    _sent = null;
    _text.clear();
    if (mounted) setState(() => _picture = null);
  }

  String get _page => Frame.of(context)?.came.name ?? '';

  @override
  Widget build(BuildContext context) {
    final page = Coast(
      'bug',
      refresh: null,
      scene: bay(130, const Guard(down: true)),
      sand: [
        const SizedBox(height: 8),
        if (_done case final number?)
          SandCard([
            SandTitle('Thank you', about: 'Your report was sent as number $number.'),
            const SizedBox(height: 12),
            Give(FilledButton(onPressed: _leave, child: const Text('Done'))),
            const SizedBox(height: 12),
            Give(
              FilledButton(
                style: secondOnSand,
                onPressed: () => setState(() => _done = null),
                child: const Text('Report another bug', textAlign: TextAlign.center),
              ),
            ),
            const SizedBox(height: 6),
          ])
        else ...[
          SandCard([
            const SandTitle('What went wrong?'),
            const SizedBox(height: 4),
            TextField(
              controller: _text,
              minLines: 5,
              maxLines: 12,
              maxLength: 6000,
              buildCounter: (_, {required currentLength, required isFocused, maxLength}) =>
                  currentLength < 5000 ? null : Text('$currentLength of $maxLength', style: sandText),
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'What you did, what you saw, and what you expected instead',
                helperText: 'An email address in it is taken out.',
                helperStyle: sandText,
                helperMaxLines: 3,
              ),
            ),
            const SizedBox(height: 14),
            _picture == null
                ? Give(
                    FilledButton(
                      style: secondOnSand,
                      onPressed: _choose,
                      child: const Text('Add a screenshot', textAlign: TextAlign.center),
                    ),
                  )
                : Give(
                    FilledButton(
                      style: secondOnSand,
                      onPressed: () => setState(() => _picture = null),
                      child: const Text('Take the screenshot out', textAlign: TextAlign.center),
                    ),
                  ),
            const SizedBox(height: 6),
          ]),
          const SizedBox(height: 14),
          ListenableBuilder(
            listenable: _text,
            builder: (context, _) {
              final text = _text.text.trim();
              return SandCard([
                const SandTitle('What is sent'),
                const _Fact('Goes to', 'The makers of the game, on GitHub'),
                _Fact('Account', context.session.user?.name ?? ''),
                _Fact('Page', _page.isEmpty ? 'None before this one' : _page),
                _Fact('App', _from.app),
                _Fact('Phone', _from.phone),
                const _Fact('Time', 'When you send it'),
                _Fact('Your text', text.isEmpty ? 'Nothing yet' : text),
                _Fact('Picture', 'None', picture: _picture),
                const _NeverSent(),
              ]);
            },
          ),
        ],
      ],
    );
    return ScenePage(
      title: 'Report a bug',
      body: _done != null
          ? page
          : Footed(
              foot: ListenableBuilder(
                listenable: _text,
                builder: (_, _) => Go('Send the report', _text.text.trim().isEmpty ? null : _send, inline: true),
              ),
              child: page,
            ),
    );
  }

  void _leave() {
    final frame = Frame.of(context);
    frame == null ? setState(() => _done = null) : frame.go(frame.came.place);
  }
}

/// A name and its value, or the [picture] in small.
class _Fact extends StatelessWidget {
  const _Fact(this.name, this.value, {this.picture});
  final String name, value;
  final Uint8List? picture;

  @override
  Widget build(BuildContext context) {
    final label = Text(name, style: sandText);
    final Widget what = picture == null
        ? Text(value, style: sandText.copyWith(color: Shade.dark, fontSize: 15))
        : Align(
            alignment: Alignment.centerLeft,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(picture!, height: 120, semanticLabel: 'Your screenshot'),
            ),
          );
    return SandLine(
      last: name == 'Picture',
      child: largeText(context)
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [label, what])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 92, child: label),
                Expanded(child: what),
              ],
            ),
    );
  }
}

class _NeverSent extends StatelessWidget {
  const _NeverSent();

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 8, bottom: 6),
    padding: const EdgeInsets.all(12),
    decoration: const BoxDecoration(color: Shade.sand, borderRadius: BorderRadius.all(Radius.circular(12))),
    child: Row(
      spacing: 12,
      children: [
        const Disc(Icon(Icons.lock_outline)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Never sent', style: bold.copyWith(fontSize: 16)),
              const Text('Chat, email address, codes', style: sandText),
            ],
          ),
        ),
      ],
    ),
  );
}
