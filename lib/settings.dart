/// The settings kept on this phone, the account with signing out, and which messages may come here.
library;

import 'package:material_ui/material_ui.dart';

import 'account.dart';
import 'commentary_auditions.dart';
import 'ball_view.dart';
import 'licences.dart';
import 'look.dart';
import 'map.dart';
import 'scene.dart';
import 'sections.dart';
import 'sea.dart';
import 'session.dart';
import 'sounds.dart';
import 'stumps.dart';
import 'theme.dart';
import 'update.dart';
import 'widgets.dart';
import 'world.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, this.updates = false});

  /// Whether the updates come first, for who was led to them.
  final bool updates;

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
    final wide = MediaQuery.sizeOf(context).width >= 700 && !largeText(context);
    final parts = [
      for (final (title, card) in [
        (
          'Display',
          SandCard(picture: const _HomeSea(), [
            Padding(
              padding: const EdgeInsets.fromLTRB(SandCard.margin, 10, SandCard.margin, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  const Text('Look', style: TextStyle(fontSize: 16)),
                  Segments([for (final l in Look.values) l.label], {session.look.index}, (i) => session.choose(Look.values[i])),
                ],
              ),
            ),
            row('sea', 'Moving sea', about: 'Waves and floating islands on Home', last: scene3d == null),
            if (scene3d != null) row('match3d', '3D match', about: 'Turn it off on an older phone or to save battery', last: true),
          ]),
        ),
        (
          'Sound',
          SandCard([
            row('sound', 'All sounds'),
            for (final g in SoundGroup.values) row(g.setting, g.title, may: heard, sample: _samples[g]),
            for (final entry in const {'voice': 'Commentary volume', 'ambience': 'Stadium ambience volume'}.entries)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.value),
                    Slider(value: session.audioLevels[entry.key]!, onChanged: (value) => session.setAudioLevel(entry.key, value)),
                  ],
                ),
              ),
            row('commentarySubtitles', 'Commentary subtitles'),
            row('commentaryExtended', 'Extended conversations'),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Pick<String>(
                session.settings['commentaryLight'] == true
                    ? 'light'
                    : session.settings['commentaryImmersive'] == true
                    ? 'immersive'
                    : 'standard',
                const {'light': 'Light', 'standard': 'Standard', 'immersive': 'Immersive'},
                (value) {
                  session.set('commentaryLight', value == 'light');
                  session.set('commentaryImmersive', value == 'immersive');
                },
                label: 'Commentary frequency',
              ),
            ),
            for (final entry in const {
              'aditya': 'Aditya Menon',
              'arvind': 'Arvind Deshpande',
              'karthik': 'Karthik Varma',
              'vikram': 'Vikram Rathore',
              'marcus': 'Marcus James',
              'oliver': 'Oliver Bennett',
            }.entries)
              SandSwitch(entry.value, session.settings['mute-${entry.key}'] != true, (value) => session.set('mute-${entry.key}', !value)),
            row('vibration', 'Vibration', about: 'When you are outbid or buy a player', last: true),
          ]),
        ),
        (
          session.user?.name ?? '',
          SandCard([
            SandRow(
              'Your account',
              about: 'What you have won, and your details',
              onTap: () => open<void>(context, const AccountPage()),
              last: true,
            ),
            const SizedBox(height: 8),
            Go('Sign out', () async {
              Navigator.popUntil(context, (route) => route.isFirst);
              await session.signOut();
            }, primary: false),
          ]),
        ),
      ])
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SandHead(title),
            if (wide) Expanded(child: card) else card,
          ],
        ),
    ];
    return ScenePage(
      title: 'Settings',
      actions: const [],
      body: SandList('settings', [
        if (Updates.on && updates) const UpdatesPanel(),
        if (wide)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [for (final p in parts) Expanded(child: p)],
            ),
          )
        else
          ...parts,
        const CommentaryAuditions(),
        const Notices(),
        if (Updates.on && !updates) const UpdatesPanel(),
        const SandHead('About'),
        const _About(),
      ]),
    );
  }
}

/// Whose game this is, its version, and whose work is in it.
class _About extends StatefulWidget {
  const _About();

  @override
  State<_About> createState() => _AboutState();
}

class _AboutState extends State<_About> {
  String? _version;

  @override
  void initState() {
    super.initState();
    context.session.about().then((about) {
      if (mounted) setState(() => _version = about?.app);
    }, onError: (_) {}).ignore();
  }

  @override
  Widget build(BuildContext context) => SandCard([
    SandRow(edition == Edition.dev ? '$appName Dev' : appName, about: 'A product of Superboar'),
    SandRow('Version', end: Text(_version ?? '', style: sandText)),
    SandRow('Licences', about: 'The work of others in the game', onTap: () => open<void>(context, const LicencesPage()), last: true),
    const SizedBox(height: 8),
    Text('© ${DateTime.now().year} Superboar Pvt Ltd. All rights reserved.', textAlign: TextAlign.center, style: sandText),
  ]);
}

/// The sea of the home page in small. It moves and rests as that one does.
class _HomeSea extends StatelessWidget {
  const _HomeSea();

  static const _scale = 0.85;

  static Places _places(RenderBox sea) {
    final Size(:width, :height) = sea.size;
    final island = Rect.fromCenter(center: Offset(width / 2, height / 2), width: FriendlyIsland.wide * _scale, height: height);
    // No mountain stands in it, so its surf stays above the picture.
    return (shore: -40, wide: width, columns: 4, title: island, upper: -height, lower: -height, friends: -height, words: island);
  }

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
    child: SizedBox(
      height: 136,
      child: Units(
        _scale,
        child: Waves(_places, heard: false, child: Center(child: FriendlyIsland(sampleTeams))),
      ),
    ),
  );
}
