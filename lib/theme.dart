/// The game's sports colours and readable type, and how money is written.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'kit.dart';

const appName = 'GullySquare';

abstract final class Tone {
  static const bg = Color(0xff0d151c);
  static const onNight = Color(0xfff2f6f9);
  static const soft = Color(0xffb4c0c9);
  static const success = Color(0xff74cfae);
  static const warning = Color(0xffefb25c);
  static const danger = Color(0xffff8f98);
  static const dangerFill = Color(0xffb23a46);
}

/// The map palette, shared by the scenes and what is read on them. By [night] the same places lie under the moon: the sand is
/// dark and its words are light, and the dark boxes are lifted, so that they still stand out from it.
abstract final class Shade {
  /// Set by the look that is chosen in the settings (look.dart), which then builds every page again.
  static bool night = false;
  static Color _of(int day, int dark) => Color(night ? dark : day);

  /// Words on gold and on the sun, the same by day and night, and cream ones on every dark box.
  static const dark = Color(0xff2f2531), cream = Color(0xfffffaf0), onSea = Color(0xffcfe3ec);
  static const gold = Color(0xfff6d38a), accent = gold, softOnSun = Color(0xff5a4753);

  /// The dark boxes, and their second buttons.
  static Color get box => _of(0xff2f2531, 0xff43374d);
  static Color get dark2 => _of(0xff4b404d, 0xff5b4e66);

  /// Words on the sky and the sand, softer ones, and the tint that sets something apart there.
  static Color get ink => _of(0xff2f2531, 0xfff6efe2);
  static Color get onSand => _of(0xff5a4753, 0xffc6b9c6);
  static Color get line => _of(0x242f2531, 0x24fff4e1);

  /// What is chosen on sand, and the words on it.
  static Color get pick => _of(0xff2f2531, 0xfff6d38a);
  static Color get pickInk => _of(0xfffffaf0, 0xff2f2531);
  static Color get pickSoft => _of(0xffcfe3ec, 0xff5a4753);

  static Color get sand => _of(0xffe5d3b0, 0xff1a1621);
  static Color get card => _of(0xfff5ead2, 0xff292231);
  static Color get field => _of(0xfffbe9c0, 0xff352c3f);

  /// A card that lies over others, one that has not been seen before, and what went wrong.
  static Color get paper => _of(0xfffffaf0, 0xff3a3144);
  static Color get fresh => _of(0xfff7dfa9, 0xff4a3b30);
  static Color get wrong => _of(0xff8f1d2c, 0xffffb3b8);

  static List<Color> get sky => night
      ? const [Color(0xff14122a), Color(0xff352650), Color(0xff5a3a5e)]
      : const [Color(0xfff08a4e), Color(0xfff9c77e), Color(0xfff7dca4)];
  static List<Color> get seas => night
      ? const [Color(0xff114558), Color(0xff0c3348), Color(0xff081f31)]
      : const [Color(0xff1f7389), Color(0xff155a75), Color(0xff0d3a56)];
  static Color get sea => _of(0xff124f69, 0xff0c3348);

  /// The line of the surf.
  static Color get foam => _of(0xfffffaf0, 0xff93a9bb);

  /// The sun or the moon, and the hills before it, which hide it.
  static Color get sun => _of(0xfffff1c9, 0xffd3cce2);
  static Color get hills => _of(0xffdc9462, 0xff1c1630);
  static Color get rock => _of(0xff7a3a55, 0xff643046);
  static Color get rockSide => _of(0xff54284a, 0xff45213d);
  static Color get snow => _of(0xfffff4e0, 0xffd1c8b8);
}

/// What a cup, a team or a match takes on from its jersey: a surface that carries white and [Tone.soft] text at 4.5:1 or
/// better, and a darker one for the far end of it.
typedef TeamColours = ({Color deep, Color far});

final _teamColours = <String, TeamColours>{};

TeamColours teamColours(String jersey) => switch (jerseys[jersey]) {
  null => (deep: Shade.dark2, far: Shade.box),
  final known => _teamColours[jersey] ??= _mix(known),
};

