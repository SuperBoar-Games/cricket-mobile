/// One contest of Immortal: the name and the colours somebody enters it with, and the weekly championship of a region with its
/// registration, its times and the players to scout.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'compare.dart';
import 'immortal.dart' show ContestList;
import 'kit_picker.dart';
import 'models.dart';
import 'motion.dart';
import 'players.dart';
import 'scene.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

// ---------- The entry ----------

/// The form to enter one contest. It closes with what [save] answers: the cup that begins at once, if there is one.
class EntryPage extends StatefulWidget {
  const EntryPage(this.franchise, {super.key, required this.title, required this.submit, required this.save});
  final Franchise franchise;
  final String title, submit;
  final Future<int?> Function(Json entry) save;

  @override
  State<EntryPage> createState() => _EntryPageState();
}

class _EntryPageState extends State<EntryPage> {
  static const _nameLeast = 3, _nameMost = 30, _sloganLeast = 3, _sloganMost = 50;

  late final _team = TextEditingController(text: widget.franchise.name)..addListener(() => setState(() {}));
  late final _manager = TextEditingController(text: context.session.user?.name)..addListener(() => setState(() {}));
  late final _slogan = TextEditingController(text: widget.franchise.slogan)..addListener(() => setState(() {}));
  late Kit _kit = (jersey: widget.franchise.jersey, backup: null, emblem: widget.franchise.emblem);

  @override
  void dispose() {
    _team.dispose();
    _manager.dispose();
    _slogan.dispose();
    super.dispose();
  }

  /// Null until everything fits.
  Json? get _entry {
    final team = _team.text.trim(), manager = _manager.text.trim(), slogan = _slogan.text.trim();
    int long(String text) => text.runes.length;
    final fits =
        long(team) >= _nameLeast &&
        long(team) <= _nameMost &&
        manager.isNotEmpty &&
        long(manager) <= _nameMost &&
        (slogan.isEmpty || long(slogan) >= _sloganLeast) &&
        long(slogan) <= _sloganMost;
    return fits ? {'teamName': team, 'managerName': manager, 'slogan': slogan, 'jersey': _kit.jersey, 'emblem': _kit.emblem} : null;
  }

