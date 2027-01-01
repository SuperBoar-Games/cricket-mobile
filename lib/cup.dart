/// One cup: its sections along the bottom, and the page to register, get ready and start the auction.
library;

import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'auction.dart';
import 'auction_audio.dart';
import 'auction_follow.dart' show canFollowAuction;
import 'bid_bar.dart';
import 'chat.dart';
import 'cup_matches.dart';
import 'cup_teams.dart';
import 'feel.dart';
import 'frame.dart' show Frame;
import 'friendly_shortlist.dart';
import 'home.dart';
import 'immortal.dart' show leaveContest;
import 'immortal_playbook.dart';
import 'inbox.dart';
import 'models.dart';
import 'motion.dart';
import 'organise.dart';
import 'players.dart';
import 'recruitment.dart';
import 'room.dart';
import 'scene.dart';
import 'sections.dart';
import 'seen.dart';
import 'session.dart';
import 'table.dart';
import 'team_form.dart';
import 'theme.dart';
import 'trades.dart';
import 'widgets.dart';

class CupLink {
  const CupLink(this.id, [this.code]);
  final int id;
  final String? code;

  /// Reads the address the web game and the app use: /cups/7?code=ABC123.
  static CupLink? read(String text) {
    final uri = Uri.tryParse(text), id = RegExp(r'/cups/(\d+)$').firstMatch(uri?.path ?? '')?.group(1);
    return id == null ? null : CupLink(int.parse(id), uri!.queryParameters['code']);
  }
}

/// The address of a page on the website. A phone with the app opens it there.
String address(BuildContext context, String path, [String? code]) =>
    '${context.session.api.base.resolve('$path${code == null ? '' : '?code=$code'}')}';

const pitches = {
  'sporting': ('Sporting pitch', 'Fair to batters and bowlers alike.'),
  'flat': ('Flat pitch', 'Good for batting. Expect more boundaries and fewer wickets.'),
  'green': ('Green pitch', 'Helps pace bowlers take wickets.'),
  'dry': ('Crumbling pitch', 'Helps spin bowlers take wickets.'),
};

enum Part {
  join('Register'),
  home('Home'),
  auction('Auction'),
  players('Players'),
  trades('Trading'),
  matches('Matches'),
  table('Table'),
  squads('Teams'),
  chat('Chat');

  const Part(this.label);
  final String label;
}

class CupPage extends StatefulWidget {
  const CupPage(this.link, {super.key, this.room, this.part, this.ownSquad = false});
  final CupLink link;

  /// The cup as the page before follows it already, so that it is there at once. That page disposes it.
  final Room? room;
  final Part? part;
  final bool ownSquad;

  @override
  State<CupPage> createState() => _CupPageState();
}

class _CupPageState extends State<CupPage> with TickerProviderStateMixin {
  late final Session _session;
  late final Room _room;
  late final _news = Listenable.merge([_room, _session.link]);
  late final void Function() _unfeel;

  /// Changes with the stage of the cup, and stays at the part shown as long as that is there.
  var _parts = <Part>[];
  TabController? _tabs;

  @override
  void initState() {
    super.initState();
    _session = context.session;
    final CupLink(:id, :code) = widget.link;
    _room =
        widget.room ??
        _session.cups.enter('$id ${code ?? ''}', () => Room(_session.api, _session.link, id, code: code, me: _session.user!.id));
    _unfeel = feel(_room, _session);
    _room.addListener(_follow);
    _follow();
  }

  /// Keep a participating manager's auction available after leaving its page.
  void _follow() {
    if (_room.gone) {
      Frame.around(context)?.unfollow(widget.link);
      return;
    }
    if (!_room.loaded) return;
    _immortal = _room.cup.immortal;
    final frame = Frame.around(context);
    if (canFollowAuction(_room)) {
      frame?.follow(widget.link);
    } else {
      frame?.unfollow(widget.link);
    }
  }

