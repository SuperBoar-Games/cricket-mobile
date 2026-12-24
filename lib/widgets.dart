/// Small parts that more than one page uses.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'controls.dart' show Loading;
import 'kit.dart';
import 'models.dart';
import 'motion.dart';
import 'scene.dart' show Coast, Footed, Guard, OnSand, OnSea, OpenSky, ScenePage, Shade, Shore, Wicket, bay, largeText;
import 'session.dart';
import 'sheet.dart';
import 'theme.dart';

export 'controls.dart' show Pick, Tick;
export 'sheet.dart' show Sheet, openSheet;

/// Runs [action] and tells the player when it fails. True when it was done.
Future<bool> attempt(BuildContext context, Future<void> Function() action) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    return true;
  } on Exception catch (e) {
    if (e is! Refused && e is! NoAnswer) rethrow;
    final text = e is Refused && context.mounted ? inLocal(context, e.message, e.at) : '$e';
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
    return false;
  }
}

Future<bool> confirm(BuildContext context, {required String title, required String body, required String yes, bool danger = false}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => OnSea(
        child: AlertDialog(
          // Material takes most of the space around large words away.
          titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0) * (largeText(context) ? 2 : 1),
          contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 24) * (largeText(context) ? 2 : 1),
          title: Text(title),
          content: SingleChildScrollView(child: Text(body)),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Shade.cream),
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: danger ? FilledButton.styleFrom(backgroundColor: Tone.dangerFill, foregroundColor: Tone.onNight) : null,
              onPressed: () => Navigator.pop(context, true),
              child: Text(yes),
            ),
          ],
        ),
      ),
    ) ??
    false;

Future<T?> open<T>(BuildContext context, Widget page) => Navigator.push(context, Turn<T>((_) => page));

void say(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..clearSnackBars()
  ..showSnackBar(SnackBar(content: Text(text)));

void copy(BuildContext context, Object text, String done) {
  Clipboard.setData(ClipboardData(text: '$text')).ignore();
  say(context, done);
}

String count(int n, String one, [String? many]) => '$n ${n == 1 ? one : many ?? '${one}s'}';

String dayText(BuildContext context, DateTime at) {
  final now = DateTime.now(), days = DateTime(at.year, at.month, at.day).difference(DateTime(now.year, now.month, now.day)).inHours / 24;
  return switch (days.round()) {
    0 => 'Today',
    1 => 'Tomorrow',
    -1 => 'Yesterday',
    _ => MaterialLocalizations.of(context).formatMediumDate(at),
  };
}

String timeText(BuildContext context, DateTime at) => TimeOfDay.fromDateTime(at).format(context);
String when(BuildContext context, DateTime at) => '${dayText(context, at)}, ${timeText(context, at)}';

/// The same in the middle of a sentence.
String whenMid(BuildContext context, DateTime at) => when(context, at).replaceFirstMapped(RegExp('^(To|Yes)'), (m) => m[0]!.toLowerCase());

/// A sentence of the server that names the moment [at] in UTC, with the time on this phone instead.
String inLocal(BuildContext context, String text, DateTime? at) =>
    at == null ? text : text.replaceFirst(RegExp(r'\d+ [A-Z][a-z]+, \d\d:\d\d UTC'), whenMid(context, at));

/// Asks for a day and a time, starting from [from] or tomorrow evening, and no day after [until].
Future<DateTime?> pickWhen(BuildContext context, [DateTime? from, DateTime? until]) async {
  final now = DateTime.now(), start = from ?? DateTime(now.year, now.month, now.day + 1, 19, 30);
  final last = until ?? now.add(const Duration(days: 365));
  final day = await showDatePicker(
    context: context,
    initialDate: start.isBefore(now) ? now : start,
    firstDate: now,
    lastDate: last.isBefore(now) ? now : last,
    builder: (_, dialog) => OnSea(child: dialog!),
  );
  if (day == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(start),
    // Its boxes do not grow, and cut off "AM" in larger letters.
    builder: (_, dialog) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: OnSea(child: dialog!)),
  );
  return time == null ? null : DateTime(day.year, day.month, day.day, time.hour, time.minute);
}