TeamColours _mix(Jersey jersey) {
  final base = HSLColor.fromColor(Color(jersey.base)), trim = HSLColor.fromColor(Color(jersey.trim));
  // A white or grey shirt says nothing when it is darkened: its trim does.
  double vivid(HSLColor c) => c.saturation * (1 - (2 * c.lightness - 1).abs());
  final from = vivid(base) < 0.2 && vivid(trim) > vivid(base) ? trim : base;
  var c = from.withSaturation(min(from.saturation, 0.75)).withLightness(max(0.16, min(from.lightness, 0.4)));
  while (contrast(Tone.soft, c.toColor()) < 4.5) {
    c = c.withLightness(c.lightness - 0.01);
  }
  return (deep: c.toColor(), far: c.withLightness(c.lightness * 0.55).toColor());
}

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

/// How far a cup is, in the words and the colour every page uses for it.
const stageOf = {
  'open': ('Registration open', Tone.success),
  'auction': ('Auction', Tone.warning),
  'trading': ('Trading', Shade.gold),
  'signing': ('Signing off squads', Shade.gold),
  'league': ('League', Shade.gold),
  'playoffs': ('Playoffs', Tone.warning),
  'finished': ('Finished', Shade.onSea),
};

const display = 'InstrumentSans';
// Instrument Sans has no rupee sign.
const _fallback = ['RobotoCondensed'];

TextStyle big(double size, {Color? color, double height = 1.15}) => TextStyle(
  fontFamily: display,
  fontFamilyFallback: _fallback,
  fontWeight: FontWeight.w700,
  fontSize: size,
  height: height,
  color: color,
  fontFeatures: const [FontFeature.tabularFigures()],
);

const small = TextStyle(fontSize: 14, color: Shade.onSea, height: 1.4);
const tiny = TextStyle(fontSize: 13, color: Shade.onSea, height: 1.35, fontWeight: FontWeight.w500);
const bold = TextStyle(fontWeight: FontWeight.w600);
const figures = TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]);

final _shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
const _label = TextStyle(fontFamily: 'InstrumentSans', fontFamilyFallback: _fallback, fontWeight: FontWeight.w600, fontSize: 16);

/// Lies under the name of the section shown, and moves with the finger between two.
class Pill extends Decoration {
  const Pill([this.color = Shade.accent, this.radius = 8, this.inside = const EdgeInsets.symmetric(vertical: 4, horizontal: 2)]);
  final Color color;
  final double radius;
  final EdgeInsets inside;
  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _PillPainter(this);
}

class _PillPainter extends BoxPainter {
  _PillPainter(this.pill);
  final Pill pill;
  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) => canvas.drawRRect(
    RRect.fromRectAndRadius(pill.inside.deflateRect(offset & configuration.size!), Radius.circular(pill.radius)),
    Paint()..color = pill.color,
  );
}

/// For every button beside the main one.
ButtonStyle get quiet => FilledButton.styleFrom(backgroundColor: Shade.dark2, foregroundColor: Shade.cream);

/// What parts take from a page that is not dark, where the theme has no place for it: the button beside the main one, and
/// the ground of a list that drops down.
class Around extends ThemeExtension<Around> {
  const Around({required this.second, required this.menu, this.sand = false});
  final ButtonStyle second;
  final Color menu;

  /// Whether this is the sand, where a card is lighter than the dark boxes.
  final bool sand;

  static Around get _dark => Around(second: quiet, menu: Shade.dark2);
  static Around of(BuildContext context) => Theme.of(context).extension<Around>() ?? _dark;

  @override
  Around copyWith({ButtonStyle? second, Color? menu}) => Around(second: second ?? this.second, menu: menu ?? this.menu, sand: sand);
  @override
  Around lerp(Around? other, double t) => t < 0.5 ? this : other ?? this;
}

