/// Your franchise in the Gullyverse: how it begins, and the form to create or change it.
library;

import 'package:material_ui/material_ui.dart';

import 'cup.dart';
import 'gullyverse.dart';
import 'kit_picker.dart';
import 'map.dart' show Island;
import 'models.dart';
import 'motion.dart';
import 'scene.dart';
import 'sea_chart.dart';
import 'sections.dart';
import 'team_form.dart';
import 'theme.dart';
import 'verse_guide.dart';
import 'widgets.dart';

/// What somebody sees who has no franchise yet.
class Beginning extends StatelessWidget {
  const Beginning(this.world, this.create, this.refresh, {super.key});
  final World world;
  final VoidCallback create;
  final Future<void> Function() refresh;

  @override
  Widget build(BuildContext context) => Coast(
    'beginning',
    refresh: refresh,
    scene: (_, room) =>
        Mountain(room, world.divisions.length, foot: 184, words: Text('Start your Glory club', style: big(25, height: 1.02))),
    sea: [
      Night(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            const Text('Create your club, get a 15-player squad and join Division 10 when you’re ready.', style: seaText),
            Give(FilledButton(onPressed: create, child: const Text('Create club'))),
          ],
        ),
      ),
    ],
    sand: [
      SandPart('Your first season', [
        Text('1. Choose your club name, home ground and kit.', style: sandText),
        Text('2. Join your division, then open a fixture to pick your XI and bowling order.', style: sandText),
        Text('3. Complete your first match to unlock bidding in the recruitment market.', style: sandText),
      ]),
      ModeGuide.glory(world),
    ],
  );
}

// ---------- The form ----------

/// In three steps: the region, the club and its colours. Without [own] it creates a franchise.
class FranchisePage extends StatefulWidget {
  const FranchisePage(this.world, this.save, {super.key, this.own, this.why, this.then, this.glory = false});
  final bool glory;
  final World world;
  final Franchise? own;
  final Future<void> Function(Json body) save;

  /// What it is needed for, when the person was on the way to something else.
  final String? why;

  /// Goes on from this page once it has saved, instead of back.
  final void Function(BuildContext page)? then;

  @override
  State<FranchisePage> createState() => _FranchisePageState();
}

class _FranchisePageState extends State<FranchisePage> with SingleTickerProviderStateMixin {
  static const _steps = ['Region', 'Club', 'Colours'];
  late final _tabs = TabController(length: _steps.length, vsync: this)..addListener(() => setState(() {}));
  late final _name = TextEditingController(text: widget.own?.name)..addListener(() => setState(() {}));
  late final _slogan = TextEditingController(text: widget.own?.slogan)..addListener(() => setState(() {}));
  late final _ground = TextEditingController(text: widget.own?.ground)..addListener(() => setState(() {}));
  late Region? _region = widget.world.region(widget.own?.region);
  late String _pitch = widget.own?.pitch ?? 'sporting';
  late int? _climate = widget.own?.climate;
  late String _philosophy = widget.own?.philosophy ?? widget.world.philosophies.first;
  late Kit _kit = switch (widget.own) {
    null => (jersey: 'mantas', backup: 'outlaws', emblem: someEmblem()),
    final f => (jersey: f.jersey, backup: f.backupJersey, emblem: f.emblem),
  };

  @override
  void dispose() {
    _tabs.dispose();
    _name.dispose();
    _slogan.dispose();
    _ground.dispose();
    super.dispose();
  }

  /// Home is what the region is known for, until the person decides otherwise.
  void _settle(Region r) => setState(() {
    if (widget.own == null) {
      _pitch = r.pitch;
      _climate = r.climate;
      _philosophy = r.philosophy;
    }
    _region = r;
  });

  Future<void> _save() async {
    if (_missing.isNotEmpty) return;
    await widget.save({
      'name': _name.text.trim(),
      'region': _region?.id ?? '',
      'slogan': _slogan.text.trim(),
      'philosophy': _philosophy,
      'pitch': _pitch,
      'ground': _ground.text.trim(),
      'climate': _climate,
      'jersey': _kit.jersey,
      'backupJersey': _kit.backup,
      'emblem': _kit.emblem,
    });
    if (!mounted) return;
    widget.then == null ? Navigator.pop(context) : widget.then!(context);
  }

  void _next() {
    FocusScope.of(context).unfocus();
    _tabs.animateTo(_tabs.index + 1);
  }

  // The name and ground use the same minimum as team registration.
  static const _nameLeast = 3;
  List<String> get _clubMissing => [
    if (_name.text.trim().length < _nameLeast) 'a club name of at least $_nameLeast characters',
    if (_slogan.text.trim().length < widget.world.sloganLeast) 'a slogan of at least ${widget.world.sloganLeast} characters',
    if (_ground.text.trim().length < _nameLeast) 'a home ground name of at least $_nameLeast characters',
  ];
  List<String> get _missing => [if (_region == null) 'a region', ..._clubMissing];

  List<String> get _stepMissing => switch (_tabs.index) {
    0 => _region == null ? ['a region'] : [],
    1 => _clubMissing,
    _ => _missing,
  };

