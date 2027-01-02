/// Small parts that more than one page uses.
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'kit.dart';
import 'models.dart';
import 'motion.dart';
import 'oval.dart' show Turf;
import 'scene.dart' show Abreast, Beach, Coast, FarShore, OnSand, OnSea, SandCard, Shade, Wicket, largeText, sandText, second, secondOnSand;
import 'seen.dart';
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

/// [no] says what stays, where 'Cancel' could be taken for the action itself.
/// Whether each of these fits on one line of its button, two of them side by side in a dialog.
bool _pair(BuildContext context, List<String> labels) {
  // Beside a button: the edges of the screen and of the dialog, half of the gap, and its own.
  final room = min(MediaQuery.widthOf(context) - 80, 560.0) / 2 - 24 - 4 - 32;
  final style = Theme.of(context).filledButtonTheme.style?.textStyle?.resolve(const {});
  return labels.every((label) {
    final words = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final fits = words.width <= room;
    words.dispose();
    return fits;
  });
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String yes,
  String no = 'Cancel',
  bool danger = false,
}) async =>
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
            Abreast(under: !_pair(context, [yes, no]), [
              FilledButton(
                style: danger ? FilledButton.styleFrom(backgroundColor: Tone.dangerFill, foregroundColor: Tone.onNight) : null,
                onPressed: () => Navigator.pop(context, true),
                child: Text(yes, textAlign: TextAlign.center),
              ),
              FilledButton(
                style: second,
                autofocus: danger,
                onPressed: () => Navigator.pop(context),
                child: Text(no, textAlign: TextAlign.center),
              ),
            ]),
          ],
        ),
      ),
    ) ??
    false;

Future<T?> open<T>(BuildContext context, Widget page) => Navigator.push(context, Turn<T>.of(page));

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

/// Hands on a link: in the phone's own sheet where there is one, or copied, which [copied] then says.
Future<void> shareLink(BuildContext context, String url, String copied) async {
  if (!await context.session.share(url) && context.mounted) copy(context, url, copied);
}

class ShareButton extends StatelessWidget {
  const ShareButton(this.url, this.copied, {super.key});
  final String url, copied;

  @override
  Widget build(BuildContext context) => IconButton.filled(
    style: IconButton.styleFrom(backgroundColor: Shade.box, foregroundColor: Shade.cream, fixedSize: const Size.square(48)),
    tooltip: 'Share',
    icon: const Icon(Icons.ios_share_rounded, size: 24),
    onPressed: () => shareLink(context, url, copied),
  );
}

String count(int n, String one, [String? many]) => '$n ${n == 1 ? one : many ?? '${one}s'}';

/// "Home crowd, knockout experience"
String inWords(List<String> parts) => [for (final (i, p) in parts.indexed) i == 0 ? p : p[0].toLowerCase() + p.substring(1)].join(', ');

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

/// "Day match, 3:30 PM at the ground", from the hour of the first ball there.
String atGround(BuildContext context, num hour) =>
    '${hour < 18 ? 'Day' : 'Night'} match, ${timeText(context, DateTime(2000, 1, 1, 0, (hour * 60).round()))} at the ground';

/// A sentence of the server that names the moment [at] in UTC, with the time on this phone instead.
String inLocal(BuildContext context, String text, DateTime? at) =>
    at == null ? text : text.replaceFirst(RegExp(r'\d+ [A-Z][a-z]+, \d\d:\d\d UTC'), whenMid(context, at));

/// Asks for a day and a time, starting from [from] or tomorrow evening, and no day before [earliest] or after
/// [until].
Future<DateTime?> pickWhen(BuildContext context, [DateTime? from, DateTime? until, DateTime? earliest]) async {
  final today = DateTime.now(), now = earliest != null && earliest.isAfter(today) ? earliest : today;
  final start = from ?? DateTime(now.year, now.month, now.day + 1, 19, 30);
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
  const Fetch(
    this.path,
    this.builder, {
    super.key,
    this.version = 0,
    this.loading = const Loading('Loading', [Pale.list]),
    this.instead,
    this.around,
    this.missing,
  });
  final String path;
  final int version;

  /// Stands in place of what is not there, or not for this person.
  final Widget? missing;

  /// Stands there until the answer comes, unless there is something to show [instead]: a [Loading], or a field that cannot be
  /// used yet.
  final Widget loading;

  /// The page of the [loading] or the [Blank] that stands there without an answer, where [builder] makes the whole page.
  final Widget Function(Widget blank)? around;

  /// What stands there without an answer, with what went wrong, for a page that can do without it.
  final Widget Function(BuildContext context, String? error)? instead;
  final Widget Function(BuildContext context, Json answer, Future<void> Function() again) builder;

  @override
  State<Fetch> createState() => _FetchState();
}

