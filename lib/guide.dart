/// How to play, and reporting a bug.
library;

import 'dart:typed_data';
import 'dart:ui' show ImageByteFormat, instantiateImageCodec;

import 'package:material_ui/material_ui.dart';

import 'api.dart' show Refused;
import 'cups.dart';
import 'frame.dart';
import 'gullyverse.dart';
import 'map.dart' show Island, Tap, Units;
import 'motion.dart';
import 'scene.dart';
import 'sea_chart.dart';
import 'session.dart';
import 'theme.dart';
import 'trail.dart';
import 'widgets.dart';
import 'world.dart' show FriendlyIsland, sampleTeams;

/// Each rule has its sentences, one text below the other. The same rules as in the web's How to play.
const _guide = <(String, List<(String, List<String>)>)>[
  (
    'A Gully Cup from start to end',
    [
      (
        'Register',
        [
          'Choose a name, a home ground, a pitch and a jersey. Computer teams can fill the free places.',
          'Say when you are ready. The auction needs that of everybody.',
        ],
      ),
      (
        'Auction',
        [
          'Every team has ₹100 crore. Players come up one after the other, and the highest bid gets them.',
          'Each bid restarts the clock. When all others pass, the player is sold sooner. After the last set teams name players who are '
              'still free.',
        ],
      ),
      (
        'Trading',
        [
          'Exchange players with other managers. Each player keeps the auction price, which moves to the new team. Computer teams do not '
              'trade. It closes early once every manager has finished.',
          'Offers are private, completed trades are not.',
        ],
      ),
      (
        'Signing off',
        [
          'Sign your squad with a slogan that no other team has. The first match can start once every manager has signed.',
          'From then on the squads are fixed.',
        ],
      ),
      (
        'League',
        [
          'Everyone plays everyone, once or twice as the cup says. A win is worth 2 points, and a match lost to rain 1 for each side. '
              'Net run rate (NRR) separates teams level on points.',
          'The organiser sets the days. Ask your opponent to move a match, or play it early. Save your team ahead: a late match can be '
              'played without you.',
        ],
      ),
      (
        'Playoffs',
        [
          'The best four play on. First and second meet for a place in the final, and the loser gets a second chance.',
          'Third and fourth meet, and the winner plays that loser for the other place. A playoff lost to rain is played again a day later. '
              'If it rains again, the team that finished higher goes on.',
        ],
      ),
    ],
  ),
  (
    'Before a match',
    [
      ('Read the pitch', ['Green helps fast bowlers, crumbling helps spin, flat helps batters, and sporting is fair to both.']),
      (
        'Pick a legal eleven',
        ['At most four overseas players, a keeper, and five others who can bowl. A sixth bowler covers for an injury or a bad day.'],
      ),
      (
        'Set the order',
        ['Open with somebody who can face the new ball. Keep a good player of spin for the middle and a hitter for the end.'],
      ),
      (
        'Plan the overs',
        ['Twenty overs, at most four for each bowler, never two in a row. Keep two good finishers for the last four overs.'],
      ),
      ('Set your tactics', ['How hard to bat and where your fielders stand, for the powerplay, the middle and the last overs.']),
      (
        'Toss',
        [
          'The winner has one minute to choose, or else the choice saved with their team counts. Against the computer you choose who bats '
              'first.',
          'After the toss both have a minute to change their eleven and Impact Player. Your opponent sees yours only when the match starts.',
        ],
      ),
    ],
  ),
  (
    'During a match',
    [
      (
        'Goal',
        [
          'Score more runs than the other side. Each side bats once, for 20 overs or until 10 wickets fall.',
          'An over takes about 40 seconds. When you leave a match against a person, it goes on with your tactics. Against the computer it '
              'waits for you.',
        ],
      ),
      ('Wickets', ['Play stops for 10 seconds. The batting side chooses who comes in, or else the next in the order does.']),
      (
        'Time-outs',
        [
          'One for each side in an innings: overs 6 to 9 when batting, 13 to 16 when bowling. It is the time to change tactics.',
          'It takes up to 30 seconds. Press Ready to resume in time, or your changes are lost. One that nobody calls starts by itself after '
              'over 9 or 16. Yours clears the pressure on your batters, or unsettles theirs when you bowl.',
        ],
      ),
      (
        'Impact Player',
        [
          'Name four reserves. One of them can replace a player once in the match, between overs, at a wicket or in a break.',
          'The replaced player does not come back, and it cannot be a batter at the crease. With four overseas players in your eleven the '
              'new one must be Indian.',
        ],
      ),
      (
        'Innings break',
        [
          'Two minutes to change your tactics, batting order or bowling plan. It ends early when both are ready.',
          'Only the Impact Player can change the eleven.',
        ],
      ),
      (
        'Rain',
        [
          'A long stop means fewer overs and a new target. With fewer than 5 overs for a side there is no result.',
          'Both sides can change their tactics before play goes on. A shortened innings has one time-out for both, halfway through.',
        ],
      ),
    ],
  ),
  (
    'Advice',
    [
      (
        'Before the toss',
        [
          'Look at the strip and the forecast. With heavy dew the ball is hard to grip later, so bowl first. A dry strip turns more '
              'later, so bat first.',
          'Choose a captain with leadership and composure. Both help under pressure and with reviews.',
          'Where two players are close, take the fresher one. Tired players lose some of their skill and are injured more often.',
        ],
      ),
      (
        'Powerplay, overs 1 to 6',
        [
          'Batting: only two fielders may stand far out. Start with Balanced while the ball moves, and use Attack when a strong opener '
              'suits the bowler.',
          'Bowling: swing and seam work on a green strip. Attack goes for wickets, and Hard length finds edges for fewer runs.',
        ],
      ),
      (
        'Middle, overs 7 to 15',
        [
          'Batting: Rotate keeps the runs coming after a wicket. Send in your better player of spin against a spinner.',
          'Bowling: five fielders may stand far out. Choke builds pressure, and Pace-off suits a slow pitch.',
        ],
      ),
      (
        'Last overs, 16 to 20',
        [
          'Batting: compare the runs you need with the balls and wickets left. Attack goes for boundaries, and All out takes the most risk.',
          'Bowling: Wide line keeps runs down, Attack tries yorkers, and Short ball gives runs for a chance of wickets.',
        ],
      ),
      (
        'In a chase',
        [
          '36 runs from 24 balls are 9 an over. Six balls without a run make it 12 an over.',
          'At the innings break a batter who is out can make way for a bowler, or a bowler who has finished for a batter.',
        ],
      ),
    ],
  ),
];