/// One answer of the server, asked for again when [version] changes. An older answer stays while the next one is on its way.
class Fetch extends StatefulWidget {
  const Fetch(this.path, this.builder, {super.key, this.version = 0, this.instead, this.around});
  final String path;
  final int version;

  /// The page of the [Blank] that stands there without an answer, where [builder] makes the whole page.
  final Widget Function(Widget blank)? around;

  /// What stands there without an answer, with what went wrong, for a page that can do without it.
  final Widget Function(BuildContext context, String? error)? instead;
  final Widget Function(BuildContext context, Json answer, Future<void> Function() again) builder;

  @override
  State<Fetch> createState() => _FetchState();
}

class _FetchState extends State<Fetch> {
  Json? _answer;
  String? _error;
  int _asked = 0;
  late final _link = context.session.link;

  @override
  void initState() {
    super.initState();
    _link.addListener(_back);
    _load();
  }

  @override
  void dispose() {
    _link.removeListener(_back);
    super.dispose();
  }

  void _back() {
    if (_error != null && !_link.offline) _load();
  }

  @override
  void didUpdateWidget(Fetch old) {
    super.didUpdateWidget(old);
    if (old.version != widget.version || old.path != widget.path) _load();
  }

  Future<void> _load() async {
    try {
      await _ask();
    } on Exception catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _ask() async {
    final asked = ++_asked;
    final Json answer = await context.session.api.call('GET', widget.path);
    if (!mounted || asked != _asked) return;
    setState(() {
      _answer = answer;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_answer != null) return widget.builder(context, _answer!, _ask);
    if (widget.instead case final instead?) return instead(context, _error);
    final blank = _error == null
        ? const Blank.loading()
        : Blank(
            _error!,
            retry: () {
              setState(() => _error = null);
              _load();
            },
          );
    return widget.around?.call(blank) ?? blank;
  }
}

typedef Line = ({String key, String label, bool secret, String start});

Line line(String key, String label, {bool secret = false, String start = ''}) => (key: key, label: label, secret: secret, start: start);

/// A sheet with a few lines to fill in, for one request.
class Fill extends StatefulWidget {
  const Fill(this.title, this.lines, this.yes, this.action, {super.key, this.about, this.danger = false}) : page = false;

  /// The same as a page of its own, for a link that opens the app.
  const Fill.page(this.title, this.lines, this.yes, this.action, {super.key}) : about = null, danger = false, page = true;
  final String title, yes;
  final String? about;
  final List<Line> lines;
  final bool danger, page;
  final Future<void> Function(Json values) action;

  @override
  State<Fill> createState() => _FillState();
}

class _FillState extends State<Fill> {
  late final _texts = [for (final l in widget.lines) TextEditingController(text: l.start)];

  @override
  void dispose() {
    for (final t in _texts) {
      t.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lines = [
      for (final (i, l) in widget.lines.indexed)
        TextField(
          controller: _texts[i],
          autofocus: i == 0,
          autocorrect: false,
          obscureText: l.secret,
          decoration: InputDecoration(hintText: l.label),
        ),
    ];
    final go = Go(
      widget.yes,
      () async {
        await widget.action({for (final (i, l) in widget.lines.indexed) l.key: l.secret ? _texts[i].text : _texts[i].text.trim()});
        if (context.mounted) Navigator.pop(context);
      },
      danger: widget.danger,
      inline: true,
    );
    if (!widget.page) return Sheet(widget.title, [if (widget.about != null) Text(widget.about!, style: small), ...lines, go]);
    return ScenePage(
      title: widget.title,
      actions: const [],
      body: Footed(
        foot: go,
        child: Coast(widget.title, refresh: null, scene: bay(150, const Guard()), sand: [const SizedBox(height: 12), ...lines]),
      ),
    );
  }
}

/// Something to fill in or to choose, under its name.
class Named extends StatelessWidget {
  const Named(this.name, this.field, {super.key});
  final String name;
  final Widget field;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      Text(
        name,
        style: small.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w500),
      ),
      field,
    ],
  );
}