class _FetchState extends State<Fetch> with Asks {
  late final _api = session.api;
  late Json? _answer = _api.held.last(widget.path);
  String? _error;
  bool _gone = false;
  int _asked = 0;

  @override
  bool get failed => _error != null;

  @override
  void didUpdateWidget(Fetch old) {
    super.didUpdateWidget(old);
    // What another path said would stand under the wrong name.
    if (old.path != widget.path) {
      _answer = _api.held.last(widget.path);
      _error = null;
    }
    if (old.version != widget.version || old.path != widget.path) load();
  }

  @override
  Future<void> load() async {
    try {
      await _ask(again: false);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _gone = e is Refused && e.gone;
      });
    }
  }

  Future<void> _ask({bool again = true}) async {
    final asked = ++_asked;
    final Json answer = await _api.get(widget.path, again: again);
    if (!mounted || asked != _asked || (identical(answer, _answer) && _error == null)) return;
    setState(() {
      _answer = answer;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_answer != null) return widget.builder(context, _answer!, _ask);
    if (widget.missing case final missing? when _error != null && _gone) return missing;
    if (widget.instead case final instead?) return instead(context, _error);
    final blank = _error == null
        ? widget.loading
        : Blank.failed(
            _error!,
            gone: _gone,
            again: () {
              setState(() => _error = null);
              load();
            },
          );
    return widget.around?.call(blank) ?? blank;
  }
}

typedef Line = ({String key, String label, String start});

Line line(String key, String label, {String start = ''}) => (key: key, label: label, start: start);

/// A sheet with a few lines to fill in, for one request.
class Fill extends StatefulWidget {
  const Fill(this.title, this.lines, this.yes, this.action, {super.key, this.about, this.danger = false});
  final String title, yes;
  final String? about;
  final List<Line> lines;
  final bool danger;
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
      for (final (i, l) in widget.lines.indexed) Named(l.label, TextField(controller: _texts[i], autofocus: i == 0, autocorrect: false)),
    ];
    final go = Go(
      widget.yes,
      () async {
        await widget.action({for (final (i, l) in widget.lines.indexed) l.key: _texts[i].text.trim()});
        if (context.mounted) Navigator.pop(context);
      },
      danger: widget.danger,
      inline: true,
    );
    return Sheet(widget.title, [if (widget.about != null) Text(widget.about!, style: small), ...lines, go]);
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

/// The back of a shirt with a player's [name] and [number]. Without a [jersey] it is cream, of nobody yet.
class ShirtBack extends StatelessWidget {
  const ShirtBack(this.jersey, {super.key, required this.size, this.name = '', this.number});
  final String? jersey;
  final String name;
  final int? number;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(size * 272 / 310, size), painter: _Back(jerseys[jersey], name.toUpperCase(), number));
}

/// The web's ui/Shirt.tsx from behind.
class _Back extends CustomPainter {
  const _Back(this.jersey, this.name, this.number);
  final Jersey? jersey;
  final String name;
  final int? number;

  static final _body = Path()
    ..moveTo(112, 34)
    ..cubicTo(124, 52, 176, 52, 188, 34)
    ..lineTo(222, 46)
    ..cubicTo(236, 52, 244, 62, 250, 78)
    ..lineTo(282, 150)
    ..lineTo(236, 172)
    ..lineTo(222, 138)
    ..cubicTo(219, 190, 220, 260, 224, 322)
    ..cubicTo(180, 334, 120, 334, 76, 322)
    ..cubicTo(80, 260, 81, 190, 78, 138)
    ..lineTo(64, 172)
    ..lineTo(18, 150)
    ..lineTo(50, 78)
    ..cubicTo(56, 62, 64, 52, 78, 46)
    ..close();
  static final _cuffs = Path()
    ..addPolygon(const [Offset(10, 142), Offset(70, 170), Offset(64, 186), Offset(4, 158)], true)
    ..addPolygon(const [Offset(290, 142), Offset(230, 170), Offset(236, 186), Offset(296, 158)], true);
  static final _seams = Path()
    ..moveTo(78, 46)
    ..cubicTo(78, 80, 80, 110, 78, 138)
    ..moveTo(222, 46)
    ..cubicTo(222, 80, 220, 110, 222, 138);
  static final _collar = Path()
    ..moveTo(112, 34)
    ..cubicTo(124, 42, 176, 42, 188, 34)
    ..lineTo(196, 37)
    ..cubicTo(182, 54, 118, 54, 104, 37)
    ..close();
  static const _shade = LinearGradient(
    colors: [Color(0x42000000), Color(0x00000000), Color(0x00000000), Color(0x47000000)],
    stops: [0, 0.27, 0.72, 1],
  );