class GuidePage extends StatefulWidget {
  const GuidePage({super.key});

  @override
  State<GuidePage> createState() => _GuidePageState();
}

class _GuidePageState extends State<GuidePage> {
  final _folds = <String, ExpansibleController>{};
  ExpansibleController? _expanded;

  @override
  void dispose() {
    for (final fold in _folds.values) {
      fold.dispose();
    }
    super.dispose();
  }

  void _opened(String name, bool expanded) {
    final fold = _folds[name]!;
    if (expanded) {
      final previous = _expanded;
      _expanded = fold;
      if (previous != null && previous != fold) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _expanded != previous) previous.collapse();
        });
      }
    } else if (_expanded == fold) {
      _expanded = null;
    }
  }

  static const _pictures = <String, Widget>{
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
    'Set your tactics': Icon(Icons.tune),
    'Toss': Icon(Icons.toll),
    'Goal': Art('All-rounder'),
    'Wickets': Art('Keeper'),
    'Time-outs': Icon(Icons.timer),
    'Impact Player': Icon(Icons.person_add),
    'Innings break': Icon(Icons.pause),
    'Rain': Icon(Icons.water_drop),
    'Before the toss': Icon(Icons.visibility),
    'Powerplay, overs 1 to 6': Icon(Icons.bolt),
    'Middle, overs 7 to 15': Icon(Icons.sync_alt),
    'Last overs, 16 to 20': Icon(Icons.local_fire_department),
    'In a chase': Icon(Icons.calculate),
  };

  @override
  Widget build(BuildContext context) {
    final parts = [
      for (final (title, rows) in _guide)
        SandPart(title, [
          for (final (name, texts) in rows)
            ClipRect(
              child: SandMore(
                name,
                [
                  for (final (i, text) in texts.indexed)
                    Padding(
                      padding: EdgeInsets.only(left: 52, top: i == 0 ? 0 : 8),
                      child: Text(text, style: sandText.copyWith(fontSize: 15)),
                    ),
                  if (name == 'Read the pitch')
                    const Padding(
                      padding: EdgeInsets.only(left: 52, top: 10),
                      child: Column(
                        spacing: 8,
                        children: [
                          Tiles([(_Pitch('green'), 'Green'), (_Pitch('dry'), 'Crumbling')]),
                          Tiles([(_Pitch('flat'), 'Flat'), (_Pitch('sporting'), 'Sporting')]),
                        ],
                      ),
                    ),
                ],
                lead: CustomPaint(
                  painter: _Way(up: name != rows.first.$1, down: name != rows.last.$1),
                  child: Disc(_pictures[name]!),
                ),
                last: true,
                controller: _folds.putIfAbsent(name, ExpansibleController.new),
                onExpansionChanged: (expanded) => _opened(name, expanded),
              ),
            ),
        ]),
    ];
    return ScenePage(
      title: 'How to play',
      body: Coast('guide', refresh: null, afloat: true, scene: (_, _) => const _Lands(), sand: [parts.first], rest: parts.sublist(1)),
    );
  }
}