/// A row that opens something.
class Way extends StatelessWidget {
  const Way(this.title, this.onTap, {super.key, this.about, this.icon, this.end});
  final String title;
  final String? about;
  final IconData? icon;
  final Widget? end;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme, soft = colours.onSurfaceVariant;
    return ListTile(
      leading: icon == null ? null : Icon(icon, color: colours.primary),
      title: Text(title, style: bold.copyWith(color: colours.onSurface)),
      subtitle: about == null ? null : Text(about!, style: small.copyWith(color: soft)),
      trailing: end ?? (onTap == null ? null : Icon(Icons.chevron_right, color: soft)),
      onTap: onTap,
    );
  }
}

/// The computer as a manager: a robot with a ball on its antenna and a wicket for a mouth, the same on every ground.
class Robot extends StatelessWidget {
  const Robot({super.key, this.size = 48});
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Computer',
    child: CustomPaint(size: Size.square(size), painter: const _Robot()),
  );
}

class _Robot extends CustomPainter {
  const _Robot();

  static final _seam = Path()
    ..moveTo(30.8, 7.3)
    ..relativeQuadraticBezierTo(2.2, 4.2, 0, 8.4);
  static final _mouth = Path()
    ..moveTo(26.5, 46)
    ..relativeLineTo(0, 4.5)
    ..moveTo(32, 46)
    ..relativeLineTo(0, 4.5)
    ..moveTo(37.5, 46)
    ..relativeLineTo(0, 4.5)
    ..moveTo(25.5, 43.6)
    ..relativeLineTo(13, 0);

  @override
  void paint(Canvas canvas, Size size) {
    final cream = Paint()..color = Shade.cream, gold = Paint()..color = Shade.gold;
    Paint line(Color color, double wide) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = wide
      ..strokeCap = StrokeCap.round;
    const ear = Radius.circular(3);
    canvas
      ..scale(size.width / 64)
      ..drawCircle(const Offset(32, 32), 32, Paint()..color = Shade.dark2)
      ..drawRect(const Rect.fromLTRB(30.5, 13, 33.5, 22), cream)
      ..drawCircle(const Offset(32, 11.5), 5.5, Paint()..color = const Color(0xffc4352c))
      ..drawPath(_seam, line(Shade.cream, 1.5))
      ..drawRRect(RRect.fromLTRBR(7, 31, 14, 43, ear), gold)
      ..drawRRect(RRect.fromLTRBR(50, 31, 57, 43, ear), gold)
      ..drawRRect(RRect.fromLTRBR(12, 20, 52, 54, const Radius.circular(11)), cream)
      ..drawRRect(RRect.fromLTRBR(17, 26, 47, 40, const Radius.circular(7)), Paint()..color = Shade.dark)
      ..drawCircle(const Offset(25, 33), 3.6, gold)
      ..drawCircle(const Offset(39, 33), 3.6, gold)
      ..drawPath(_mouth, line(Shade.dark, 2.4));
  }

  @override
  bool shouldRepaint(_Robot old) => false;
}

class Shirt extends StatelessWidget {
  const Shirt(this.jersey, this.emblem, {super.key, this.size = 36, this.computer = false});
  final String jersey;
  final String? emblem;
  final double size;

  /// With a small [Robot] at its hem, which stands out a little to the right.
  final bool computer;

