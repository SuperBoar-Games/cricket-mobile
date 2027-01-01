/// The team's name, home ground, jerseys and emblem: of a team in a cup, and of the one kept for the Gully Cup seasons.
library;

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'cup.dart';
import 'kit.dart';
import 'kit_picker.dart';
import 'models.dart';
import 'pages.dart' show OwnSeason;
import 'room.dart';
import 'scene.dart';
import 'session.dart';
import 'theme.dart' show bold;
import 'widgets.dart';

/// The page of a team in a cup.
class TeamForm extends StatelessWidget {
  const TeamForm(this.room, {super.key, this.code});
  final Room room;
  final String? code;

  @override
  Widget build(BuildContext context) {
    final own = room.own, others = room.cup.teams.where((t) => t.id != own?.id);
    return ScenePage(
      title: own == null ? 'Register your team' : 'Change your team',
      about: room.cup.name,
      actions: const [],
      body: _Form(
        own: own,
        kit: () => (
          jersey: jerseys.keys.firstWhere((id) => others.every((t) => t.jersey != id), orElse: () => jerseys.keys.first),
          backup: null,
          emblem: someEmblem({for (final t in others) t.emblem}),
        ),
        worn: {for (final t in others) t.jersey},
        wornEmblems: {for (final t in others) t.emblem},
        button: own == null ? 'Register team' : 'Save team',
        save: (team) async {
          await room.act('team', 'PUT', 'team', {...team, 'code': ?code});
          if (context.mounted) Navigator.pop(context);
        },
      ),
    );
  }
}

/// The team that plays in the tournament, which stays from one to the next.
class KeptTeam extends StatelessWidget {
  const KeptTeam({super.key});

  @override
  Widget build(BuildContext context) => Fetch(
    '/v1/team',
    loading: const Loading('Loading your team', [Pale.list]),
    around: (blank) => Beach(child: blank),
    (context, answer, again) {
      final Json? team = answer['team'];
      return _Form(
        // The same team asked for again keeps what is typed.
        key: ValueKey(jsonEncode(team)),
        head: SandHead('My team', aside: team == null ? const Text('It plays in the tournament') : null),
        foot: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_Trophies(team?['trophies'] ?? 0), const OwnSeason()]),
        own: team == null ? null : Team(team),
        kit: () => (jersey: 'mantas', backup: 'outlaws', emblem: someEmblem()),
        both: true,
        button: 'Save team',
        save: (team) async {
          await context.session.api.call('PUT', '/v1/team', body: team);
          if (!context.mounted) return;
          say(context, 'Team saved');
          await again();
        },
      );
    },
  );
}

/// What the person has won: the seasons with this team, and every Gully Cup.
class _Trophies extends StatelessWidget {
  const _Trophies(this.seasons);
  final int seasons;

  /// One row of the shelf.
  static const _most = 4;

  @override
  Widget build(BuildContext context) => Fetch('/v1/records', instead: (context, _) => _shelf(context, const []), (context, answer, _) {
    final name = context.session.user?.name;
    return _shelf(context, [
      for (final c in (answer['champions'] as List).cast<Json>())
        if (name != null && c['manager'] == name) (c['name'], c['team']),
    ]);
  });

  Widget _shelf(BuildContext context, List<(String, String)> cups) {
    final all = [if (seasons > 0) (count(seasons, 'tournament'), 'With this team'), ...cups], won = all.isNotEmpty;
    final shown = won ? all.take(_most).toList() : const [('None yet', 'Win a Gully Cup or the tournament')];
    Widget cup(double wide) => Opacity(
      opacity: won ? 1 : 0.4,
      child: CustomPaint(size: Size(wide, wide * 104 / 160), painter: const Trophy()),
    );
    return SandPart('Trophies', aside: all.length > _most ? Text('${seasons + cups.length}') : null, [
      if (largeText(context))
        for (final (title, about) in shown) SandRow(title, about: about, lead: cup(56), last: title == shown.last.$1)
      else
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (title, about) in shown)
              Expanded(
                child: Column(
                  children: [
                    cup(82),
                    // The board goes through from one to the next.
                    const SizedBox(
                      width: double.infinity,
                      height: 6,
                      child: ColoredBox(color: Color(0xffb9743c)),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                      child: Text(title, textAlign: TextAlign.center, style: bold.copyWith(fontSize: 14, height: 1.3)),
                    ),
                    Text(about, textAlign: TextAlign.center, style: sandText.copyWith(fontSize: 13, height: 1.3)),
                  ],
                ),
              ),
          ],
        ),
    ]);
  }
}