/// The three ways to play as their parts of the map, each of which leads there.
class _Lands extends StatelessWidget {
  const _Lands();

  static const _wide = 96.0, _high = 60.0;

  @override
  Widget build(BuildContext context) {
    final frame = Frame.of(context);
    void verse(int part) => frame == null ? open<void>(context, GullyversePage(part: part)).ignore() : frame.verse(part);
    final lands = [
      (
        'Glory',
        'Climb the divisions with a franchise whose players stay from season to season.',
        const CustomPaint(size: Size(_high * 390 / 264, _high), painter: _Peak()) as Widget,
        () => verse(0),
      ),
      (
        'Immortal',
        'Take the crown of one region after the other from its legendary franchise.',
        SizedBox(
          width: _wide,
          height: _high,
          child: Stack(
            children: [
              Positioned(left: 0, bottom: 0, child: Island.picture('rudrakot', 0.4)),
              Positioned(right: 0, top: 0, child: Island.picture('mayavan', 0.46)),
            ],
          ),
        ),
        () => verse(1),
      ),
      (
        'Friendly',
        'One auction and one cup, with friends or computer teams. Every cup begins with a new squad.',
        const Units(0.48, child: FriendlyIsland(sampleTeams)),
        () => frame == null ? open<void>(context, const FriendlyPage()).ignore() : frame.go(Place.friendly),
      ),
    ];
    final large = largeText(context);
    Widget land(String name, String text, Widget picture) {
      final title = Text(name, style: big(21, color: Shade.cream, height: 1.15));
      final words = Text(text, style: seaText.copyWith(fontSize: 15, height: 1.35));
      final row = Row(
        spacing: 14,
        children: [
          RepaintBoundary(
            child: SizedBox(
              width: _wide,
              child: Center(child: picture),
            ),
          ),
          Expanded(
            child: large ? title : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [title, words]),
          ),
          const Icon(Icons.chevron_right, color: Shade.cream),
        ],
      );
      return large ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [row, words]) : row;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 26),
      child: Column(
        spacing: 12,
        children: [for (final (name, text, picture, go) in lands) Tap(label: '$name. $text', onTap: go, child: land(name, text, picture))],
      ),
    );
  }
}

/// The mountain of Glory with the sun beside it, in a box of 390 by 264.
class _Peak extends CustomPainter {
  const _Peak();

  static final _rock = Path()
    ..addPolygon(const [
      Offset(20, 252),
      Offset(96, 148),
      Offset(128, 168),
      Offset(206, 8),
      Offset(262, 92),
      Offset(286, 76),
      Offset(384, 250), //
    ], true);
  static final _shade = Path()
    ..addPolygon(const [
      Offset(206, 8),
      Offset(262, 92),
      Offset(286, 76),
      Offset(384, 250),
      Offset(236, 252),
      Offset(214, 166),
      Offset(232, 116), //
    ], true);
  static final _snow = Path()
    ..addPolygon(const [
      Offset(206, 8),
      Offset(238, 56),
      Offset(222, 66),
      Offset(212, 52),
      Offset(200, 68),
      Offset(188, 50),
      Offset(184, 53), //
    ], true);

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..scale(size.width / 390)
    ..drawCircle(const Offset(330, 70), 44, Paint()..color = Shade.sun)
    ..drawPath(_rock, Paint()..color = const Color(0xff7a3a55))
    ..drawPath(_shade, Paint()..color = const Color(0xff54284a))
    ..drawPath(_snow, Paint()..color = const Color(0xfffff4e0));