  @override
  void paint(Canvas canvas, Size size) {
    final base = jersey == null ? Shade.cream : Color(jersey!.base), trim = jersey == null ? Shade.dark2 : Color(jersey!.trim);
    final ink = jersey == null ? Shade.dark : Color(jersey!.text), cuff = jersey == null ? trim : Color(jersey!.cuff);
    final edge = Paint()..color = trim, line = Paint()..style = PaintingStyle.stroke;
    void write(String text, double high, double foot) {
      final words = TextPainter(
        text: TextSpan(
          text: text,
          style: big(high, color: ink, height: 1),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      words
        ..paint(canvas, Offset(150 - words.width / 2, foot - words.computeDistanceToActualBaseline(TextBaseline.alphabetic)))
        ..dispose();
    }

    canvas
      ..scale(size.height / 310)
      ..translate(-14, -24)
      ..save()
      ..clipPath(_body)
      ..drawPaint(Paint()..color = base)
      ..drawRect(const Rect.fromLTRB(60, 300, 240, 340), edge)
      ..drawPath(_cuffs, Paint()..color = cuff)
      ..drawPath(
        _seams,
        line
          ..color = trim
          ..strokeWidth = 3,
      )
      ..drawPaint(Paint()..shader = _shade.createShader(const Rect.fromLTRB(18, 34, 282, 334)))
      ..restore()
      ..drawPath(_collar, edge);
    // Between the seams.
    if (name.isNotEmpty) write(name, name.length > 6 ? 190 / name.length : 30, 106);
    if (number != null) write('$number', 96, 208);
    canvas.drawPath(
      _body,
      line
        ..color = const Color(0x4d0b1020)
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_Back old) => old.jersey != jersey || old.name != name || old.number != number;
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
      color: Shade.box,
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
  const Tag(this.text, {super.key, this.color, this.ink = Shade.cream});
  final String text;
  final Color? color;
  final Color ink;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: color ?? Shade.dark2, borderRadius: BorderRadius.circular(99)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      child: Text(
        text,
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

/// What a page shows while it has nothing: that it is empty, or an error with another try. While it loads there is [Loading].
class Blank extends StatelessWidget {
  const Blank(this.text, {super.key, this.retry}) : broken = retry != null;

  /// For what is not there, or never comes.
  const Blank.broken(this.text, {super.key}) : retry = null, broken = true;

  /// An error, with another try unless what was asked for is [gone].
  const Blank.failed(this.text, {super.key, required bool gone, required VoidCallback again}) : retry = gone ? null : again, broken = true;
  final String text;
  final VoidCallback? retry;
  final bool broken;

  @override
  Widget build(BuildContext context) {
    if (broken) {
      // As high as the page, and it scrolls where there is little room for it.
      final nothing = Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
        child: Nothing.failed(text, again: retry),
      );
      return LayoutBuilder(
        builder: (_, box) => box.hasBoundedHeight
            ? CustomScrollView(primary: false, slivers: [SliverFillRemaining(hasScrollBody: false, child: nothing)])
            : nothing,
      );
    }
    return Center(
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.4),
        ),
      ),
    );
  }
}

/// What stands on a page, or in its place, when there is nothing to show: a cricket ground with the words on a board, one
/// sentence, and the way on if there is one. At the end of a [Coast], a [SandList] or an [EmptyList] it takes all the room
/// that is left.
class Nothing extends StatelessWidget {
  const Nothing(this.title, this.text, {super.key, this.trophy = false, this.broken = false, this.button, this.go, this.second});