  bool _immortal = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Decoded before the auction shows them.
    for (final name in const ['Batter', 'Keeper', 'All-rounder', 'pace', 'spin']) {
      precacheImage(AssetImage('assets/icons/$name.webp'), context);
    }
  }

  @override
  void dispose() {
    _unfeel();
    _room.removeListener(_follow);
    _tabs?.dispose();
    if (widget.room == null) _session.cups.leave(_room);
    super.dispose();
  }

  /// Which tournament of the Gullyverse this is. It never changes for a cup.
  Competition? _which;
  bool _asked = false;

  void _learn() {
    if (_asked || !_room.cup.gullyverse) return;
    _asked = true;
    final path = '/v1/gullyverse/cups/${_room.id}';
    if (_session.api.held.last(path) case final Json known) {
      _which = Competition(known);
      return;
    }
    _session.api
        .get(path)
        .then((answer) => mounted ? setState(() => _which = Competition(answer)) : null, onError: (_) => _asked = false)
        .ignore();
  }

  TabController _sections() {
    final parts = [
      ...switch (_room.cup.status) {
        'open' => const [Part.join],
        'auction' => const [Part.auction, Part.players, Part.squads],
        'trading' => const [Part.home, Part.trades, Part.squads],
        'signing' => const [Part.home, Part.squads],
        _ => const [Part.home, Part.matches, Part.table, Part.squads],
      },
      if (_room.you.can('chat')) Part.chat,
    ];
    final old = _tabs;
    if (old != null && listEquals(parts, _parts)) return old;
    final at = parts.indexOf(old == null ? widget.part ?? parts.first : _parts[old.index]);
    _parts = parts;
    // The page still shows the old one until this build is done.
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    return _tabs = TabController(length: parts.length, initialIndex: max(0, at), animationDuration: Motion.long, vsync: this);
  }

  void _go(Part part) => _tabs!.animateTo(max(0, _parts.indexOf(part)));

  Widget _page(Part part) => switch (part) {
    Part.join when _room.cup.recruitment != null => RecruitmentPage(
      _room,
      about: SandRow(_runner, about: _prize, lead: const Icon(Icons.flag_outlined), onTap: _origin, last: !_room.you.can('cancel')),
    ),
    Part.join => _Register(_room, code: widget.link.code),
    Part.home => HomePage(_room, _go, about: [if (_stage != _runner) _runner, ?_prize].join('. '), origin: _origin),
    Part.trades => TradesPage(_room),
    Part.matches => CupMatches(_room),
    Part.table => TablePage(_room, places: _which?.places),
    Part.auction => AuctionPage(_room),
    Part.players => PlayersPage(_room),
    Part.squads => SquadsPage(_room),
    Part.chat => ChatPage(_room),
  };

  Contest get _mode => _room.cup.ownerOnly ? .conquest : .dominion;

  /// Leads to the region the cup is played for.
  VoidCallback? get _origin =>
      _room.cup.immortal && _which != null ? () => leaveContest(Navigator.of(context), _mode, _which!.region) : null;

  String get _runner => _room.cup.glory
      ? 'Gullyverse, Glory'
      : _room.cup.immortal
      ? [_mode.label, ?(_which?.regionName ?? _which?.name)].join(', ')
      : _room.you.organiser
      ? 'You organise it'
      : 'Organised by ${_room.cup.organiser?.name ?? 'nobody'}';

  /// What is played for in a tournament of the Gullyverse.
  String? get _prize => switch (_which) {
    null => null,
    final which =>
      '${switch (which.kind) {
        'division' => 'Division ${which.division}, ${which.divisionName}',
        'champions' => 'Champions League',
        'region' => 'For the crown of ${which.regionName}',
        _ => 'The last tournament',
      }}. ${which.attempt != null
          ? 'Attempt ${which.attempt}'
          : which.kind == 'division'
          ? 'Season ${which.cycle}'
          : 'Edition ${which.cycle}'}',
  };

  /// Under the name of the cup: how far it is or what is on sale, or before that who runs it.
  String get _stage {
    final cup = _room.cup;
    if (_session.link.offline) return 'Offline, connecting again';
    if (cup.status == 'auction') return saleText(_room, _session.players);
    if (cup.status != 'league') return const {'playoffs', 'finished'}.contains(cup.status) ? stageOf[cup.status]!.$1 : _runner;
    final rounds = cup.fixtures.where((f) => f.stage == 'league').map((f) => f.round).fold(0, max);
    final left = cup.fixtures.where((f) => f.stage == 'league' && f.result == null && (_room.own == null || f.has(_room.own!.id)));
    return rounds == 0 ? _runner : 'Round ${left.map((f) => f.round).fold(rounds, min)} of $rounds';
  }

  @override
  Widget build(BuildContext context) => AuctionAudio(_room, child: _contents());

  Widget _contents() => Told(_news, () => (_room.turn, _session.link.offline), (context) {
    final room = _room;
    if (!room.loaded || !SessionScope.of(context).knows(room.cup)) {
      return ScenePage(
        title: room.loaded ? room.cup.name : (_immortal ? 'Immortal' : 'Gully Cup'),
        body: Beach(
          child: room.error == null
              ? Loading('Loading the cup', const [Pale.list], scene: 160 * unitOf(MediaQuery.sizeOf(context).width))
              : Blank.failed(room.error!, gone: room.gone, again: () => _session.link.catchUp(room)),
        ),
      );
    }
    _learn();
    if (widget.ownSquad) {
      if (room.own case final team?) return SquadDetails(room, team);
    }
    final cup = room.cup, you = room.you;
    final tabs = _sections(), parts = _parts;
    final body = TabBarView(
      key: ObjectKey(tabs),
      controller: tabs,
      children: [for (final p in parts) p == Part.chat ? _page(p) : Kept(key: ValueKey(p), _page(p))],
    );
    final actions = [
      if (cup.status != 'finished') ?playbookAction(immortal: cup.immortal, region: _which?.region, dominion: !cup.ownerOnly),
      if (you.can('pause') || you.can('resume')) PauseButton(room),
      if (cup.status == 'open' && (you.code != null || !cup.private))
        IconButton(
          tooltip: 'Copy the cup’s link',
          icon: const Icon(Icons.link),
          onPressed: () =>
              copy(context, address(context, '/cups/${cup.id}', cup.private ? you.code : null), 'Link copied. Send it to your friends.'),
        ),
    ];
    return IconButtonTheme(
      data: IconButtonThemeData(
        style: IconButton.styleFrom(backgroundColor: Shade.dark, foregroundColor: Shade.cream, fixedSize: const Size.square(48)),
      ),
      child: ScenePage(
        title: cup.name,
        about: _stage,
        evening: isEvening(room) ? tabs.animation!.drive(Near(parts.indexOf(Part.auction))) : null,
        // The inbox gives its place to what only this page has, or a long name would have none.
        actions: actions.isEmpty ? const [InboxButton()] : actions,
        bar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AuctionBar(room),
            if (parts.length > 1) _Tabs(parts, tabs, room.chat, recruits: cup.recruitment != null),
          ],
        ),
        body: cup.friendly && cup.auction != null && you.team != null ? FriendlyLotReminder(room, () => _go(Part.auction), body) : body,
      ),
    );
  });
}

