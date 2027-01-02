/// The team for one match: the eleven in batting order and who leads it. The bowling, tactics and fields have their own parts
/// on the same [PlanPage], which the tactics of a match being played use too.
library;

import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'compare.dart';
import 'field.dart';
import 'immortal_playbook.dart';
import 'inbox.dart';
import 'models.dart';
import 'movable.dart';
import 'plan.dart';
import 'players.dart';
import 'room.dart';
import 'scene.dart';
import 'sections.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

/// The JSON of a team sheet, changed in place while the person works on it.
extension type Sheet11(Json j) {
  /// A copy that holds only [players], with every part there.
  factory Sheet11.of(Json from, List<String> players) {
    final Json j = jsonDecode(jsonEncode(from));
    final xi = [...(j['xi'] as List? ?? []).where(players.contains)];
    j['xi'] = xi;
    final Json leaders = j['leaders'] ??= <String, dynamic>{};
    for (final who in ['captain', 'vice', 'keeper']) {
      if (!xi.contains(leaders[who])) leaders[who] = '';
    }
    final List bowlers = j['bowlers'] ?? [];
    j['bowlers'] = [
      for (var i = 0; i < overs; i++) i < bowlers.length && xi.contains(bowlers[i]) && bowlers[i] != leaders['keeper'] ? bowlers[i] : '',
    ];
    j['impact'] = [
      for (final id in j['impact'] as List? ?? [])
        if (players.contains(id) && !xi.contains(id)) id,
    ];
    if (!players.contains(j['substitute']) || xi.contains(j['substitute'])) j['substitute'] = '';
    j['training'] = [...(j['training'] as List? ?? []).where((t) => players.contains(t['player']))];
    j['against'] ??= <dynamic>[];
    j['surge'] ??= 0;
    j['tossChoice'] ??= '';
    j['captainBringsImpact'] ??= false;
    j['captainMoves'] ??= false;
    return Sheet11(j);
  }

  static const overs = 20, most = 11;

  static Json? previousForFixture(Json? previous, List<String> rivals) {
    if (previous == null) return null;
    return {
      ...previous,
      'against': [
        for (final plan in previous['against'] as List? ?? [])
          if (rivals.contains(plan['batter'])) plan,
      ],
    };
  }

  static bool hasFields(Json? tactics) =>
      (tactics?['fields'] as List?)?.any((f) => (f['pace'] as List?)?.isNotEmpty == true || (f['spin'] as List?)?.isNotEmpty == true) ??
      false;

  List<dynamic> get xi => j['xi'];
  Json get leaders => j['leaders'];
  List<dynamic> get bowlers => j['bowlers'];
  List<dynamic> get impact => j['impact'];
  List<dynamic> get training => j['training'];
  List<dynamic> get against => j['against'];
  Json get tactics => j['tactics'];

  void add(String id) {
    xi.add(id);
    impact.remove(id);
    if (j['substitute'] == id) j['substitute'] = '';
  }

  /// At a place in the order, from the reserves or from another place.
  void put(String id, int place) {
    if (!xi.contains(id)) add(id);
    xi
      ..remove(id)
      ..insert(place, id);
  }

  void useBattingOrder(List<String> previous, List<String> players) {
    final order = xi.isEmpty
        ? previous.where(players.contains).toSet().take(most).toList()
        : <String>{...previous.where(xi.contains), ...xi.cast<String>()};
    for (final id in order) {
      if (!xi.contains(id)) add(id);
    }
    xi
      ..clear()
      ..addAll(order);
  }

  void useBowlingOrder(List<String> previous, Set<String> eligible) {
    for (var over = 0; over < bowlers.length; over++) {
      final id = over < previous.length ? previous[over] : '';
      bowlers[over] = eligible.contains(id) ? id : '';
    }
  }

  void drop(String id) {
    xi.remove(id);
    // One skill at a time is only for those who play.
    if (skill(id) != null) train(id, null);
    leaders.updateAll((_, who) => who == id ? '' : who);
    for (final (i, who) in bowlers.indexed) {
      if (who == id) bowlers[i] = '';
    }
  }

  void lead(String role, String id) {
    if (role != 'keeper') leaders.updateAll((other, who) => other != 'keeper' && who == id ? '' : who);
    leaders[role] = id;
    if (role == 'keeper' && id.isNotEmpty) {
      for (final (over, bowler) in bowlers.indexed) {
        if (bowler == id) bowlers[over] = '';
      }
    }
  }