  /// In place of what did not load or, without [again], is not there.
  const Nothing.failed(String this.text, {super.key, VoidCallback? again})
    : title = again == null ? 'This page cannot be shown' : 'This did not load',
      trophy = false,
      broken = true,
      button = again == null ? null : 'Try again',
      go = again,
      second = null;
  final String title;
  final String? text, button;
  final VoidCallback? go;

  /// Another way on, below the first.
  final (String, VoidCallback)? second;

  /// On the pitch: the cup where cups or champions would stand, the wicket thrown down where something is wrong or off, and
  /// else a wicket that waits.
  final bool trophy, broken;

  @override
  Widget build(BuildContext context) {
    final board = DecoratedBox(
      decoration: SandCard.ground,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: big(26, color: Shade.ink),
            ),
            if (text != null) ...[
              const SizedBox(height: 6),
              Text(text!, textAlign: TextAlign.center, style: sandText.copyWith(fontSize: 15.5)),
            ],
            if (button != null) ...[
              const SizedBox(height: 14),
              Give(
                FilledButton(
                  onPressed: go,
                  child: Text(button!, textAlign: TextAlign.center),
                ),
              ),
            ],
            if (second case (final label, final other)?) ...[
              const SizedBox(height: 10),
              Give(
                FilledButton(
                  style: secondOnSand,
                  onPressed: other,
                  child: Text(label, textAlign: TextAlign.center),
                ),
              ),
            ],
          ],
        ),
      ),
    );
    final wicket = Wicket(Turf.strip, down: broken);
    final leg = ColoredBox(color: Shade.box, child: SizedBox(width: 7, height: 26));
    return OnSand(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: RepaintBoundary(
            child: _GroundHeight(
              child: CustomPaint(
                painter: const _Green(),
                child: Align(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 34, 18, 52),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(width: double.infinity, child: board),
                        SizedBox(
                          width: 190,
                          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [leg, leg]),
                        ),
                        const SizedBox(height: 6),
                        CustomPaint(size: trophy ? const Size(150, 98) : wicket.box(100), painter: trophy ? const Trophy() : wicket),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The ground takes the room it is given, up to 1.6 times its width; only what stands on it makes it taller.
class _GroundHeight extends SingleChildRenderObjectWidget {
  const _GroundHeight({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderGroundHeight();
}

class _RenderGroundHeight extends RenderProxyBox {
  BoxConstraints _within(BoxConstraints given) {
    final wide = given.maxWidth;
    return given.enforce(BoxConstraints(maxHeight: max(wide * 1.6, child!.getMinIntrinsicHeight(wide))));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => child!.getDryLayout(_within(constraints));

  @override
  void performLayout() {
    child!.layout(_within(constraints), parentUsesSize: true);
    size = child!.size;
  }
}

/// A mown ground with its rope, and the pitch that comes nearer.
class _Green extends CustomPainter {
  const _Green();

  @override
  void paint(Canvas canvas, Size size) {
    RRect round(double inset) => RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(inset),
      Radius.elliptical(size.width * 0.46 - inset, min(size.height * 0.32, 150) - inset),
    );
    final wide = size.width / 8, middle = size.width / 2, top = size.height * 0.08, foot = size.height - 30;
    double half(double y) => size.width * (0.11 + 0.19 * (y - top) / (foot - top));
    canvas
      ..save()
      ..clipRRect(round(0))
      ..drawPaint(Paint()..color = Turf.grass);
    for (var i = 1; i < 8; i += 2) {
      canvas.drawRect(Rect.fromLTWH(i * wide, 0, wide, size.height), Paint()..color = Turf.mown);
    }
    canvas.drawPath(
      Path()
        ..moveTo(middle - half(top), top)
        ..lineTo(middle + half(top), top)
        ..lineTo(middle + half(foot), foot)
        ..lineTo(middle - half(foot), foot)
        ..close(),
      Paint()..color = Turf.strip,
    );
    final line = Paint()
      ..color = Shade.cream
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    final crease = foot - 16;
    canvas.drawLine(Offset(middle - half(crease), crease), Offset(middle + half(crease), crease), line);
    for (final rope in (Path()..addRRect(round(12))).computeMetrics()) {
      for (var at = 0.0; at < rope.length; at += 11) {
        canvas.drawPath(rope.extractPath(at, at + 6), line);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Green old) => false;
}

/// The trophy of the web's ui/Nothing.tsx, in a box of 160 by 104. Gold only on the dark of the cup: on sand it cannot be seen.
class Trophy extends CustomPainter {
  const Trophy() : gold = false, won = true;

  /// To stand on the dark, only its outline until it is [won].
  const Trophy.gold({this.won = true}) : gold = true;
  final bool gold, won;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = !gold
        ? Shade.ink
        : won
        ? Shade.gold
        : const Color(0xff857688);
    final line = Paint()
      ..color = ink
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
      ..drawOval(const Rect.fromLTRB(6, 88, 154, 102), Paint()..color = Shade.ink.withValues(alpha: 0.12))
      ..drawPath(handles, line)
      ..drawPath(cup, line);
    if (!won) {
      canvas.drawPath(cup, Paint()..color = Shade.box);
      return;
    }
    canvas
      ..drawPath(cup, Paint()..color = ink)
      ..drawLine(
        const Offset(66, 24),
        const Offset(94, 24),
        line
          ..color = gold ? Shade.sun : Shade.gold
          ..strokeWidth = 6,
      );
  }

  @override
  bool shouldRepaint(Trophy old) => old.gold != gold || old.won != won;
}

/// The pale shapes of what a page is about to show.
enum Pale {
  /// A name, and rows with a sign, two lines and a word at the end.
  list(54 + 24 + 5 * 60, 95),

  /// Names of columns, and rows with a name and figures.
  table(44 + 24 + 7 * 48, 79),

  /// Cards below each other, each with a button.
  cards(3 * 148 - 12, 102),

  /// One large card: two shirts under the sky, and the words below them.
  match(354, 118);

  const Pale(this.high, this.words);

  /// Without a given room, and where another shape follows.
  final double high;

  /// How far down the middle of what [Loading.says] is. The row or the button there is left out.
  final double words;

  /// Whether there is only room for a card with the words.
  static bool short(double room) => room < 130;

  double wordsIn(double room) => this != match && short(room) ? 38 : words;
}

/// What stands on a page while its answer is on the way, as [Nothing] does when there is none: the [shapes] of what comes, the
/// last down to the foot, and what is under way. It is only seen when the answer takes longer than [patience].
class Loading extends StatelessWidget {
  const Loading(this.says, this.shapes, {super.key, this.scene = 0, this.drawn}) : _kind = 0;

  /// Between other parts of a page, with the margins of that page. At the end of a [Coast] it takes the room that is left.
  const Loading.part(this.says, this.shapes, {super.key}) : scene = 0, drawn = null, _kind = 1;

  /// Rows of 60 without a ground of their own, for a card. It needs a given height.
  const Loading.rows(this.says, {super.key}) : shapes = const [Pale.list], scene = 0, drawn = null, _kind = 2;

  /// Empty where the scene has the [LoadingWords].
  final String says;
  final List<Pale> shapes;

  /// How high the scene of the page is that comes above the sand, in pixels. A [Beach] leaves that room.
  final double scene;

  /// That scene in pale. Without it two shirts stand at the shore.
  final CustomPainter? drawn;
  final int _kind;

  static const patience = Duration(milliseconds: 300);

  @override
  Widget build(BuildContext context) {
    final rows = _kind == 2, light = Around.of(context).sand;
    final shown = Late(
      (context, beat) => Stack(
        children: [
          Positioned.fill(
            child: FadeTransition(
              opacity: beat.drive(_breath),
              child: RepaintBoundary(child: CustomPaint(painter: _Shapes(shapes, rows, light, says.isNotEmpty))),
            ),
          ),
          if (says.isNotEmpty) CustomSingleChildLayout(delegate: _Place(rows ? null : shapes.first), child: LoadingWords(says, beat)),
        ],
      ),
    );
    if (rows) return shown;
    final high = shapes.fold(-_Shapes.gap, (n, s) => n + s.high + _Shapes.gap);
    return Padding(
      padding: _kind == 1 ? EdgeInsets.zero : EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 150),
        child: LimitedBox(maxHeight: high, child: shown),
      ),
    );
  }

  static final _breath = TweenSequence([
    for (final (from, to) in const [(1.0, 0.7), (0.7, 1.0)])
      TweenSequenceItem(
        tween: Tween(begin: from, end: to).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      ),
  ]);
}

/// What is under way, with the balls of an over that go by with the [beat] of a [Late].
class LoadingWords extends StatelessWidget {
  const LoadingWords(this.says, this.beat, {super.key});
  final String says;
  final Animation<double> beat;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Theme.of(context).brightness == Brightness.light ? Shade.box : Shade.dark2,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          // Large words need their room.
          if (!largeText(context)) CustomPaint(size: const Size(56, 6), painter: _Over(beat)),
          Flexible(
            child: Semantics(
              liveRegion: true,
              child: Text(
                says,
                textAlign: TextAlign.center,
                textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6),
                style: const TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w600, color: Shade.cream),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Puts the words of a [Loading] at the place its [first] shape has for them, or higher where there is little room.
class _Place extends SingleChildLayoutDelegate {
  const _Place(this.first);

  /// Null for the rows in a card.
  final Pale? first;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints box) => BoxConstraints(maxWidth: max(0, box.maxWidth - 32));

  @override
  Offset getPositionForChild(Size size, Size words) {
    final top = (first?.wordsIn(size.height) ?? 30) - 19;
    return Offset((size.width - words.width) / 2, max(0, min(top, size.height - words.height - 4)));
  }

  @override
  bool shouldRelayout(_Place old) => old.first != first;
}

/// What is [drawn] in pale where the scene of a page comes, or two sides at the shore: in the room that a [Beach] leaves for a
/// [Loading].
class LoadingScene extends StatelessWidget {
  const LoadingScene(this.high, {super.key, this.drawn, this.afloat = false});
  final double high;
  final CustomPainter? drawn;

  /// On the sea instead of the far shore.
  final bool afloat;

  /// Lower than this there is no scene, only what stands above the sand.
  static const least = 100.0;

  @override
  Widget build(BuildContext context) => Late(
    (_, _) => RepaintBoundary(
      child: CustomPaint(
        size: Size.fromHeight(high),
        painter: drawn ?? (afloat ? null : FarShore(Offset(195, high - 56), 54)),
        foregroundPainter: drawn == null ? _Sides(afloat ? const Color(0x52fffaf0) : paleInk) : null,
      ),
    ),
  );
}

/// Waits before it shows what it builds, unless the page was loading already.
class Late extends StatefulWidget {
  const Late(this.builder, {super.key});
  final Widget Function(BuildContext context, Animation<double> beat) builder;

  @override
  State<Late> createState() => _LateState();
}

class _LateState extends State<Late> with TickerProviderStateMixin {
  late final _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 200));
  late final _beat = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));
  Timer? _wait;

  /// The frame in which one that was seen went away. The next step of the same page, which takes its place in that frame, goes
  /// on without a gap.
  static Duration? _left;

  @override
  void initState() {
    super.initState();
    if (_left == SchedulerBinding.instance.currentSystemFrameTimeStamp) {
      _in.value = 1;
      _show();
    } else {
      _wait = Timer(Loading.patience, _show);
    }
  }

  void _show() {
    if (Motion.still) {
      _in.value = 1;
      return;
    }
    _in.forward().ignore();
    _beat.repeat().ignore();
  }

  @override
  void deactivate() {
    if (_in.value > 0) _left = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    super.deactivate();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _in.dispose();
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(opacity: _in, child: widget.builder(context, _beat));
}

/// Six balls that fill in like an over, twice in a [beat].
class _Over extends CustomPainter {
  _Over(this.beat) : super(repaint: beat);
  final Animation<double> beat;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < 6; i++) {
      final on = (beat.value * 2 % 1) * 7 >= i + 1;
      canvas.drawCircle(Offset(3 + i * 10, 3), 3, Paint()..color = on ? Shade.gold : const Color(0x59f6d38a));
    }
  }

  @override
  bool shouldRepaint(_Over old) => false;
}