  @override
  Widget build(BuildContext context) {
    final entry = _entry, typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    Widget line(String label, TextEditingController text, int most) => Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      child: Named(
        label,
        TextField(
          controller: text,
          maxLength: most,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(counterText: ''),
        ),
      ),
    );
    return ScenePage(
      title: widget.title,
      actions: const [],
      body: Footed(
        foot: Go(
          widget.submit,
          entry == null
              ? null
              : () async {
                  final cup = await widget.save(entry);
                  if (context.mounted) Navigator.pop(context, cup);
                },
        ),
        child: OpenSky(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The keyboard leaves no room for it.
              if (typing)
                const SizedBox(height: 18)
              else
                SizedBox(
                  height: 124,
                  child: CustomPaint(
                    painter: const FarShore(Offset(300, 34), 22),
                    child: Center(child: Shirt(_kit.jersey, _kit.emblem, size: 104)),
                  ),
                ),
              Expanded(
                child: Shore(
                  child: CustomScrollView(
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                        sliver: SliverToBoxAdapter(
                          child: SandCard([
                            line('Team name', _team, _nameMost),
                            line('Manager name', _manager, _nameMost),
                            line('Team slogan (optional)', _slogan, _sloganMost),
                          ]),
                        ),
                      ),
                      KitPicker(_kit, (kit) => setState(() => _kit = kit), single: true),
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
}

/// Under which name and in which colours somebody is registered.
class EntrantRow extends StatelessWidget {
  const EntrantRow(this.entrant, {super.key});
  final Entrant entrant;

  @override
  Widget build(BuildContext context) => SandRow(
    entrant.team,
    about: [entrant.manager, if (entrant.slogan.isNotEmpty) entrant.slogan].join('\n'),
    lead: Shirt(entrant.jersey, entrant.emblem, size: 44),
  );
}

// ---------- The weekly championship ----------

/// The next championship of a region: registration and what follows from it. It looks again each minute, as others register too.
class WeeklyContest extends StatefulWidget {
  const WeeklyContest(this.region, this.career, {super.key, required this.enter, required this.found});
  final Region region;
  final Career career;
  final void Function(int cup) enter;
  final VoidCallback found;

  @override
  State<WeeklyContest> createState() => _WeeklyContestState();
}

class _WeeklyContestState extends State<WeeklyContest> {
  var _minute = 0;
  late final _clock = Timer.periodic(const Duration(minutes: 1), (_) {
    if (TickerMode.valuesOf(context).enabled) setState(() => _minute++);
  });

  @override
  void initState() {
    super.initState();
    _clock;
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Fetch(
    '/v1/gullyverse/regions/${widget.region.id}/contest',
    version: _minute,
    loading: const Loading.part('Loading the championship', [Pale.cards]),
    (context, answer, again) {
      final contest = Weekly(answer);
      final others = [
        ...widget.career
            .of(.dominion)
            .where((t) => t.region == widget.region.id && !t.over && t.cup != contest.cup && t.cup != contest.qualifier),
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Registration(
            contest,
            widget.region,
            widget.career.franchise,
            again,
            widget.enter,
            widget.found,
            key: ValueKey(contest.defaultAt),
          ),
          if (others.isNotEmpty) ContestList('Your regional contests', others, widget.enter),
        ],
      );
    },
  );
}

class _Registration extends StatefulWidget {
  const _Registration(this.contest, this.region, this.franchise, this.again, this.enter, this.found, {super.key});
  final Weekly contest;
  final Region region;
  final Franchise? franchise;
  final Future<void> Function() again;
  final void Function(int cup) enter;
  final VoidCallback found;

  @override
  State<_Registration> createState() => _RegistrationState();
}

class _RegistrationState extends State<_Registration> {
  static const _mostKept = 5;

  /// Who stays, the most important first. Null as long as it is as the server has it.
  List<String>? _kept;
  List<String> get _keeps => _kept ?? widget.contest.retained;

  Future<void> _send(String path, Json body) async {
    await context.session.api.call(
      'PUT',
      '/v1/gullyverse/regions/${widget.region.id}/contest/$path',
      body: {'defaultAt': widget.contest.j['defaultAt'], ...body},
    );
    if (mounted) await widget.again();
  }

  Future<void> _register(bool registered, [Json? entry]) =>
      _send('registration', {'registered': registered, 'retained': _keeps, 'identity': ?entry});

  Future<void> _vote(String action, DateTime at) => _send('auction-time', {'action': action, 'at': at.toUtc().toIso8601String()});

  void _form(String submit) => open<int>(
    context,
    EntryPage(
      widget.franchise!,
      title: widget.region.tournament,
      submit: submit,
      save: (entry) async {
        await _register(true, entry);
        return null;
      },
    ),
  ).ignore();

  /// From half an hour after the deadline to a day after the time that stands.
  Future<void> _propose() async {
    final c = widget.contest;
    final from = c.deadline.add(const Duration(minutes: 30)), until = c.defaultAt.add(const Duration(days: 1));
    final at = await pickWhen(context, c.defaultAt, until);
    if (at == null || !mounted) return;
    if (at.isBefore(from) || at.isAfter(until)) {
      return say(context, 'Choose a time from ${whenMid(context, from)} to ${whenMid(context, until)}');
    }
    await _vote('propose', at);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.contest, own = widget.franchise != null, legacy = c.legacy;
    final enter = c.canDefend ? 'Confirm crown defence' : 'Register for contest';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SandPart(
          'Weekly registration',
          aside: Text(
            c.registered
                ? 'Registered'
                : c.open
                ? 'Open'
                : 'Closed',
          ),
          [
            if (c.open) _Closing(c.deadline),
            SandRow('Registration closes', about: when(context, c.deadline)),
            SandRow(c.draft ? 'Default draft time' : 'Default auction time', about: when(context, c.defaultAt)),
            if (c.agreed) SandRow('Agreed start', about: when(context, c.startsAt)),
            SandRow('Recruitment', about: c.draft ? 'Snake draft' : 'Auction · ₹100 crore purse'),
            SandRow('Managers registered', end: Text('${c.entries}', style: big(20))),
            if (c.registered)
              if (c.identity case final entry?) EntrantRow(entry),
            const SizedBox(height: 10),
            if (!own)
              Give(FilledButton(onPressed: widget.found, child: const Text('Create franchise')))
            else if (c.open)
              c.registered
                  ? Go('Withdraw registration', () => _register(false), primary: false)
                  : Give(FilledButton(onPressed: () => _form(enter), child: Text(enter))),
            if (c.qualifier case final cup?) ...[
              const SizedBox(height: 8),
              Give(FilledButton(style: secondOnSand, onPressed: () => widget.enter(cup), child: const Text('Open qualifier'))),
            ],
            if (c.cup case final cup?) ...[
              const SizedBox(height: 8),
              Give(FilledButton(onPressed: () => widget.enter(cup), child: const Text('To the contest'))),
            ],
            if (c.qualified == false)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Your franchise did not qualify for this edition.', style: bold),
              ),
            SandMore('Registration details', last: !_retains && !_times, [
              for (final text in [
                'Up to five human managers join an eight-team contest. The Immortal franchise always plays. AI teams fill the remaining '
                    'places, and challengers play qualifiers if registration exceeds capacity.',
                'After recruitment, sign off your squad for a 14-match league. The top four reach the playoffs.',
                if (!c.draft) 'Set breaks are fixed in auctions with more than one human manager.',
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(text, style: sandText),
                ),
            ]),
            if (_retains) _retentions(c),
            if (_times) _proposals(c),
          ],
        ),
        if (legacy != null && (legacy['championships'] ?? 0) > 0) ...[
          const SizedBox(height: 14),
          SandCard([
            SandMore('Your regional legacy', last: true, [
              Facts([
                ('Championships', '${legacy['championships']}'),
                ('Successful defences', '${legacy['defences']}'),
                ('Longest reign', count(legacy['longestReignDays'], 'day')),
                ('Reconquests', '${legacy['reconquests']}'),
              ], columns: 2),
            ]),
          ]),
        ],
      ],
    );
  }

  bool get _retains => widget.contest.canDefend && widget.contest.open && widget.contest.eligible.isNotEmpty;
  bool get _times => widget.contest.registered && widget.contest.open;

  Widget _retentions(Weekly c) => SandMore('Retain players for your defence', about: 'Up to five from your winning squad', last: !_times, [
    const Text('Select in priority order. The fees are ₹15, ₹12, ₹10, ₹8 and ₹5 crore.', style: sandText),
    for (final p in c.eligible)
      if (_keeps.indexOf(p.id) case final at)
        SandRow(
          at < 0 ? p.name : '${at + 1}. ${p.name}',
          arrow: false,
          last: p == c.eligible.last,
          onTap: at < 0 && _keeps.length == _mostKept ? null : () => _keep(p.id),
          end: ExcludeFocus(child: Tick(at >= 0, at < 0 && _keeps.length == _mostKept ? null : () => _keep(p.id), label: p.name)),
        ),
    if (c.registered) ...[const SizedBox(height: 10), Go('Save retentions', () => _register(true), primary: false)],
  ]);

  void _keep(String id) => setState(() => _kept = _keeps.contains(id) ? [..._keeps.where((k) => k != id)] : [..._keeps, id]);

  Widget _proposals(Weekly c) =>
      SandMore(c.draft ? 'Propose draft times' : 'Propose auction times', about: 'Up to two proposals per manager', last: true, [
        const Text(
          'Each manager can propose two times and accept any of the options. The earliest time everyone accepts is used. If there is no '
          'agreement by the deadline, the default time stands.',
          style: sandText,
        ),
        for (final p in c.proposals) ...[
          SandRow(
            when(context, p.at),
            about: [if (p.mine) 'Your proposal', '${p.approvals} of ${count(c.entries, 'manager')} agreed'].join(' · '),
            last: true,
          ),
          Go(p.accepted ? 'Withdraw agreement' : 'Accept time', () => _vote(p.accepted ? 'decline' : 'accept', p.at), primary: false),
          const SizedBox(height: 8),
        ],
        if (c.proposalsLeft > 0) ...[
          const SizedBox(height: 8),
          Go('Propose time', _propose),
          const SizedBox(height: 6),
          Text('${count(c.proposalsLeft, 'proposal')} left', style: sandText),
        ],
      ]);
}

/// The days, hours, minutes and seconds that are left to register.
class _Closing extends StatefulWidget {
  const _Closing(this.deadline);
  final DateTime deadline;

  @override
  State<_Closing> createState() => _ClosingState();
}

class _ClosingState extends State<_Closing> {
  late final _clock = Timer.periodic(const Duration(seconds: 1), (_) {
    if (TickerMode.valuesOf(context).enabled) setState(() {});
  });

  @override
  void initState() {
    super.initState();
    _clock;
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = Duration(seconds: (context.session.link.until(widget.deadline) / 1000).ceil());
    if (left == Duration.zero) return const Text('Registration has closed', style: bold);
    return Semantics(
      container: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            const Text('Registration closes in', style: sandText),
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Grid(
                columns: 4,
                children: [
                  for (final (n, name) in [
                    (left.inDays, 'Days'),
                    (left.inHours % 24, 'Hours'),
                    (left.inMinutes % 60, 'Min'),
                    (left.inSeconds % 60, 'Sec'),
                  ])
                    DecoratedBox(
                      decoration: BoxDecoration(color: Shade.dark, borderRadius: BorderRadius.circular(12)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          children: [
                            Text(
                              '$n'.padLeft(2, '0'),
                              style: big(26, color: Shade.gold).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                            ),
                            Text(name, style: tiny),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------- The players to scout ----------

/// The way to the players of the next recruitment, once the person is registered.
class RegionalPool extends StatelessWidget {
  const RegionalPool(this.region, {super.key});
  final Region region;

  @override
  Widget build(BuildContext context) =>
      Fetch('/v1/gullyverse/regions/${region.id}/contest', instead: (_, _) => const SizedBox(), (context, answer, _) {
        final contest = Weekly(answer), title = contest.draft ? 'Draft player pool' : 'Auction player pool';
        if (!contest.registered) return const SizedBox();
        return SandPart(title, [
          SandRow(
            'Scout players by set, role and ratings.',
            about: 'Other teams’ retentions can change who is available when recruitment opens.',
            last: true,
            onTap: () => open<void>(context, _PoolPage(title, region.id)).ignore(),
          ),
        ]);
      });
}

class _PoolPage extends StatefulWidget {
  const _PoolPage(this.title, this.region);
  final String title, region;

  @override
  State<_PoolPage> createState() => _PoolPageState();
}

class _PoolPageState extends State<_PoolPage> {
  final _finder = Finder('Price');

  /// Null for all sets.
  int? _set;

  @override
  Widget build(BuildContext context) => ScenePage(
    title: widget.title,
    body: Beach(
      child: Fetch('/v1/gullyverse/regions/${widget.region}/contest/players', loading: const Loading('Loading players…', [Pale.list]), (
        context,
        answer,
        _,
      ) {
        final sets = (answer['sets'] as List).cast<String>();
        final players = [
          for (final Json p in answer['players'])
            if (Player(p) case final player when (_set == null || player.set == _set) && _finder.fits(player)) player,
        ]..sort(_finder.order);
        final groups = groupsOf(players, sets, (p) => p.set);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FinderBar(_finder, () => setState(() {})),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Semantics(
                label: 'Recruitment set',
                child: Pick<int?>(_set, {null: 'All sets', for (final (i, name) in sets.indexed) i: name}, (s) => setState(() => _set = s)),
              ),
            ),
            Expanded(
              child: groups.isEmpty
                  ? EmptyList(
                      const Nothing('No players match your search.', null),
                      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
                    )
                  : PinnedLists(bottom: 24 + MediaQuery.paddingOf(context).bottom, [
                      for (final (name, group) in groups)
                        if (figuresFor(group.map((p) => p.kind), _finder.by) case final names)
                          (
                            FigureHead(name, columnsOf(names), count: group.length, size: 20, above: 12),
                            group.length,
                            (i) => compared(group[i], names, _finder.by),
                          ),
                    ]),
            ),
          ],
        );
      }),
    ),
  );
}