class _Form extends StatefulWidget {
  const _Form({
    super.key,
    required this.own,
    required this.kit,
    required this.button,
    required this.save,
    this.head,
    this.foot,
    this.worn = const {},
    this.wornEmblems = const {},
    this.both = false,
  });
  final Team? own;

  /// What a new team begins with.
  final Kit Function() kit;
  final String button;
  final Future<void> Function(Json team) save;

  /// Above and below what there is to choose.
  final Widget? head, foot;

  /// As in [KitPicker].
  final Set<String> worn, wornEmblems;
  final bool both;

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  late final _name = TextEditingController(text: widget.own?.name);
  late String? _ground = widget.own?.ground;
  late bool _customGround =
      widget.own?.j['customGround'] == true || (_ground != null && !grounds.any((g) => g.name == _ground && g.pitch == widget.own?.pitch));
  late String _pitch = widget.own?.pitch ?? 'sporting';
  late int? _climate = widget.own?.j['climate'];
  late Kit _kit = switch (widget.own) {
    null => widget.kit(),
    final own => (jersey: own.jersey, backup: own.backupJersey, emblem: own.emblem),
  };

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() => widget.save({
    'name': _name.text.trim(),
    'pitch': _pitch,
    'ground': _ground ?? '',
    'customGround': _customGround,
    'jersey': _kit.jersey,
    'backupJersey': _kit.backup,
    'emblem': _kit.emblem,
    'climate': ?_climate,
  });

  @override
  Widget build(BuildContext context) {
    // A home ground of the player's own, made in the web game, is kept.
    final large = largeText(context);
    final shirt = Shirt(_kit.jersey, _kit.emblem, size: 104);
    final name = Named(
      'Team name',
      TextField(
        controller: _name,
        maxLength: 30,
        // In large text a long name takes a second line, but has no line break in it.
        maxLines: null,
        keyboardType: TextInputType.text,
        textInputAction: TextInputAction.done,
        inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(counterText: ''),
      ),
    );
    return Footed(
      foot: Go(widget.button, _save),
      child: Beach(
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              sliver: SliverList.list(
                children: [
                  if (widget.head != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: widget.head),
                  SandCard([
                    if (large) ...[
                      Center(child: shirt),
                      const SizedBox(height: 12),
                      name,
                    ] else
                      Row(
                        spacing: 16,
                        children: [
                          shirt,
                          Expanded(child: name),
                        ],
                      ),
                    const SizedBox(height: 16),
                    Pick<String?>(
                      _customGround ? 'custom' : _ground,
                      {
                        if (_ground == null) null: 'Not chosen yet' else if (_customGround) 'custom': _ground!,
                        for (final g in grounds) g.name: g.name,
                      },
                      (name) => setState(() {
                        if (name == 'custom') return;
                        _customGround = false;
                        _ground = name;
                        for (final g in grounds) {
                          if (g.name == name) _pitch = g.pitch;
                        }
                      }),
                      label: _ground == null ? 'Home ground' : 'Home ground, ${pitches[_pitch]!.$1.toLowerCase()}',
                      notes: {for (final g in grounds) g.name: '${g.place}. ${pitches[g.pitch]!.$1}. ${pitches[g.pitch]!.$2}'},
                    ),
                    const SizedBox(height: 16),
                    ClimatePick(_climate, (c) => setState(() => _climate = c), none: 'Decided by the team’s name'),
                    const SizedBox(height: 6),
                  ]),
                ],
              ),
            ),
            KitPicker(_kit, (kit) => setState(() => _kit = kit), worn: widget.worn, wornEmblems: widget.wornEmblems, both: widget.both),
            if (widget.foot != null)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                sliver: SliverToBoxAdapter(child: widget.foot),
              ),
          ],
        ),
      ),
    );
  }
}

/// One of the server's climates. [none] is what an empty choice means.
class ClimatePick extends StatelessWidget {
  const ClimatePick(this.climate, this.pick, {super.key, required this.none});
  final int? climate;
  final void Function(int?) pick;
  final String none;

  static const _label = 'Climate at home';

  @override
  Widget build(BuildContext context) =>
      Fetch('/v1/climates', loading: const Pick<int?>(null, {null: 'Loading the climates'}, null, label: _label), (context, answer, _) {
        final all = (answer['climates'] as List).cast<Json>();
        return Pick<int?>(
          climate,
          {if (climate == null) null: none, for (final c in all) c['id'] as int: c['label']},
          pick,
          label: _label,
          notes: {for (final c in all) c['id'] as int: '${c['note']} ${((c['wetDays'] as num) * 100).round()}% rainy days.'},
        );
      });
}