/// Of what is still on its way, under the sky.
Color get paleInk => Shade.ink.withValues(alpha: 0.28);

/// A shirt without a team, as [high] as a [Shirt] of that size.
void paleShirt(Canvas canvas, Offset at, double high, [Color? ink]) => canvas
  ..save()
  ..translate(at.dx, at.dy)
  ..scale(high / 310)
  ..translate(-14, -24)
  ..drawPath(_Back._body, Paint()..color = ink ?? paleInk)
  ..restore();

/// Two shirts without a team, where a scene has them.
class _Sides extends CustomPainter {
  const _Sides(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    const high = 112.0, wide = high * 272 / 310;
    for (final x in [18.0, size.width - 26 - wide]) {
      paleShirt(canvas, Offset(x, size.height - 2 - high), high, ink);
    }
  }

  @override
  bool shouldRepaint(_Sides old) => old.ink != ink;
}

class _Shapes extends CustomPainter {
  const _Shapes(this.shapes, this.bare, this.light, this.words);
  final List<Pale> shapes;

  /// Only rows, on the ground they are on.
  final bool bare, light;

  /// Something is said in the first shape.
  final bool words;

  static const gap = 16.0, _in = SandCard.margin;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    if (bare) return _rows(canvas, Offset.zero & size, words);
    var y = 0.0;
    for (final s in shapes) {
      final high = s == shapes.last ? size.height - y : s.high, room = Rect.fromLTWH(0, y, size.width, high), said = words && y == 0;
      if (high <= 0) return;
      switch (s) {
        case Pale.list || Pale.table when said && Pale.short(high):
          _card(canvas, room, 0);
        case Pale.list:
          _bar(canvas, 2, y + 25, 132, 16);
          _rows(canvas, _card(canvas, room, 54), said);
        case Pale.table:
          _bar(canvas, 2, y + 20, 104, 14);
          for (var i = 1; i < 4; i++) {
            _bar(canvas, size.width - _in - i * 50 + 12, y + 23, 38, 9);
          }
          _figures(canvas, _card(canvas, room, 44), said);
        case Pale.cards:
          for (var at = y; at == y || room.bottom - at > 76; at += 148) {
            final here = said && at == y, short = Pale.short(room.bottom - at);
            _card(canvas, Rect.fromLTRB(0, at, size.width, min(at + 136, max(at + min(76, size.height), room.bottom))), 0);
            if (!here || !short) _row(canvas, Rect.fromLTRB(_in, at + 8, size.width - _in, at + 68), true);
            if (!here && !short) _bar(canvas, _in, at + 82, size.width - 2 * _in, 40, 13);
          }
        case Pale.match:
          _match(canvas, Rect.fromLTWH(0, y, size.width, s.high));
      }
      y += high + gap;
    }
  }

  Paint get _pale => Paint()..color = light ? Shade.line : const Color(0x29fffaf0);

  void _bar(Canvas canvas, double x, double y, double wide, double high, [double round = 5]) =>
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, wide, high), Radius.circular(round)), _pale);

  /// The ground of what stands [below] the names, and what it covers.
  Rect _card(Canvas canvas, Rect room, double below) {
    final card = Rect.fromLTRB(room.left, room.top + below, room.right, max(room.bottom, room.top + below));
    canvas.drawRRect(RRect.fromRectAndRadius(card, const Radius.circular(18)), Paint()..color = light ? SandCard.ground.color! : Shade.box);
    return card;
  }

  void _line(Canvas canvas, Rect room, double y) =>
      canvas.drawRect(Rect.fromLTWH(room.left, y - 1.5, room.width, 1.5), Paint()..color = light ? Shade.line : const Color(0x1ffffaf0));

  /// As many rows as [card] has room for. The first gives its place to the words when they are [said] there.
  void _rows(Canvas canvas, Rect card, bool said) {
    final room = bare ? card : card.deflate(_in), many = room.height ~/ 60;
    for (var i = 0; i < many; i++) {
      final row = Rect.fromLTWH(room.left, room.top + i * 60, room.width, 60);
      if (i > 0 || !said) _row(canvas, row, i.isEven);
      if (i < many - 1) _line(canvas, room, row.bottom);
    }
  }

  void _row(Canvas canvas, Rect row, bool even) {
    canvas.drawCircle(Offset(row.left + 18, row.top + 29), 18, _pale);
    _bar(canvas, row.left + 48, row.top + 15, row.width * (even ? 0.42 : 0.33), 13);
    _bar(canvas, row.left + 48, row.top + 35, row.width * (even ? 0.26 : 0.36), 10);
    _bar(canvas, row.right - 48, row.top + 23, 48, 13);
  }

  void _figures(Canvas canvas, Rect card, bool said) {
    final room = card.deflate(_in), many = room.height ~/ 48;
    for (var i = 0; i < many; i++) {
      final y = room.top + i * 48;
      if (i > 0 || !said) {
        _bar(canvas, room.left, y + 16, room.width * (i.isEven ? 0.4 : 0.31), 13);
        for (var k = 1; k < 4; k++) {
          _bar(canvas, room.right - k * 50 + 20, y + 17, 30, 12);
        }
      }
      if (i < many - 1) _line(canvas, room, y + 48);
    }
  }

  void _match(Canvas canvas, Rect room) {
    final sky = Shade.night ? Shade.sky : const [Color(0xfff08a4e), Color(0xfff9c77e), Color(0xfffbe3b0)];
    final horizon = room.top + 154, foot = room.top + 224, middle = room.center.dx;
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(room, const Radius.circular(18)))
      ..drawRect(room, Paint()..color = Shade.box)
      ..drawRect(
        Rect.fromLTRB(room.left, room.top, room.right, horizon),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: sky,
            stops: [0, 0.6, 1],
          ).createShader(Rect.fromLTRB(room.left, room.top, room.right, horizon)),
      )
      ..drawRect(
        Rect.fromLTRB(room.left, horizon, room.right, foot),
        Paint()..color = Shade.night ? const Color(0xff2b2334) : const Color(0xffe3b974),
      );
    for (final x in [middle - 124, middle + 14]) {
      paleShirt(canvas, Offset(x, room.top + 52), 132);
    }
    canvas.restore();
    final bar = Paint()..color = const Color(0x29fffaf0);
    for (final (wide, y, high) in const [(0.52, 246.0, 20.0), (0.74, 282.0, 12.0), (0.6, 306.0, 12.0)]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(room.left + 16, room.top + y, room.width * wide, high), const Radius.circular(5)),
        bar,
      );
    }
  }

  @override
  bool shouldRepaint(_Shapes old) => old.light != light || old.bare != bare || old.words != words || !listEquals(old.shapes, shapes);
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
          padding: padding.copyWith(top: rows.isEmpty ? 0 : 12),
          child: nothing,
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
    final wide = largeText(context) && columns > 2 ? 2 : columns, alone = wide == 2 && cells.length.isOdd;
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