/// Switches use the page's selected colour and contrasting thumb. Off, their [track] and [edge] remain visible.
SwitchThemeData switches(
  Color track,
  Color edge,
  Color thumb, {
  Color active = Shade.accent,
  Color onInk = Shade.dark,
  Color onEdge = Shade.accent,
}) {
  final on = WidgetState.selected & ~WidgetState.disabled, off = ~WidgetState.selected & ~WidgetState.disabled;
  return SwitchThemeData(
    trackColor: WidgetStateProperty<Color?>.fromMap({on: active, off: track}),
    trackOutlineColor: WidgetStateProperty<Color?>.fromMap({on: onEdge, off: edge}),
    thumbColor: WidgetStateProperty<Color?>.fromMap({on: onInk, off: thumb}),
  );
}

/// Material's controls in the game's look, for one ground: [on] and [onInk] are what is chosen and what stands on it, [ink] is
/// the colour of the words there, and [menu] that of the fields.
ThemeData dressed(ThemeData theme, {required Color on, required Color onInk, required Color ink, required Color menu}) {
  // All kinds follow one rule: what is empty has the ground and the edge of a field, what is chosen is filled with [on].
  final line = Color.lerp(menu, ink, 0.56)!;
  final light = ink == Shade.dark, track = ink.withValues(alpha: light ? 0.22 : 0.24);
  final focus = WidgetStateProperty.resolveWith<Color?>((s) => s.contains(WidgetState.focused) ? ink.withValues(alpha: 0.16) : null);
  // Around the button, with a gap, so that it shows on every colour. Only for a keyboard: fingers need none.
  final ring = WidgetStateProperty.resolveWith<BorderSide?>(
    (s) => s.contains(WidgetState.focused) && FocusManager.instance.highlightMode == FocusHighlightMode.traditional
        ? BorderSide(color: ink, width: 2, strokeAlign: 3)
        : null,
  );
  return theme.copyWith(
    focusColor: ink.withValues(alpha: 0.16),
    textSelectionTheme: TextSelectionThemeData(cursorColor: on, selectionHandleColor: on, selectionColor: on.withValues(alpha: 0.3)),
    inputDecorationTheme: theme.inputDecorationTheme.copyWith(
      fillColor: menu,
      enabledBorder: OutlineInputBorder(
        borderRadius: fieldCorners,
        borderSide: BorderSide(color: line, width: 2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: fieldCorners,
        borderSide: BorderSide(color: on, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: (theme.filledButtonTheme.style ?? const ButtonStyle()).copyWith(
        side: ring,
        foregroundBuilder: (_, _, child) => DefaultTextStyle.merge(textAlign: TextAlign.center, child: child!),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: (theme.textButtonTheme.style ?? const ButtonStyle()).copyWith(side: ring)),
    iconButtonTheme: IconButtonThemeData(style: ButtonStyle(side: ring)),
    // Only in [Tick], which enlarges it from 18 to 24: 7 round and an edge of 2 there.
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.fromMap({WidgetState.selected: on, WidgetState.any: menu}),
      checkColor: WidgetStatePropertyAll(onInk),
      overlayColor: focus,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7 * 0.75)),
      side: WidgetStateBorderSide.resolveWith((s) => BorderSide(color: s.contains(WidgetState.selected) ? on : line, width: 1.5)),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 6,
      activeTrackColor: on,
      inactiveTrackColor: track,
      activeTickMarkColor: onInk,
      inactiveTickMarkColor: ink.withValues(alpha: 0.6),
      tickMarkShape: const RoundSliderTickMarkShape(tickMarkRadius: 1.5),
      thumbShape: _Knob(on, onInk),
      overlayColor: ink.withValues(alpha: 0.12),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: on,
      linearTrackColor: track,
      linearMinHeight: 8,
      borderRadius: BorderRadius.circular(4),
      circularTrackColor: track,
      strokeCap: StrokeCap.round,
    ),
    switchTheme: switches(menu, line, line, active: on, onInk: onInk, onEdge: on),
    chipTheme: theme.chipTheme.copyWith(
      side: WidgetStateBorderSide.resolveWith((s) => BorderSide(color: s.contains(WidgetState.selected) ? on : line, width: 2)),
      backgroundColor: menu,
      selectedColor: on,
      labelStyle: _label.copyWith(
        fontSize: 14,
        color: WidgetStateColor.fromMap({WidgetState.selected: light ? Shade.cream : onInk, WidgetState.any: ink}),
      ),
    ),
    snackBarTheme: theme.snackBarTheme.copyWith(backgroundColor: light ? Shade.box : Shade.dark2),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: on, borderRadius: BorderRadius.circular(8)),
      textStyle: _label.copyWith(fontSize: 14, color: light ? Shade.cream : onInk),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(ink.withValues(alpha: light ? 0.45 : 0.38)),
      thickness: const WidgetStatePropertyAll(4),
      radius: const Radius.circular(2),
      crossAxisMargin: 3,
    ),
  );
}

