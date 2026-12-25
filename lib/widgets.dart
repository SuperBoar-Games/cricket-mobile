/// Small parts that more than one page uses.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'controls.dart' show Loading;
import 'kit.dart';
import 'models.dart';
import 'motion.dart';
import 'scene.dart'
    show Abreast, Coast, Footed, Guard, OnSand, OnSea, OpenSky, SandCard, ScenePage, Shade, Shore, Wicket, bay, largeText, sandText, second;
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
    tell(messenger, text, failed: true);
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
          actionsPadding: largeText(context) ? const EdgeInsets.fromLTRB(16, 0, 16, 16) : null,
          title: Text(title),
          content: SingleChildScrollView(child: Text(body)),
          actions: [
            Abreast([
              FilledButton(
                style: danger ? FilledButton.styleFrom(backgroundColor: Tone.dangerFill, foregroundColor: Tone.onNight) : null,
                onPressed: () => Navigator.pop(context, true),
                child: Text(yes, textAlign: TextAlign.center),
              ),
              FilledButton(style: second, onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ]),
          ],
        ),
      ),
    ) ??
    false;

Future<T?> open<T>(BuildContext context, Widget page) => Navigator.push(context, Turn<T>((_) => page));

void say(BuildContext context, String text) => tell(ScaffoldMessenger.of(context), text);

/// The same for who has to wait before it is said, when the page may be gone.
void tell(ScaffoldMessengerState messenger, String text, {bool failed = false}) => messenger
  ..clearSnackBars()
  ..showSnackBar(
    SnackBar(
      content: Row(
        spacing: 12,
        children: [
          if (failed) const Icon(Icons.error_outline_rounded, size: 24, color: Shade.gold),
          Expanded(child: Text(text)),
        ],
      ),
    ),
  );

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

/// "PM" stays with its time at the end of a line.
String timeText(BuildContext context, DateTime at) => TimeOfDay.fromDateTime(at).format(context).replaceAll(' ', '\u00a0');
String when(BuildContext context, DateTime at) => '${dayText(context, at)}, ${timeText(context, at)}';

/// The same in the middle of a sentence.
String whenMid(BuildContext context, DateTime at) => _mid(when(context, at));
String dayMid(BuildContext context, DateTime at) => _mid(dayText(context, at));
String _mid(String text) => text.replaceFirstMapped(RegExp('^(To|Yes)'), (m) => m[0]!.toLowerCase());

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
    helpText: 'Choose a day',
    fieldLabelText: 'Day',
    // Neither its boxes nor those of the time grow: larger letters lose digits there, and cut off "AM".
    builder: (_, dialog) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: OnSea(child: dialog!)),
  );
  if (day == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(start),
    helpText: 'Choose a time',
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
  bool _gone = false;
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
    // What another path said would stand under the wrong name.
    if (old.path != widget.path) _answer = _error = null;
    if (old.version != widget.version || old.path != widget.path) _load();
  }

  Future<void> _load() async {
    try {
      await _ask();
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _gone = e is Refused && e.gone;
      });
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
        : Blank.failed(
            _error!,
            gone: _gone,
            again: () {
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
  const Fill.page(this.title, this.lines, this.yes, this.action, {super.key, this.about}) : danger = false, page = true;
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
  bool _shown = false;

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
        Named(
          l.label,
          TextField(
            controller: _texts[i],
            autofocus: i == 0,
            autocorrect: false,
            obscureText: l.secret && !_shown,
            keyboardType: l.key == 'email' ? TextInputType.emailAddress : null,
            decoration: InputDecoration(
              suffixIcon: l.secret
                  ? Builder(
                      // In the colour of the ground it stands on, which is only known from here on.
                      builder: (context) => IconButton(
                        tooltip: _shown ? 'Hide password' : 'Show password',
                        icon: Icon(_shown ? Icons.visibility_off : Icons.visibility),
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        onPressed: () => setState(() => _shown = !_shown),
                      ),
                    )
                  : null,
            ),
          ),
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
        child: Coast(
          widget.title,
          refresh: null,
          scene: bay(150, const Guard()),
          sand: [
            const SizedBox(height: 12),
            SandCard([
              if (widget.about != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(widget.about!, style: sandText.copyWith(fontSize: 16)),
                ),
              for (final l in lines) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: l),
            ]),
          ],
        ),
      ),
    );
  }
}

/// Something to fill in or to choose, under its name. The [field] can reach further [out] than the name on both sides.
class Named extends StatelessWidget {
  const Named(this.name, this.field, {super.key, this.out = 0});
  final String name;
  final Widget field;
  final double out;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      Padding(
        padding: EdgeInsets.symmetric(horizontal: out),
        child: Text(
          name,
          style: small.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w500),
        ),
      ),
      field,
    ],
  );
}