/// Words that are never cut: where [lines] are not enough for them they get smaller, and at last take one more.
class Whole extends StatelessWidget {
  const Whole(this.text, {super.key, this.lines = 1, this.style, this.semanticsLabel});
  final String text;
  final int lines;
  final TextStyle? style;
  final String? semanticsLabel;

  static const _least = 0.7;

  @override
  Widget build(BuildContext context) {
    final whole = DefaultTextStyle.of(context).style.merge(style), size = whole.fontSize ?? 14;
    final scaler = MediaQuery.textScalerOf(context), direction = Directionality.of(context);
    T measure<T>(double scale, double width, int? lines, T Function(TextPainter) read) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: whole.copyWith(fontSize: size * scale),
        ),
        maxLines: lines,
        textScaler: scaler,
        textDirection: direction,
      )..layout(maxWidth: width);
      final said = read(painter);
      painter.dispose();
      return said;
    }

    double scaleIn(double width) {
      var scale = 1.0;
      while (scale > _least && measure(scale, width, lines, (p) => p.didExceedMaxLines)) {
        scale -= 0.05;
      }
      return scale;
    }

    return _Measured(
      (width) => measure(scaleIn(width), width, null, (p) => p.size),
      child: LayoutBuilder(
        builder: (_, box) => Text(
          text,
          semanticsLabel: semanticsLabel,
          style: whole.copyWith(fontSize: size * scaleIn(box.maxWidth)),
        ),
      ),
    );
  }
}

/// Answers how large its child will be, which a [LayoutBuilder] cannot say beforehand.
class _Measured extends SingleChildRenderObjectWidget {
  const _Measured(this.sizeIn, {super.child});
  final Size Function(double width) sizeIn;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMeasured(sizeIn);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasured renderObject) => renderObject.sizeIn = sizeIn;
}

class _RenderMeasured extends RenderProxyBox {
  _RenderMeasured(this._sizeIn);
  Size Function(double width) _sizeIn;
  set sizeIn(Size Function(double width) now) {
    _sizeIn = now;
    markNeedsLayout();
  }

  @override
  double computeMinIntrinsicWidth(double height) => 0;
  @override
  double computeMaxIntrinsicWidth(double height) => _sizeIn(double.infinity).width;
  @override
  double computeMinIntrinsicHeight(double width) => _sizeIn(width).height;
  @override
  double computeMaxIntrinsicHeight(double width) => _sizeIn(width).height;
  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.constrain(_sizeIn(constraints.maxWidth));
}
