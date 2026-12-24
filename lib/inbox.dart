/// The messages of the game to this person, newest first.
library;

import 'package:material_ui/material_ui.dart';

import 'cup.dart';
import 'match.dart';
import 'models.dart';
import 'scene.dart';
import 'session.dart';
import 'stumps.dart';
import 'theme.dart';
import 'widgets.dart';

/// The way to the inbox, with the live count of what is unread.
class InboxButton extends StatelessWidget {
  const InboxButton({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: context.session.link.unread,
    builder: (context, unread, _) => IconButton.filled(
      style: IconButton.styleFrom(backgroundColor: Shade.dark, fixedSize: const Size.square(48)),
      tooltip: unread == 0 ? 'Inbox' : 'Inbox, $unread unread',
      icon: Badge(
        isLabelVisible: unread > 0,
        backgroundColor: Tone.dangerFill,
        textColor: Tone.onNight,
        label: Text(unread > 99 ? '99+' : '$unread'),
        child: const CustomPaint(size: Size.square(26), painter: Bell()),
      ),
      onPressed: () => open<void>(context, const InboxPage()),
    ),
  );
}

class InboxPage extends StatefulWidget {
  const InboxPage({super.key});

  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  late final Session _session = context.session;
  var _messages = <Message>[];
  bool _loaded = false, _more = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _session.link.unread.addListener(_fresh);
    _load();
  }

  @override
  void dispose() {
    _session.link.unread.removeListener(_fresh);
    super.dispose();
  }

  // A new message counts one more; reading them here counts down to none.
  void _fresh() => _session.link.unread.value > 0 ? _load() : null;

  Future<void> _load({bool older = false}) async {
    try {
      await _ask(older: older);
    } on Exception catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _ask({bool older = false}) async {
    final Json answer = await _session.api.call('GET', '/v1/inbox${older ? '?before=${_messages.last.id}' : ''}');
    if (!mounted) return;
    final got = [for (final m in answer['messages'] as List) Message(m)];
    setState(() {
      _messages = older ? [..._messages, ...got] : got;
      _more = answer['more'];
      _loaded = true;
      _error = null;
    });
    if (answer['unread'] > 0) {
      await _session.api.call('PUT', '/v1/inbox/read', body: {});
      _session.link.unread.value = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    String? day;
    for (final m in _messages) {
      final on = dayText(context, m.at);
      if (on != day) rows.add(SandHead(day = on));
      rows.add(_Letter(m));
    }
    return ScenePage(
      title: 'Inbox',
      actions: [
        if (_messages.isNotEmpty)
          IconButton.filled(
            style: IconButton.styleFrom(backgroundColor: Shade.dark, foregroundColor: Shade.cream, fixedSize: const Size.square(48)),
            tooltip: 'Clear the inbox',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: () => attempt(context, () async {
              await _session.api.call('DELETE', '/v1/inbox');
              await _load();
            }),
          ),
      ],
      body: Coast(
        'inbox',
        refresh: _ask,
        high: _Washed.height - 20,
        scene: (_, _) => const RepaintBoundary(
          child: SizedBox(
            height: _Washed.height,
            child: CustomPaint(painter: FarShore(Offset(92, 76), 30), foregroundPainter: _Washed()),
          ),
        ),
        // Room for the foot of the bottle.
        sand: const [SizedBox(height: 18)],
        rest: [
          if (!_loaded)
            _error == null ? const Blank.loading() : Blank(_error!, retry: _load)
          else if (_messages.isEmpty)
            const Blank('No messages.'),
          ...rows,
          if (_more) Padding(padding: const EdgeInsets.only(top: 16), child: Go('Show older', () => _load(older: true), primary: false)),
        ],
      ),
    );
  }
}

/// One message, on a light card while it is new. It leads to the match or the cup that it is about.
class _Letter extends StatelessWidget {
  const _Letter(this.message);
  final Message message;

  @override
  Widget build(BuildContext context) {
    final m = message;
    final Widget? about = switch ((m.match, m.cup)) {
      (final match?, _) => MatchPage(match),
      (_, final cup?) => CupPage(CupLink(cup)),
      _ => null,
    };
    final title = Text(m.title, style: bold.copyWith(fontSize: 16, fontWeight: m.read ? FontWeight.w600 : FontWeight.w700));
    final time = Text(timeText(context, m.at), style: const TextStyle(fontSize: 13, color: Shade.dark));
    final row = SandLine(
      onTap: about == null ? null : () => open<void>(context, about),
      last: !m.read,
      child: Semantics(
        label: m.read ? null : 'New',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            if (largeText(context)) ...[
              title,
              time,
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                spacing: 8,
                children: [
                  Expanded(child: title),
                  time,
                ],
              ),
            Text(inLocal(context, m.body, m.named), style: sandText),
          ],
        ),
      ),
    );
    if (m.read) return row;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: DecoratedBox(
        decoration: const BoxDecoration(color: Shade.cream, borderRadius: BorderRadius.all(Radius.circular(14))),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), child: row),
      ),
    );
  }
}

/// A message in a bottle, half in the sand.
class _Washed extends CustomPainter {
  const _Washed();

  static const height = 150.0;

  static final _glass = Path()
    ..moveTo(-22, -34)
    ..quadraticBezierTo(-22, -46, -9, -52)
    ..lineTo(-9, -72)
    ..lineTo(9, -72)
    ..lineTo(9, -52)
    ..quadraticBezierTo(22, -46, 22, -34)
    ..lineTo(22, 34)
    ..quadraticBezierTo(22, 42, 14, 42)
    ..lineTo(-14, 42)
    ..quadraticBezierTo(-22, 42, -22, 34)
    ..close();
  static final _words = Path()
    ..moveTo(-6, -20)
    ..lineTo(6, -20)
    ..moveTo(-6, -11)
    ..lineTo(6, -11)
    ..moveTo(-6, -2)
    ..lineTo(3, -2);

  @override
  void paint(Canvas canvas, Size size) {
    Paint line(Color color, double wide) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = wide
      ..strokeCap = StrokeCap.round;
    canvas
      ..translate(size.width * 290 / 390, size.height - 26)
      ..save()
      ..rotate(0.42)
      ..drawPath(_glass, Paint()..color = const Color(0xb8cdeef0))
      ..drawRRect(RRect.fromLTRBR(-10, -84, 10, -69, const Radius.circular(3)), Paint()..color = const Color(0xff7a3a55))
      ..drawRRect(RRect.fromLTRBR(-11, -30, 11, 28, const Radius.circular(4)), Paint()..color = Shade.cream)
      ..drawPath(_words, line(Shade.dark, 2.4))
      ..drawLine(const Offset(-16, -30), const Offset(-16, 24), line(const Color(0xccffffff), 3))
      ..restore();
  }

  @override
  bool shouldRepaint(_Washed old) => false;
}