/// The first of [texts] that has room on one line, or else the last one cut with dots. The letters never get smaller.
class Fits extends StatelessWidget {
  const Fits(this.texts, this.style, {super.key});
  final List<String> texts;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context), whole = DefaultTextStyle.of(context).style.merge(style);
    bool fits(String text, double room) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: whole),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width <= room;
    }

    // Where a page asks for its height beforehand, a LayoutBuilder alone cannot tell it.
    return SizedBox(
      height: scaler.scale(whole.fontSize!) * 1.3,
      child: LayoutBuilder(
        builder: (_, box) => Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          child: Text(
            texts.firstWhere((t) => fits(t, box.maxWidth), orElse: () => texts.last),
            semanticsLabel: texts.first,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ),
    );
  }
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

  /// An error, with another try unless what was asked for is [gone].
  const Blank.failed(this.text, {super.key, required bool gone, required VoidCallback again})
    : retry = gone ? null : again,
      loading = false,
      broken = true;
  final String text;
  final VoidCallback? retry;
  final bool loading, broken;

  @override
  Widget build(BuildContext context) => Center(
    // Scrolls where there is little room for it.
    child: SingleChildScrollView(
      primary: false,
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: broken ? 0 : 32),
      child: loading
          ? const Loading()
          : broken
          ? Nothing(
              retry == null ? 'This page cannot be shown' : 'This did not load',
              text,
              button: retry == null ? null : 'Try again',
              go: retry,
            )
          : Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.4),
            ),
    ),
  );
}

/// What stands on a page, or in its place, when there is nothing to show: the drawing, a heading, one sentence, and the way
/// on if there is one. At the end of a [SandList] or an [EmptyList] it takes the middle of the room that is left.
class Nothing extends StatelessWidget {
  const Nothing(this.title, this.text, {super.key, this.trophy = false, this.button, this.go});
  final String title;
  final String? text, button;
  final VoidCallback? go;

  /// Where cups or champions would stand, and not the wicket of the mark.
  final bool trophy;

  static bool _onSky(BuildContext context) {
    Widget? ground;
    context.visitAncestorElements((e) {
      if (e.widget case OpenSky() || OnSand() || Shore()) ground = e.widget;
      return ground == null;
    });
    return ground is OpenSky;
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        trophy
            ? const CustomPaint(size: Size(160, 104), painter: _Trophy())
            : CustomPaint(
                size: const Size(128, 104),
                painter: Wicket(Theme.of(context).scaffoldBackgroundColor, down: true, sky: _onSky(context)),
              ),
        Text(title, textAlign: TextAlign.center, style: big(30)),
        if (text != null)
          Text(
            text!,
            textAlign: TextAlign.center,
            style: small.copyWith(fontSize: 16, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        if (button != null)
          Give(
            FilledButton(
              onPressed: go,
              child: Text(button!, textAlign: TextAlign.center),
            ),
          ),
      ],
    ),
  );
}

/// The trophy of the web's ui/Nothing.tsx, in a box of 160 by 104. Gold only on the dark of the cup: on sand it cannot be seen.
class _Trophy extends CustomPainter {
  const _Trophy();

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = Shade.dark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final cup = Path()
      ..moveTo(57, 11)
      ..lineTo(103, 11)
      ..lineTo(103, 34)
      ..quadraticBezierTo(103, 55, 86, 61)
      ..quadraticBezierTo(85, 73, 93, 80)
      ..lineTo(101, 80)
      ..lineTo(101, 91)
      ..lineTo(59, 91)
      ..lineTo(59, 80)
      ..lineTo(67, 80)
      ..quadraticBezierTo(75, 73, 74, 61)
      ..quadraticBezierTo(57, 55, 57, 34)
      ..close();
    final handles = Path()
      ..moveTo(58, 20)
      ..lineTo(40, 20)
      ..quadraticBezierTo(39, 45, 64, 50)
      ..moveTo(102, 20)
      ..lineTo(120, 20)
      ..quadraticBezierTo(121, 45, 96, 50);
    canvas
      ..scale(size.width / 160)
      ..drawOval(const Rect.fromLTRB(6, 88, 154, 102), Paint()..color = Shade.dark.withValues(alpha: 0.12))
      ..drawPath(handles, line)
      ..drawPath(cup, Paint()..color = Shade.dark)
      ..drawPath(cup, line)
      ..drawLine(
        const Offset(66, 24),
        const Offset(94, 24),
        line
          ..color = Shade.gold
          ..strokeWidth = 6,
      );
  }

  @override
  bool shouldRepaint(_Trophy old) => false;
}

/// Rows that end with [nothing], which stands in the middle of the room they leave.
class EmptyList extends StatelessWidget {
  const EmptyList(this.nothing, {super.key, this.rows = const [], this.padding = EdgeInsets.zero, this.gap = 0});
  final Nothing nothing;
  final List<Widget> rows;
  final EdgeInsets padding;
  final double gap;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      SliverPadding(
        padding: padding.copyWith(bottom: 0),
        sliver: SliverToBoxAdapter(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: gap, children: rows),
        ),
      ),
      SliverFillRemaining(
        hasScrollBody: false,
        child: Padding(
          padding: padding.copyWith(top: 0),
          child: Center(child: nothing),
        ),
      ),
    ],
  );
}

/// Name and value pairs in equal columns, fewer of them when the text is large.
class Facts extends StatelessWidget {
  const Facts(this.rows, {super.key, this.columns = 3, this.color});
  final List<(String, String)> rows;
  final int columns;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final cells = [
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
    ];
    final wide = largeText(context) ? 2 : columns, alone = wide == 2 && cells.length.isOdd;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (!alone || cells.length > 1) Grid(columns: wide, children: alone ? cells.sublist(0, cells.length - 1) : cells),
        // Not one half of an empty row.
        if (alone) cells.last,
      ],
    );
  }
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