/// The knob of a slider: 24 wide, its edge as wide as the ball of a pen.
class _Knob extends SliderComponentShape {
  const _Knob(this.edge, this.middle);
  final Color edge, middle;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size.square(24);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) => context.canvas
    ..drawCircle(center, 12, Paint()..color = edge)
    ..drawCircle(center, 8, Paint()..color = middle);
}

/// The corners of a field, and of the list that drops from one.
const fieldCorners = BorderRadius.all(Radius.circular(13));

/// Lower than others: the foot of the calendar is 52 high.
final _golden = TextButton.styleFrom(
  backgroundColor: Shade.gold,
  foregroundColor: Shade.dark,
  minimumSize: const Size(64, 36),
  padding: EdgeInsets.zero,
);
WidgetStateColor get _chosen => WidgetStateColor.fromMap({WidgetState.selected: Shade.gold, WidgetState.any: Shade.dark2});
const _onChosen = WidgetStateColor.fromMap({WidgetState.selected: Shade.dark, WidgetState.any: Shade.cream});

final _themes = <bool, ThemeData>{};
ThemeData get theme => _themes[Shade.night] ??= dressed(_plain, on: Shade.accent, onInk: Shade.dark, ink: Shade.cream, menu: Shade.dark2);

ThemeData get _plain => ThemeData(
  switchTheme: switches(Shade.dark2, const Color(0xffb3a5b6), Shade.cream),
  // What asks for something over a page is always dark, as a sheet is.
  dialogTheme: DialogThemeData(
    backgroundColor: Shade.box,
    barrierColor: const Color(0x99000000),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    titleTextStyle: big(22, color: Shade.cream),
    contentTextStyle: const TextStyle(
      fontFamily: 'InstrumentSans',
      fontFamilyFallback: _fallback,
      fontSize: 16,
      height: 1.4,
      color: Shade.onSea,
    ),
  ),
  datePickerTheme: DatePickerThemeData(
    backgroundColor: Shade.box,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    headerForegroundColor: Shade.cream,
    headerHeadlineStyle: big(28),
    headerHelpStyle: _label.copyWith(fontSize: 14),
    dividerColor: Shade.dark2,
    subHeaderForegroundColor: Shade.cream,
    weekdayStyle: _label.copyWith(fontSize: 14, color: Shade.onSea),
    dayStyle: _label.copyWith(fontSize: 15),
    dayShape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
    todayBorder: const BorderSide(color: Shade.gold, width: 2),
    todayForegroundColor: const WidgetStateColor.fromMap({WidgetState.selected: Shade.dark, WidgetState.any: Shade.gold}),
    cancelButtonStyle: TextButton.styleFrom(foregroundColor: Shade.cream),
    confirmButtonStyle: _golden,
  ),
  timePickerTheme: TimePickerThemeData(
    backgroundColor: Shade.box,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    helpTextStyle: _label.copyWith(fontSize: 14, color: Shade.onSea),
    hourMinuteColor: _chosen,
    hourMinuteTextColor: _onChosen,
    hourMinuteTextStyle: big(48),
    hourMinuteShape: const RoundedRectangleBorder(borderRadius: fieldCorners),
    timeSelectorSeparatorColor: const WidgetStatePropertyAll(Shade.cream),
    dayPeriodColor: _chosen,
    dayPeriodTextColor: _onChosen,
    dayPeriodTextStyle: _label,
    dayPeriodBorderSide: BorderSide(color: Shade.dark2, width: 2),
    dayPeriodShape: const RoundedRectangleBorder(borderRadius: fieldCorners),
    dialBackgroundColor: Shade.dark2,
    dialHandColor: Shade.gold,
    dialTextColor: _onChosen,
    dialTextStyle: _label,
    entryModeIconColor: Shade.cream,
    cancelButtonStyle: TextButton.styleFrom(foregroundColor: Shade.cream),
    confirmButtonStyle: _golden,
  ),
  brightness: Brightness.dark,
  fontFamily: 'InstrumentSans',
  fontFamilyFallback: _fallback,
  textTheme: const TextTheme(
    // What is typed into a field, as in a [Pick].
    bodyLarge: TextStyle(letterSpacing: 0, height: 1.5, fontWeight: FontWeight.w500),
    bodyMedium: TextStyle(letterSpacing: 0, height: 1.45),
    bodySmall: TextStyle(height: 1.4),
  ),
  scaffoldBackgroundColor: Shade.box,
  colorScheme: ColorScheme.dark(
    primary: Shade.accent,
    onPrimary: Shade.dark,
    secondary: Shade.accent,
    onSecondary: Shade.dark,
    surface: Shade.box,
    onSurface: Shade.cream,
    onSurfaceVariant: Shade.onSea,
    outline: Color(0xffb3a5b6),
    outlineVariant: Shade.dark2,
    error: Tone.danger,
    onError: Shade.dark,
  ),
  splashFactory: NoSplash.splashFactory,
  highlightColor: Shade.cream.withValues(alpha: 0.08),
  dividerTheme: DividerThemeData(color: Shade.dark2, space: 1, thickness: 1),
  appBarTheme: AppBarTheme(
    backgroundColor: Shade.box,
    scrolledUnderElevation: 0,
    titleSpacing: 0,
    centerTitle: false,
    titleTextStyle: big(20, color: Shade.cream),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      shape: _shape,
      textStyle: _label,
      disabledBackgroundColor: Shade.dark2.withValues(alpha: 0.6),
      disabledForegroundColor: Shade.onSea,
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(minimumSize: const Size(48, 48), shape: _shape, textStyle: _label),
  ),
  inputDecorationTheme: InputDecorationThemeData(
    filled: true,
    hintStyle: const TextStyle(color: Shade.onSea, fontWeight: FontWeight.w400),
    helperStyle: const TextStyle(fontSize: 13, height: 1.4),
    errorStyle: const TextStyle(fontSize: 13, height: 1.4),
    helperMaxLines: 3,
    errorMaxLines: 3,
    border: const OutlineInputBorder(borderRadius: fieldCorners, borderSide: BorderSide.none),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
  ),
  tabBarTheme: TabBarThemeData(
    indicator: const Pill(),
    indicatorSize: TabBarIndicatorSize.tab,
    dividerHeight: 0,
    labelColor: Shade.dark,
    unselectedLabelColor: Shade.cream,
    labelStyle: _label.copyWith(fontSize: 14),
    unselectedLabelStyle: _label.copyWith(fontSize: 14),
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
  ),
  chipTheme: const ChipThemeData(
    showCheckmark: false,
    side: BorderSide.none,
    shape: StadiumBorder(),
    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
  ),
  snackBarTheme: const SnackBarThemeData(
    contentTextStyle: TextStyle(color: Shade.cream, fontFamily: 'InstrumentSans', fontFamilyFallback: _fallback, fontSize: 14),
    actionTextColor: Shade.gold,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(18))),
    insetPadding: EdgeInsets.fromLTRB(12, 6, 12, 8),
    behavior: SnackBarBehavior.floating,
  ),
);

/// Money is in lakh.
String money(int lakh) => _amount(lakh, 'lakh', 'crore');
String shortMoney(int lakh) => _amount(lakh, 'L', 'Cr');

String _amount(int lakh, String small, String large) {
  if (lakh == 0) return '₹0';
  if (lakh < 100) return '₹$lakh $small';
  final text = (lakh / 100).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  return '₹$text $large';
}