  void defaultKeeper(List<String> ranked) {
    if (leaders['keeper'] == '') {
      final keeper = ranked.where(xi.contains).firstOrNull;
      if (keeper != null) lead('keeper', keeper);
    }
  }

  String? load(String id) => training.where((t) => t['player'] == id).firstOrNull?['load'];
  String? skill(String id) => training.where((t) => t['player'] == id).firstOrNull?['skill'];
  void train(String id, String? load, [String? skill]) {
    training.removeWhere((t) => t['player'] == id);
    if (load != null) training.add({'player': id, 'load': load, 'skill': ?skill});
  }
}

const chosenMark = Icon(Icons.check, color: Shade.gold, semanticLabel: 'Chosen');

/// The figures of a player who is picked or put in order.
const atBat = ['Timing', 'Threat'];

class PlannedRow extends StatelessWidget {
  const PlannedRow(
    this.player,
    this.place, {
    super.key,
    this.about = '',
    this.tags = const [],
    this.narrow = false,
    this.last = true,
    this.onTap,
  });
  final Player player;

  /// Two buttons stand beside it.
  final bool narrow;
  final bool last;

  /// From 0. The place of who has none stays empty.
  final int? place;
  final String about;
  final List<Widget> tags;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4), large = largeText(context);
    // Where the name needs the room of the sign, the role is written.
    final signed = !large && !(narrow && MediaQuery.sizeOf(context).width < 420);
    // Beside the figures there is no room for more.
    final role = large ? roleText(player) : const ['Batter', 'Keeper', 'All-round', 'Fast', 'Spin'][player.kind];
    return PlayerRow(
      player,
      columns: columnsOf(atBat),
      cells: [for (final name in atBat) measured(name, player)],
      disc: signed,
      about: signed
          ? about
          : large || tags.isEmpty
          ? [if (about != player.nation && about.isNotEmpty) about, role].join(', ')
          : '',
      // The marks shrink together with what stands beside them, so there is not much of it.
      tags: [
        ...tags,
        if (!signed && !large && tags.length == 1) Text(role, style: sandText.copyWith(fontSize: 13)),
      ],
      lead: SizedBox(
        width: scaler.scale(signed ? 28 : 24),
        child: place == null
            ? null
            : Text(
                '${place! + 1}',
                textScaler: scaler,
                style: big(20, color: Shade.ink),
              ),
      ),
      last: last,
      onTap: onTap,
    );
  }
}

/// A page to plan on, before the match and in its breaks: the parts of the plan under their names, and what to do with it.
class PlanPage extends StatelessWidget {
  const PlanPage({
    super.key,
    required this.title,
    this.about,
    this.clock,
    this.playbook,
    this.footerHint,
    this.initialTab = 0,
    required this.parts,
    required this.buttons,
  });
  final String title;
  final String? about;

