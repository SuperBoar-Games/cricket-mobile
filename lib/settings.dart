/// The settings kept on this phone, the account with signing out, and which messages may come here.
library;

import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'account.dart';
import 'ball_view.dart';
import 'licences.dart';
import 'map.dart';
import 'motion.dart';
import 'scene.dart';
import 'sea.dart';
import 'session.dart';
import 'sounds.dart';
import 'update.dart';
import 'widgets.dart';
import 'world.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  /// Turned on, a group lets one of its sounds be heard. The waves have no single one.
  static const _samples = {SoundGroup.menus: Sound.message, SoundGroup.matches: Sound.six};

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context), heard = session.settings['sound']!;
    Widget row(String key, String title, {String? about, bool may = true, bool last = false, Sound? sample}) => SandSwitch(
      title,
      session.settings[key]!,
      may
          ? (value) {
              session.set(key, value);
              if (value && sample != null) session.play(sample.name);
            }
          : null,
      about: about,
      last: last,
    );
    final cards = [
      SandCard(picture: const _HomeSea(), [
        row('sea', 'Moving sea', about: 'Waves and floating islands on Home', last: scene3d == null),
        if (scene3d != null) row('match3d', '3D match', about: 'Turn it off on an older phone or to save battery', last: true),
      ]),
      SandCard([
        SandTitle('Sound', on: heard, change: (on) => session.set('sound', on)),
        for (final g in SoundGroup.values) row(g.setting, g.title, may: heard, sample: _samples[g]),
        row('vibration', 'Vibration', about: 'When you are outbid or buy a player', last: true),
      ]),
      SandCard([
        SandTitle(session.user?.name ?? ''),
        SandRow('Your account', about: 'Name, password and devices', onTap: () => open<void>(context, const AccountPage())),
        SandRow('Licences', onTap: () => open<void>(context, const LicencesPage()), last: true),
        const SizedBox(height: 8),
        Go('Sign out', () async {
          Navigator.popUntil(context, (route) => route.isFirst);
          await session.signOut();
        }, primary: false),
      ]),
    ];
    return ScenePage(
      title: 'Settings',
      actions: const [],
      body: SandList('settings', [
        if (MediaQuery.sizeOf(context).width >= 700 && !largeText(context))
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [for (final c in cards) Expanded(child: c)],
            ),
          )
        else
          ...cards,
        const Notices(),
        if (Updates.on) const SandCard([UpdatesPanel()]),
      ], gap: 14),
    );
  }
}

/// The sea of the home page in small. It moves and rests as that one does.
class _HomeSea extends StatefulWidget {
  const _HomeSea();

  @override
  State<_HomeSea> createState() => _HomeSeaState();
}

class _HomeSeaState extends State<_HomeSea> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_move);
  Duration _last = Duration.zero;

  void _move(Duration at) {
    tide.value += min(0.05, (at - _last).inMicroseconds / 1e6);
    _last = at;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Told of a change of the phone's setting.
    MediaQuery.disableAnimationsOf(context);
    final moves = Water.ready && !Motion.still && SessionScope.of(context).settings['sea']!;
    if (moves == _ticker.isActive) return;
    _last = Duration.zero;
    moves ? _ticker.start().ignore() : _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: SizedBox(
        height: 136,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xfff08a4e), Color(0xfff9c77e), Color(0xfff7dca4), Color(0xff1f7389), Color(0xff155a75), Color(0xff0d3a56)],
              stops: [0, 0.34, 0.42, 0.42, 0.7, 1],
            ),
          ),
          child: CustomPaint(
            painter: _Ripples(),
            child: const Units(0.85, child: Center(child: FriendlyIsland(sampleTeams))),
          ),
        ),
      ),
    ),
  );
}

/// Rows of small waves that drift by.
class _Ripples extends CustomPainter {
  _Ripples() : super(repaint: tide);

  static const _apart = 120.0;
  static final _wave = Path()
    ..quadraticBezierTo(15, -9, 30, 0)
    ..quadraticBezierTo(45, 9, 60, 0);
  static final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 1.5
    ..color = const Color(0x73cfe3ec);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    for (final (i, y) in const [0.56, 0.76, 0.93].indexed) {
      for (var x = (tide.value * 17 + i * 60) % _apart - _apart; x < size.width; x += _apart) {
        canvas
          ..save()
          ..translate(x, size.height * y)
          ..drawPath(_wave, _line)
          ..restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Ripples old) => false;
}