/// The sections under the thumb. The mark moves along with the page.
class _Tabs extends StatelessWidget {
  const _Tabs(this.parts, this.tabs, this.chat, {required this.recruits});
  final List<Part> parts;
  final TabController tabs;
  final Chat chat;

  /// The first part is not about registering.
  final bool recruits;

  String _name(Part p) => recruits && p == Part.join ? 'Recruitment' : p.label;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.3,
    child: Night(
      floats: true,
      padding: EdgeInsets.zero,
      child: RepaintBoundary(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: LayoutBuilder(
            builder: (context, box) {
              final (:widths, :scaler) = shareRow(
                context,
                [for (final p in parts) _name(p)],
                _style,
                box.maxWidth,
                beside: 5,
                moves: false,
              );
              return AnimatedBuilder(
                animation: tabs.animation!,
                builder: (_, _) {
                  final at = tabs.animation!.value.clamp(0.0, parts.length - 1.0), from = at.floor(), to = at.ceil();
                  double left(int i) => widths.take(i).fold(0, (a, b) => a + b);
                  return Stack(
                    children: [
                      Positioned(
                        left: lerpDouble(left(from), left(to), at - from),
                        width: lerpDouble(widths[from], widths[to], at - from),
                        top: 5,
                        bottom: 5,
                        child: const DecoratedBox(
                          decoration: BoxDecoration(color: Shade.gold, borderRadius: BorderRadius.all(Radius.circular(13))),
                        ),
                      ),
                      Row(
                        children: [
                          for (final (i, p) in parts.indexed)
                            SizedBox(width: widths[i], child: _part(p, i, (1 - (at - i).abs()).clamp(0, 1), scaler)),
                        ],
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    ),
  );

  static const _style = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);

  Widget _part(Part p, int i, double here, TextScaler scaler) {
    final name = Text(
      _name(p),
      maxLines: 1,
      softWrap: false,
      textScaler: scaler,
      style: _style.copyWith(color: Color.lerp(Shade.cream, Shade.dark, here)),
    );
    return Semantics(
      selected: i == tabs.index,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => tabs.animateTo(i),
        child: SizedBox(
          height: 52,
          child: Center(
            child: p != Part.chat
                ? name
                : ListenableBuilder(
                    listenable: chat,
                    builder: (_, _) => Badge(
                      isLabelVisible: chat.unread > 0,
                      label: Text('${chat.unread > 99 ? '99+' : chat.unread}', semanticsLabel: '${chat.unread} unread'),
                      backgroundColor: Tone.dangerFill,
                      textColor: Tone.onNight,
                      offset: const Offset(10, -10),
                      child: name,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Before the auction: your team, who is ready, and for the organiser the start.
class _Register extends StatelessWidget {
  const _Register(this.room, {this.code});
  final Room room;
  final String? code;

  @override
  Widget build(BuildContext context) {
    final cup = room.cup, you = room.you, own = room.own;
    void form() => open<void>(context, TeamForm(room, code: code));
    final next = [
      if (cup.fillComputers && cup.teams.length < cup.size) 'Computer teams take the free places',
      if (cup.teams.isNotEmpty && cup.teams.every((t) => t.ready)) 'The organiser starts the auction',
    ];
    return SandList('register', refresh: room.ask, [
      SandPart('Your team', aside: own == null ? null : (own.ready ? const Sign('Ready') : const Text('Not ready')), [
        const SizedBox(height: 6),
        if (own == null)
          if (you.can('join'))
            FilledButton(onPressed: form, child: const Text('Register your team'))
          else
            Text(you.why('join') ?? '', style: sandText)
        else ...[
          Row(
            spacing: 14,
            children: [
              Shirt(own.jersey, own.emblem, size: 88),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(own.name, style: big(24, color: Shade.dark)),
                    Text('${own.ground}\n${pitches[own.pitch]!.$1}', style: sandText),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Go(
            own.ready ? 'I am not ready' : 'I am ready',
            you.can('ready') ? () => room.act('ready', 'PUT', 'team/ready', {'ready': !own.ready}) : null,
            primary: !own.ready,
          ),
          const SizedBox(height: 8),
          Abreast([
            FilledButton(style: secondOnSand, onPressed: you.can('editTeam') ? form : null, child: const Text('Change')),
            Go(
              'Leave',
              you.can('leave')
                  ? () async {
                      final sure = await confirm(
                        context,
                        title: 'Leave ${cup.name}?',
                        body: '${own.name} leaves the cup, and the place is free again.',
                        yes: 'Leave',
                        no: 'Stay',
                        danger: true,
                      );
                      if (sure) await room.act('leave', 'DELETE', 'team');
                    }
                  : null,
              primary: false,
            ),
          ]),
        ],
        const SizedBox(height: 6),
      ]),
      if (cup.auctionAt case final at?)
        SandPart('Auction planned', aside: Text(when(context, at)), [
          const SizedBox(height: 4),
          Text('${cup.teams.where((t) => t.auctionOk).length} of ${count(cup.teams.length, 'team')} agreed', style: sandText),
          if (own != null) ...[
            const SizedBox(height: 12),
            Go(
              own.auctionOk ? 'I cannot make it' : 'That time works',
              you.can('agreeAuctionTime')
                  ? () =>
                        room.act('agreeAuctionTime', 'PUT', 'team/auction-time', {'at': at.toUtc().toIso8601String(), 'ok': !own.auctionOk})
                  : null,
              primary: !own.auctionOk,
            ),
          ],
          const SizedBox(height: 4),
        ]),
      if (you.can('settings')) _Organise(room),
      SandPart('Teams', aside: Text('${cup.teams.length} of ${cup.size}'), [
        if (cup.teams.isEmpty) const Text('No team has registered yet.', style: sandText),
        for (final t in cup.teams)
          SandRow(
            t.name,
            own: t.id == you.team,
            about: '${t.runner}, ${t.ground}',
            lead: Shirt(t.jersey, t.emblem, size: 45),
            end: t.ready ? const Icon(Icons.check_circle, semanticLabel: 'Ready') : const Text('Not ready'),
            last: t == cup.teams.last,
          ),
      ]),
      // The organiser has the switch and the button for it.
      if (next.isNotEmpty && !you.can('settings'))
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(next.join('\n'), style: sandText),
        ),
    ]);
  }
}

class _Organise extends StatefulWidget {
  const _Organise(this.room);
  final Room room;

  @override
  State<_Organise> createState() => _OrganiseState();
}

class _OrganiseState extends State<_Organise> {
  int _break = 1;

  @override
  Widget build(BuildContext context) {
    final room = widget.room, cup = room.cup, you = room.you;
    void change(String name, bool value) => attempt(context, () => room.act('settings', 'PATCH', '', {name: value}));
    return SandPart('Running the cup', aside: you.code == null ? null : SelectableText(you.code!, style: big(20, color: Shade.dark)), [
      SandSwitch('Computer teams in free places', cup.fillComputers, (on) => change('fillComputers', on)),
      SandSwitch('Invite only', cup.private, (on) => change('private', on), last: true),
      if (cup.private) ...[
        const SizedBox(height: 14),
        PersonField(
          room,
          'Invite',
          you.can('invite') ? (name) => room.act('invite', 'POST', 'invites', {'username': name}) : null,
          guests: true,
        ),
        if (you.invited.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Invited: ${you.invited.join(', ')}', style: sandText),
          ),
      ],
      const SizedBox(height: 14),
      const Text('Minutes of break after each set', style: sandText),
      const SizedBox(height: 6),
      Choice(const [1, 2, 3, 5, 10], _break, (n) => setState(() => _break = n)),
      const SizedBox(height: 14),
      Go('Start auction', you.can('startAuction') ? () => room.act('startAuction', 'POST', 'auction', {'breakMinutes': _break}) : null),
      if (you.why('startAuction') != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(you.why('startAuction')!, textAlign: TextAlign.center, style: sandText),
        ),
      const SizedBox(height: 8),
      FilledButton(
        style: secondOnSand,
        onPressed: () => open<void>(context, OrganisePage(room)),
        child: const Text('Auction time, co-organiser and teams'),
      ),
      const SizedBox(height: 6),
      FilledButton(
        style: secondOnSand,
        onPressed: () => openSheet<void>(context, CupNameSheet(room)),
        child: const Text('Change the name'),
      ),
      const SizedBox(height: 6),
    ]);
  }
}

class CupNameSheet extends StatefulWidget {
  const CupNameSheet(this.room, {super.key});
  final Room room;

  @override
  State<CupNameSheet> createState() => _CupNameSheetState();
}

class _CupNameSheetState extends State<CupNameSheet> {
  late final _name = TextEditingController(text: widget.room.cup.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Sheet('Name of the cup', [
    CupNameField(_name, hint: 'Leave empty and it gets one'),
    Go('Save name', () async {
      await widget.room.act('settings', 'PATCH', '', {'name': _name.text.trim()});
      if (context.mounted) Navigator.pop(context);
    }, inline: true),
  ]);
}

class CupNameField extends StatelessWidget {
  const CupNameField(this.name, {super.key, required this.hint});
  final TextEditingController name;
  final String hint;

  @override
  Widget build(BuildContext context) => TextField(
    controller: name,
    maxLength: 30,
    textCapitalization: TextCapitalization.words,
    decoration: InputDecoration(hintText: hint, counterText: ''),
  );
}

/// One of a few numbers.
class Choice extends StatelessWidget {
  const Choice(this.numbers, this.value, this.pick, {super.key});
  final List<int> numbers;
  final int value;
  final void Function(int)? pick;

  @override
  Widget build(BuildContext context) =>
      Segments([for (final n in numbers) '$n'], {numbers.indexOf(value)}, pick == null ? null : (i) => pick!(numbers[i]));
}