  @override
  Widget build(BuildContext context) {
    final colours = jerseys[jersey], width = size * 272 / 310;
    if (colours == null) return SizedBox(width: width, height: size);
    return SizedBox(
      width: width,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Image.asset('assets/shirts/$jersey.webp', width: width, height: size, excludeFromSemantics: true),
          if (emblem != null)
            Positioned(
              left: width * 162 / 272,
              top: size * 52 / 310,
              child: Emblem(emblem!, size: width * 40 / 272, disc: colours.trim, mark: colours.base),
            ),
          if (computer)
            Positioned(
              left: width * 0.6,
              bottom: -2,
              child: DecoratedBox(
                decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor, shape: BoxShape.circle),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Robot(size: width * 0.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class Emblem extends StatelessWidget {
  const Emblem(this.name, {super.key, required this.size, this.disc, this.mark = 0xfffff6e5});
  final String name;
  final double size;
  final int? disc;
  final int mark;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: Color(disc ?? emblems[name] ?? 0), shape: BoxShape.circle),
    child: Image.asset(
      'assets/emblems/$name.webp',
      width: size,
      height: size,
      color: Color(mark),
      excludeFromSemantics: true,
      // A newer server can know emblems that this app does not
      errorBuilder: (_, _, _) => SizedBox.square(dimension: size),
    ),
  );
}

class Art extends StatelessWidget {
  const Art(this.name, {super.key, this.size = 24, this.color});
  final String name;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/icons/$name.webp',
    width: size,
    height: size,
    color: color ?? IconTheme.of(context).color,
    excludeFromSemantics: true,
  );
}

/// A bat, bat and ball, the stumps a keeper stands behind, or for a bowler how they bowl.
class RoleMark extends StatelessWidget {
  const RoleMark(this.player, {super.key, this.size = 18, this.color = Shade.gold});
  final Player player;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      Art(player.role == 'Bowler' ? (player.spins ? 'spin' : 'pace') : player.role, size: size, color: color);
}

/// The icon of a [Player.kind] in a circle of the colour of the words around it.
class RoleDisc extends StatelessWidget {
  const RoleDisc(this.kind, {super.key, this.size = 40});
  final int kind;
  final double size;

  static const icons = ['Batter', 'Keeper', 'All-rounder', 'pace', 'spin'];

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme, light = colours.brightness == Brightness.light;
    return DecoratedBox(
      decoration: BoxDecoration(color: colours.onSurface, shape: BoxShape.circle),
      child: Padding(
        padding: EdgeInsets.all(size * 0.21),
        child: Art(icons[kind], size: size * 0.58, color: light ? Shade.cream : Shade.dark),
      ),
    );
  }
}

String roleText(Player p) => switch (p.role) {
  'Keeper' => 'Wicketkeeper',
  'Bowler' => p.spins ? 'Spin bowler' : 'Fast bowler',
  final role => role,
};

class Panel extends StatelessWidget {
  const Panel({super.key, this.title, this.aside, required this.children, this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 16)});
  final String? title;
  final Widget? aside;
  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => OnSea(
    child: Material(
      color: Shade.dark,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Row(
                children: [
                  Expanded(child: Text(title!, style: big(18))),
                  if (aside != null)
                    Flexible(
                      child: Align(alignment: Alignment.centerRight, heightFactor: 1, child: aside),
                    ),
                ],
              ),
            )
          else if (padding.top == 0)
            SizedBox(height: padding.bottom),
          Padding(
            padding: padding,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ],
      ),
    ),
  );
}

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color = Shade.dark2, this.ink = Shade.cream});
  final String text;
  final Color color, ink;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(99)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ink, height: 1.4),
      ),
    ),
  );
}

class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.warn = false});
  final String text;
  final bool warn;

  static const inside = EdgeInsets.all(14), style = TextStyle(fontSize: 14, height: 1.4);

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: warn ? Color.alphaBlend(Tone.warning.withAlpha(40), Around.of(context).menu) : Around.of(context).menu,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Padding(
      padding: inside,
      child: Text(text, style: style),
    ),
  );
}