  @override
  bool shouldRepaint(_Peak old) => false;
}

/// The dotted way from sign to sign. Only the sign knows where it stands beside a title of two lines, so the way goes on
/// from there, and the row cuts it off.
class _Way extends CustomPainter {
  const _Way({required this.up, required this.down});
  final bool up, down;

  /// Longer than any row, also with the largest text.
  static const _far = 2800.0;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.center(Offset.zero), dot = Paint()..color = Shade.onSand;
    for (var y = up ? -_far : 0.0; y <= (down ? _far : 0); y += 7) {
      canvas.drawCircle(middle.translate(0, y), 1.4, dot);
    }
  }

  @override
  bool shouldRepaint(_Way old) => old.up != up || old.down != down;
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
  final _title = TextEditingController(), _text = TextEditingController();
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
    _title.dispose();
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
      body: {
        'title': _title.text.trim(),
        'text': _text.text.trim(),
        'screen': _page,
        'appVersion': '${_from.app}, ${_from.phone}',
        'picture': picture != null,
        'trail': _before,
      },
    ))['id'];
    if (picture != null) {
      try {
        await api.sendPicture('/v1/bug-reports/$_sent/screenshot', picture);
      } on Exception {
        throw Refused(0, 'no_screenshot', 'Your report was sent, but the screenshot could not be uploaded.');
      }
    }
    _done = _sent;
    _sent = null;
    _title.clear();
    _text.clear();
    if (mounted) setState(() => _picture = null);
  }

  String get _before {
    final box = MediaQuery.sizeOf(context);
    return 'Window:  ${box.width.round()} x ${box.height.round()}, ${MediaQuery.devicePixelRatioOf(context)} pixels to a point\n\n$trail';
  }

  String get _page => Frame.of(context)?.came.name ?? '';

  @override
  Widget build(BuildContext context) {
    final page = Coast(
      'bug',
      refresh: null,
      scene: bay(130, const Guard(down: true)),
      sand: [
        if (_done case final number?)
          Nothing(
            'Thank you',
            'Your report was sent as number $number.',
            trophy: true,
            button: 'Done',
            go: _leave,
            second: ('Report another bug', () => setState(() => _done = null)),
          )
        else ...[
          SandPart('What went wrong?', [
            const SizedBox(height: 6),
            TextField(
              controller: _title,
              maxLength: 80,
              buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Title',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                hintText: 'Title, in a few words',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _text,
              minLines: 5,
              maxLines: 12,
              maxLength: 6000,
              buildCounter: (_, {required currentLength, required isFocused, maxLength}) =>
                  currentLength < 5000 ? null : Text('$currentLength of $maxLength', style: sandText),
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'What went wrong?',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                hintText: 'What you did, what you saw, and what you expected instead',
                helperText: 'Email addresses are removed from your report.',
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
                      child: const Text('Remove screenshot', textAlign: TextAlign.center),
                    ),
                  ),
            const SizedBox(height: 6),
          ]),
          ListenableBuilder(
            listenable: Listenable.merge([_title, _text]),
            builder: (context, _) {
              final title = _title.text.trim(), text = _text.text.trim();
              return SandPart('What is sent', [
                const _Fact('Goes to', 'The makers of the game, on GitHub'),
                _Fact('Account', context.session.user?.name ?? ''),
                _Fact('Page', _page.isEmpty ? 'None before this one' : _page),
                _Fact('App', _from.app),
                _Fact('Phone', _from.phone),
                const _Fact('Time', 'When you send it'),
                _Fact('Title', title.isEmpty ? 'The first line of your text' : title),
                _Fact('Your text', text.isEmpty ? 'Nothing yet' : text),
                _Fact('Recent activity', _before),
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