  @override
  Widget build(BuildContext context) {
    final own = widget.own, typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final saveNow = own != null || _tabs.index == _steps.length - 1;
    final missing = saveNow ? _missing : _stepMissing;
    final submit = own == null
        ? (widget.glory ? 'Create club' : 'Create franchise')
        : (widget.glory ? 'Save club details' : 'Save the franchise');
    return ScenePage(
      title: widget.glory
          ? (own == null ? 'Create your Glory club' : 'Edit club details')
          : (own == null ? 'Create your franchise' : 'Change your franchise'),
      actions: const [],
      body: Footed(
        foot: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            if (saveNow && missing.isNotEmpty) Text('Still needed · ${missing.join(', ')}', textAlign: TextAlign.center, style: seaText),
            if (saveNow)
              Go(submit, missing.isEmpty ? _save : null)
            else
              Give(
                FilledButton(onPressed: missing.isEmpty ? _next : null, child: const Text('Next')),
                on: missing.isEmpty,
              ),
          ],
        ),
        child: OpenSky(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                child: NameBar(_steps, controller: _tabs, height: 42, ground: nameGround),
              ),
              // The keyboard leaves no room for it.
              typing ? const SizedBox(height: 18) : _home(),
              Expanded(
                child: Shore(
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      _regions(),
                      _club(),
                      CustomScrollView(
                        slivers: [
                          const SliverToBoxAdapter(child: SizedBox(height: 16)),
                          KitPicker(_kit, (kit) => setState(() => _kit = kit), both: true),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The club on the island it is from.
  Widget _home() {
    final name = _name.text.trim(), slogan = _slogan.text.trim();
    const high = 124.0;
    final small = TextStyle(fontSize: 14, height: 1.25, color: Shade.ink);
    return CustomPaint(
      painter: const FarShore(Offset(252, 34), 22),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
        child: Row(
          children: [
            Expanded(
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: Container(
                  height: high,
                  padding: const EdgeInsets.only(bottom: 26),
                  // The words break, and get smaller when they would reach the sea.
                  child: LayoutBuilder(
                    builder: (_, box) => FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: box.maxWidth,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name.isEmpty ? 'Your franchise' : name, style: big(26, color: Shade.ink)),
                            Text(slogan.isEmpty ? 'Its slogan' : slogan, style: small),
                            if (_region case final region?) Text('From ${region.name}', style: small),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 136,
              height: high,
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  AnimatedSwitcher(
                    duration: Motion.still ? Duration.zero : Motion.long,
                    layoutBuilder: stacked,
                    child: SizedBox(key: ValueKey(_region?.id), child: _region == null ? null : Island.picture(_region!.id, 1.08)),
                  ),
                  Positioned(
                    bottom: _region == null ? 0 : 38,
                    child: Shirt(_kit.jersey, _kit.emblem, size: _region == null ? 104 : 80),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _regions() => ListView(
    key: const PageStorageKey('regions'),
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
    children: [
      if (widget.why case final why?)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(why, style: sandText.copyWith(fontSize: 16)),
        ),
      SandCard([
        for (final r in widget.world.regions)
          Semantics(
            selected: r.id == _region?.id,
            child: SandRow(
              r.name,
              about: '${cultureOf(r)}\n${pitches[r.pitch]!.$1}',
              lead: ExcludeSemantics(child: Island.picture(r.id, 0.56)),
              end: r.id == _region?.id ? const Icon(Icons.check) : null,
              arrow: false,
              own: r.id == _region?.id,
              last: r == widget.world.regions.last,
              onTap: () => _settle(r),
            ),
          ),
      ]),
    ],
  );

  Widget _club() {
    Widget line(String label, TextEditingController text, int most, [String? hint]) => Named(
      label,
      TextField(
        controller: text,
        maxLength: most,
        textCapitalization: identical(text, _slogan) ? TextCapitalization.sentences : TextCapitalization.words,
        decoration: InputDecoration(hintText: hint, counterText: ''),
      ),
    );
    final parts = [
      line('Name', _name, 30),
      line('Slogan', _slogan, widget.world.sloganMost, 'What you stand for, in a few words'),
      line('Home ground', _ground, 30),
      Pick(
        _pitch,
        {for (final MapEntry(:key, :value) in pitches.entries) key: value.$1},
        (p) => setState(() => _pitch = p),
        label: 'Pitch at home',
        notes: {for (final MapEntry(:key, :value) in pitches.entries) key: value.$2},
      ),
      ClimatePick(_climate, (c) => setState(() => _climate = c), none: 'Not decided'),
      Pick(_philosophy, {for (final p in widget.world.philosophies) p: p}, (p) => setState(() => _philosophy = p), label: 'Philosophy'),
      Text(
        widget.glory ? 'Your home fixtures use this ground and pitch.' : 'Tournaments are played in the region that holds them.',
        style: sandText,
      ),
    ];
    return ListView(
      key: const PageStorageKey('club'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        SandCard([
          for (final p in parts)
            Padding(
              padding: EdgeInsets.only(top: p == parts.first ? 4 : 16, bottom: p == parts.last ? 6 : 0),
              child: p,
            ),
        ]),
      ],
    );
  }
}