/// A button for something the server has to do: it waits, and cannot be pressed twice.
class Go extends StatefulWidget {
  const Go(this.label, this.action, {super.key, this.primary = true, this.danger = false, this.inline = false});
  final String label;
  final Future<void> Function()? action;
  final bool primary, danger;

  /// Shows what went wrong above the button: in a sheet, which hides messages at the bottom of the page.
  final bool inline;

  @override
  State<Go> createState() => GoState();
}

class GoState extends State<Go> {
  bool _busy = false;
  String? _error;

  Future<void> press() async {
    if (_busy || widget.action == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    if (widget.inline) {
      try {
        await widget.action!();
      } on Exception catch (e) {
        if (e is! Refused && e is! NoAnswer) rethrow;
        _error = '$e';
      }
    } else {
      await attempt(context, widget.action!);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final button = FilledButton(
      onPressed: widget.action == null || _busy ? null : press,
      style: widget.danger
          ? FilledButton.styleFrom(backgroundColor: Tone.dangerFill, foregroundColor: Tone.onNight)
          : widget.primary
          ? null
          : Around.of(context).second,
      child: Text(widget.label, textAlign: TextAlign.center),
    );
    if (_error == null) return Give(button, on: widget.action != null && !_busy);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(_error!, style: small.copyWith(color: Theme.of(context).colorScheme.error)),
        button,
      ],
    );
  }
}

/// What a page shows while it has nothing: loading, empty, or an error with another try.
class Blank extends StatelessWidget {
  const Blank(this.text, {super.key, this.retry, this.loading = false}) : broken = retry != null;
  const Blank.loading({super.key}) : text = 'Loading', retry = null, loading = true, broken = false;

  /// For what is not there, or never comes.
  const Blank.broken(this.text, {super.key}) : retry = null, loading = false, broken = true;
  final String text;
  final VoidCallback? retry;
  final bool loading, broken;

  static bool _onSky(BuildContext context) {
    Widget? ground;
    context.visitAncestorElements((e) {
      if (e.widget case OpenSky() || OnSand() || Shore()) ground = e.widget;
      return ground == null;
    });
    return ground is OpenSky;
  }

  @override
  Widget build(BuildContext context) => Center(
    // Scrolls where there is little room for it.
    child: SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.all(32),
      child: loading
          ? const Loading()
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (broken) ...[
                  CustomPaint(
                    size: const Size(128, 104),
                    painter: Wicket(Theme.of(context).scaffoldBackgroundColor, down: true, sky: _onSky(context)),
                  ),
                  const SizedBox(height: 16),
                ],
                Text(
                  text,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.4),
                ),
                if (retry != null) ...[const SizedBox(height: 16), FilledButton(onPressed: retry, child: const Text('Try again'))],
              ],
            ),
    ),
  );
}

/// Name and value pairs in equal columns, fewer of them when the text is large.
class Facts extends StatelessWidget {
  const Facts(this.rows, {super.key, this.columns = 3, this.color});
  final List<(String, String)> rows;
  final int columns;
  final Color? color;

  @override
  Widget build(BuildContext context) => Grid(
    columns: MediaQuery.textScalerOf(context).scale(10) > 13 ? 2 : columns,
    children: [
      for (final (label, value) in rows)
        DecoratedBox(
          decoration: BoxDecoration(color: color ?? Around.of(context).menu, borderRadius: BorderRadius.circular(10)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(label, style: tiny.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                Text(value, style: big(18)),
              ],
            ),
          ),
        ),
    ],
  );
}

/// Rows of cells of one width, and of one height in a row.
class Grid extends StatelessWidget {
  const Grid({super.key, required this.columns, required this.children, this.gap = 8});
  final int columns;
  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) => Column(
    spacing: gap,
    children: [
      for (var i = 0; i < children.length; i += columns)
        IntrinsicHeight(
          child: Row(
            spacing: gap,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (var k = i; k < i + columns; k++) Expanded(child: k < children.length ? children[k] : const SizedBox())],
          ),
        ),
    ],
  );
}