  /// The time left, where there is a limit.
  final Widget? clock;
  final Widget? playbook;
  final String? footerHint;
  final Map<String, Widget> parts;
  final int initialTab;
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: parts.length,
    initialIndex: initialTab,
    child: ScenePage(
      title: title,
      about: about,
      actions: [?playbook, if (clock == null && playbook == null) const InboxButton(), ?clock],
      bar: Night(
        floats: true,
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            if (footerHint case final hint?) Text(hint, style: seaText.copyWith(color: Tone.onNight)),
            Abreast(buttons),
          ],
        ),
      ),
      body: OpenSky(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: NameBar([...parts.keys], height: 46, ground: nameGround),
            ),
            Expanded(
              child: TabBarView(
                // A sideways drag belongs to the fielders.
                physics: const NeverScrollableScrollPhysics(),
                children: [for (final part in parts.values) Strand(child: part)],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

const _roles = {
  'captain': ('Captain', 'C', 'Leadership and composure guide reviews, steady teammates under pressure and improve fielding.'),
  'vice': ('Vice-captain', 'VC', 'Leads if the captain has to leave the match.'),
  'keeper': ('Wicketkeeper', 'WK', 'Good hands bring more wickets. The wicketkeeper cannot bowl.'),
};

/// Picks a team, for a match of a cup before its day and for any match in the minute before play.
class TeamSheetPage extends StatefulWidget {
  const TeamSheetPage({
    super.key,
    required this.rival,
    required this.players,
    required this.edge,
    required this.save,
    this.from,
    this.previous,
    this.again = 'Last team',
    this.done = 'Save team',
    this.keep,
    this.keepers = const [],
    this.suggest,
    this.states = const [],
    this.rivals = const [],
    this.impact = false,
    this.surge = false,
    this.bySkill = false,
    this.clock,
    this.playbook,
    this.initialTab = 0,
  });

  /// A match of a cup; every change is kept as a draft.
  factory TeamSheetPage.fixture(Room room, Preparation match, {bool bowling = false}) {
    final f = match.fixture, cup = room.cup, path = 'fixtures/${f.id}/team';
    final rival = cup.team(f.home == match.team ? f.away : f.home);
    final rivals = [for (final p in rival?.squad ?? const <Purchase>[]) p.player];
    final previous = Sheet11.previousForFixture(match.previous, rivals);
    return TeamSheetPage(
      initialTab: bowling ? 1 : 0,
      rival: rival?.name ?? '',
      players: match.players,
      edge: match.ground.edge,
      from: match.draft ?? match.saved ?? previous,
      previous: previous,
      keepers: match.keepers,
      suggest: (selection) => room.api.call('POST', '/v1/cups/${room.id}/$path/suggestion', body: selection),
      states: match.teams.where((t) => t.team == match.team).firstOrNull?.players ?? const [],
      rivals: rivals,
      impact: cup.impactPlayer,
      surge: cup.powerSurge,
      bySkill: cup.skillTraining,
      playbook: playbookAction(immortal: cup.immortal, region: f.calendar?.region, dominion: !cup.ownerOnly),
      keep: (sheet) => room.api.call('PUT', '/v1/cups/${room.id}/$path', body: {'draft': true, 'team': sheet}),
      save: (context, sheet) async {
        final sure =
            !match.can('chooseStrip') ||
            await confirm(
              context,
              title: 'Sign off without choosing the strip?',
              body: 'You are at home. Once you sign off your team, the strip for this match is locked.',
              yes: 'Sign off team',
            );
        if (sure) await room.act('saveTeam', 'PUT', path, {'draft': false, 'team': sheet});
        if (sure && context.mounted) say(context, 'Team signed off');
        return sure;
      },
    );
  }

  final String rival;
  final Widget? playbook;

  /// Who can play.
  final List<String> players;
  final List<num> edge;
  final Json? from, previous;
  final List<String> keepers;
  final Future<dynamic> Function(Json selection)? suggest;

  /// What the button that brings [previous] back says.
  final String again;

  /// And the one that ends here, in a match without drafts.
  final String done;
  final List<Fitness> states;
  final List<String> rivals;
  final bool impact, surge;
  final int initialTab;

  /// Training improves one skill, of those who play.
  final bool bySkill;
  final Future<dynamic> Function(Json sheet)? keep;

  /// True when it was done. It says so itself where the page below does not show it.
  final Future<bool> Function(BuildContext context, Json sheet) save;

  /// The time left, for a match about to start.
  final Widget? clock;

  @override
  State<TeamSheetPage> createState() => _TeamSheetPageState();
}

class _TeamSheetPageState extends State<TeamSheetPage> {
  Sheet11? _sheet;
  String? _error;
  Timer? _later;
  Future<void> _keeping = Future.value();
  bool _saving = false;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    final from = widget.from;
    final tactics = from?['tactics'] as Json?;
    if (from == null || tactics == null || (identical(from, widget.previous) && !Sheet11.hasFields(tactics))) {
      _begin();
    } else {
      _sheet = _readSheet(from);
    }
  }

  Sheet11 _readSheet(Json from) => Sheet11.of(from, widget.players)..defaultKeeper(widget.keepers);

  /// A first team starts with the usual tactics, which the server knows.
  Future<void> _begin() async {
    setState(() => _error = null);
    try {
      final tactics = (await context.session.api.get('/v1/matches/squads'))['tactics'] as Json;
      final saved = widget.from?['tactics'] as Json?;
      if (mounted) {
        setState(
          () => _sheet = _readSheet({
            ...?widget.from,
            'tactics': {...tactics, ...?saved, 'fields': tactics['fields']},
          }),
        );
      }
    } on Exception catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  void dispose() {
    if (_later?.isActive ?? false) _keep().ignore();
    super.dispose();
  }

  void _change([void Function()? what]) {
    if (_saving) return;
    setState(() {
      final before = _sheet;
      final oldXi = before?.xi.toSet() ?? {};
      final oldKeeper = before?.leaders['keeper'];
      what?.call();
      if (before != null &&
          before.j == _sheet?.j &&
          (oldXi.length != before.xi.length || !oldXi.containsAll(before.xi)) &&
          oldKeeper == widget.keepers.where(oldXi.contains).firstOrNull) {
        if (widget.keepers.where(before.xi.contains).firstOrNull case final String best) before.lead('keeper', best);
      }
      _sheet?.defaultKeeper(widget.keepers);
      _revision++;
    });
    _later?.cancel();
    _later = Timer(const Duration(seconds: 1), () => _keep().ignore());
  }

  /// Every change is kept as a draft; a lost one goes with the next.
  Future<void> _keep() {
    _later?.cancel();
    final keep = widget.keep;
    if (keep == null) return _keeping;
    final Json snapshot = jsonDecode(jsonEncode(_sheet!.j));
    final next = _keeping.then<void>((_) async {
      await keep(snapshot);
    });
    _keeping = next.then<void>((_) {}, onError: (_, _) {});
    return next;
  }

  Future<void> _saveDraft(String message) async {
    if (_saving) return;
    await _keep();
    if (mounted) say(context, message);
  }

  Future<void> _suggest(Sheet11 sheet, {bool bowling = false}) async {
    if (_saving) return;
    final before = _revision;
    final Json pick = await widget.suggest!(
      bowling
          ? {
              'xi': [...sheet.xi],
              'keeper': sheet.leaders['keeper'],
            }
          : {},
    );
    if (!mounted || before != _revision) return;
    _change(() {
      if (bowling) {
        sheet.lead('keeper', pick['leaders']['keeper'] as String);
        sheet.useBowlingOrder((pick['bowlers'] as List).cast<String>(), sheet.xi.cast<String>().toSet());
      } else {
        final retain = widget.previous != null || widget.from != null || sheet.xi.isNotEmpty;
        _sheet = _readSheet({
          ...sheet.j,
          'xi': pick['xi'],
          'leaders': {...(retain ? sheet.leaders : pick['leaders'] as Json), 'keeper': pick['leaders']['keeper']},
          'impact': widget.impact ? (retain ? sheet.impact : pick['impact']) : [],
          'substitute': retain ? sheet.j['substitute'] : pick['substitute'],
          'training': [
            for (final t in sheet.training)
              if ((pick['xi'] as List).contains(t['player'])) t,
          ],
        });
      }
    });
  }

  Future<void> _save() async {
    _saving = true;
    try {
      if (_later?.isActive ?? false) _keep().ignore();
      // A draft that arrives after the team would take its place.
      await _keeping;
      if (!mounted || !await widget.save(context, _sheet!.j) || !mounted) return;
      Navigator.pop(context);
    } finally {
      _saving = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final sheet = _sheet;
    if (sheet == null) {
      return ScenePage(
        title: 'Your team',
        about: 'Against ${widget.rival}',
        body: Beach(child: _error == null ? const Loading('Loading your team', [Pale.list], scene: 72) : Blank(_error!, retry: _begin)),
      );
    }
    final missing = Sheet11.most - sheet.xi.length;
    return PlanPage(
      initialTab: widget.initialTab,
      footerHint: widget.keep != null && missing > 0 ? 'Pick ${count(missing, 'more player')} in Eleven to sign off.' : null,
      title: 'Your team',
      about: 'Against ${widget.rival}',
      clock: widget.clock,
      playbook: widget.playbook,
      parts: {
        // Read the scaffold's footer inset here, not above PlanPage's sign-off bar.
        'Eleven': Builder(builder: (context) => _eleven(context, sheet)),
        'Bowling': BowlingTab(
          sheet,
          _change,
          previous: (widget.previous?['bowlers'] as List?)?.cast<String>(),
          saveDraft: widget.keep == null ? null : () => _saveDraft('Bowling order draft saved'),
          autoPick: widget.suggest == null
              ? null
              : Go(
                  'Auto pick bowling order',
                  sheet.xi.length == Sheet11.most ? () => _suggest(sheet, bowling: true) : null,
                  primary: false,
                ),
        ),
        'Tactics': TacticsTab(sheet, _change, surge: widget.surge),
        'Fields': FieldTab(sheet, _change, edge: widget.edge, rivals: widget.rivals),
      },
      buttons: [
        if (widget.previous != null)
          FilledButton(
            style: second,
            onPressed: () => _change(() {
              final saved = widget.previous!['tactics'] as Json?;
              _sheet = _readSheet({
                ...widget.previous!,
                'tactics': {...sheet.tactics, ...?saved, if (!Sheet11.hasFields(saved)) 'fields': sheet.tactics['fields']},
              });
            }),
            child: Text(widget.again, textAlign: TextAlign.center),
          ),
        Go(widget.keep == null ? widget.done : 'Sign off team', widget.keep != null && missing > 0 ? null : _save),
      ],
    );
  }

  Widget _eleven(BuildContext context, Sheet11 sheet) {
    final pool = context.session.players;
    // Who is hurt cannot be picked and is not among the players, but stands here with the reason.
    final reserves = [
      for (final id in {
        ...widget.players,
        for (final c in widget.states)
          if (c.injury != null) c.player,
      })
        if (!sheet.xi.contains(id) && pool[id] != null) pool[id]!,
    ]..sort((a, b) => a.kind - b.kind);
    final left = Sheet11.most - sheet.xi.length;
    final lastBatting = (widget.previous?['xi'] as List?)?.cast<String>() ?? const <String>[];
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom),
      child: Movable(
        order: sheet.xi.cast(),
        others: [for (final p in reserves) p.id],
        most: Sheet11.most,
        head: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (lastBatting.isNotEmpty || widget.keep != null)
              Abreast([
                if (widget.suggest != null) Go('Auto pick playing XI', () => _suggest(sheet), primary: false),
                if (lastBatting.isNotEmpty)
                  FilledButton(
                    style: secondOnSand,
                    onPressed: () => _change(() => sheet.useBattingOrder(lastBatting, widget.players)),
                    child: const Text('Use last batting order', textAlign: TextAlign.center),
                  ),
                if (widget.keep != null) Go('Save playing XI', () => _saveDraft('Playing XI draft saved'), primary: false),
              ]),
            if (sheet.xi.isEmpty)
              const SandHead('Batting order')
            else
              FigureHead('Batting order', columnsOf(atBat), after: 2 * Movable.grip),
          ],
        ),
        between: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (left > 0)
              Padding(
                padding: EdgeInsets.only(top: sheet.xi.isEmpty ? 0 : 8),
                child: SandCard([Text('$left more to pick. Touch a reserve to add them.', style: sandText)]),
              ),
            FigureHead('Reserves', columnsOf(atBat), count: reserves.length, after: 2 * Movable.grip),
          ],
        ),
        line: (id, place) => _man(sheet, pool[id]!, place),
        move: (id, to) {
          if (to == null) return _change(() => sheet.drop(id));
          if (sheet.xi.contains(id) || _fits(sheet, id)) _change(() => sheet.put(id, to));
        },
        swap: (id, place) {
          if (!_fits(sheet, id, swap: true)) return;
          _change(() {
            sheet.drop(sheet.xi[place]);
            sheet.put(id, place);
          });
        },
      ),
    );
  }

  Fitness? _state(String id) => widget.states.where((c) => c.player == id).firstOrNull;

  /// Whether a reserve can come in, and says why not.
  bool _fits(Sheet11 sheet, String id, {bool swap = false}) {
    final injury = _state(id)?.injury;
    if (injury != null) {
      say(context, '${context.session.players[id]!.name} cannot play: ${injury.toLowerCase()}.');
    } else if (!swap && sheet.xi.length >= Sheet11.most) {
      say(context, 'The eleven is full. Take somebody out first.');
    } else {
      return true;
    }
    return false;
  }

  (Widget, List<Widget>) _man(Sheet11 sheet, Player p, int? place) {
    final state = _state(p.id), plays = sheet.xi.contains(p.id);
    void more() => openSheet<void>(context, _options(sheet, p, plays)).ignore();
    final tags = [
      for (final MapEntry(:key, :value) in _roles.entries)
        if (sheet.leaders[key] == p.id) Tag(value.$2, color: Shade.box),
      if (sheet.impact.contains(p.id)) const Tag('Impact'),
      if (sheet.j['substitute'] == p.id) const Tag('Sub'),
      if (state?.injury != null) const Tag('Hurt', color: Tone.dangerFill),
    ];
    final fit = state == null ? null : '${state.fitness.round()}%';
    return (
      PlannedRow(
        p,
        place,
        narrow: true,
        about: tags.isNotEmpty ? '' : fit ?? p.nation,
        tags: [
          ...tags,
          if (fit != null && tags.isNotEmpty) Text(fit, style: sandText.copyWith(fontSize: 13)),
        ],
        onTap: plays
            ? more
            : () {
                if (_fits(sheet, p.id)) _change(() => sheet.add(p.id));
              },
      ),
      [
        IconButton(
          style: IconButton.styleFrom(fixedSize: const Size(Movable.grip, 48), padding: EdgeInsets.zero),
          tooltip: plays ? 'Drop ${p.name}' : 'More about ${p.name}',
          icon: Icon(plays ? Icons.close : Icons.more_horiz, color: Shade.ink),
          onPressed: plays ? () => _change(() => sheet.drop(p.id)) : more,
        ),
      ],
    );
  }

  Widget _options(Sheet11 sheet, Player p, bool plays) => Builder(
    builder: (context) {
      Widget option(String text, void Function() what, {bool on = false, String? about}) => Way(
        text,
        () {
          _change(what);
          Navigator.pop(context);
        },
        about: about,
        end: on ? chosenMark : const SizedBox(),
      );
      final state = widget.states.where((c) => c.player == p.id).firstOrNull;
      return Sheet(p.name, [
        if (state != null)
          Text('${state.fitness.round()}% ${state.band.toLowerCase()}, ${(state.injury ?? state.form).toLowerCase()}', style: seaText),
        Column(
          children: [
            if (plays) ...[
              for (final MapEntry(:key, :value) in _roles.entries)
                option(value.$1, () => sheet.lead(key, p.id), on: sheet.leaders[key] == p.id, about: value.$3),
              option('Drop from the XI', () => sheet.drop(p.id)),
            ] else ...[
              Way('Add to the XI', () {
                Navigator.pop(context);
                if (_fits(sheet, p.id)) _change(() => sheet.add(p.id));
              }, end: const SizedBox()),
              if (widget.impact)
                option(
                  'Impact Player candidate',
                  () => sheet.impact.contains(p.id) ? sheet.impact.remove(p.id) : sheet.impact.add(p.id),
                  on: sheet.impact.contains(p.id),
                  about: 'Up to four, and one of them can come in during the match',
                ),
              option(
                'Substitute',
                () => sheet.j['substitute'] = p.id,
                on: sheet.j['substitute'] == p.id,
                about: 'Fields when somebody is hurt. After a concussion they can bat and bowl too. If they cannot come on, another reserve does.',
              ),
            ],
            Way('Ratings and record', () => showPlayer(context, p)),
          ],
        ),
        if (widget.bySkill && plays && state != null && state.training.isNotEmpty) _skill(sheet, p, state),
        if (widget.states.isNotEmpty && !widget.bySkill)
          const Text(
            'Extra training improves ratings for good and costs fitness: light 0.5%, standard 1%, intensive 3%. Up to four players.',
            style: seaText,
          ),
        if (widget.states.isNotEmpty && !widget.bySkill)
          Segments(['None', ..._loads.values], {_loads.keys.toList().indexOf(sheet.load(p.id) ?? '') + 1}, (i) {
            _change(() => sheet.train(p.id, i == 0 ? null : _loads.keys.elementAt(i - 1)));
            Navigator.pop(context);
          }),
      ]);
    },
  );

  static const _loads = {'light': 'Light', 'standard': 'Standard', 'intensive': 'Intensive'};

  Widget _skill(Sheet11 sheet, Player p, Fitness state) => StatefulBuilder(
    builder: (context, redraw) {
      final skill = sheet.skill(p.id), load = sheet.load(p.id);
      void train(String? load, String? skill) {
        _change(() => sheet.train(p.id, load, skill));
        redraw(() {});
      }

      String won(Json t) => '+${t['points']} and ${(t['progress'] * 100).floor()}% of the next point';
      final now = state.training.where((t) => t['skill'] == skill).firstOrNull;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Pick<String?>(
            skill,
            {
              null: 'No training',
              for (final String s in {for (final t in state.training) t['skill'], ?skill}) s: skillNames[s] ?? s,
            },
            (s) => train(s == null ? null : load ?? 'standard', s),
            label: 'Skill to train before the match',
            notes: {
              for (final t in state.training)
                if (t['points'] > 0 || t['progress'] > 0) t['skill']: won(t),
            },
          ),
          if (now != null)
            Column(
              children: [
                for (final Json l in now['loads'] as List)
                  Way(
                    _loads[l['load']]!,
                    () => train(l['load'], skill),
                    about: 'Brings it to ${won(l)}\nCosts ${(l['costs'] as num).toStringAsFixed(1)} fitness',
                    end: l['load'] == load ? chosenMark : const SizedBox(),
                  ),
              ],
            ),
          const Text('Up to four of the eleven. Tired players learn less. It costs the fitness after the match.', style: seaText),
        ],
      );
    },
  );
}
