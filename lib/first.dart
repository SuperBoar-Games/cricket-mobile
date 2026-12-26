/// The first open: the map of the home page builds itself, and an account is made over it. It lies over the real home page,
/// which is there already when it goes.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'first_parts.dart';
import 'frame.dart';
import 'map.dart';
import 'mine.dart';
import 'motion.dart';
import 'scene.dart' show second;
import 'session.dart';
import 'spotlight.dart';
import 'theme.dart';
import 'widgets.dart';
import 'world.dart';

/// The home page, with [page] on it, once somebody is signed in.
class Entry extends StatefulWidget {
  const Entry({super.key, this.page, this.invite});
  final Widget? page;

  /// From a tester's link: the new account needs no approval.
  final String? invite;

  @override
  State<Entry> createState() => EntryState();
}

class EntryState extends State<Entry> {
  final _frame = GlobalKey<FrameState>();
  bool _first = false;

  /// What waits for somebody to sign in.
  late Widget? _page = widget.page;
  late String? _invite = widget.invite;

  /// A link was opened while the app runs.
  void follow(Widget? page, String? invite) {
    final frame = _frame.currentState;
    if (frame == null) {
      setState(() {
        _page = page ?? _page;
        _invite = invite ?? _invite;
      });
    } else if (page != null) {
      frame.lay(page);
    }
  }

  /// The stumps are being bowled over the home page, and it is still [_dark] behind them.
  bool _open = false, _dark = false;
  bool _begun = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = context.session;
    if (_begun || session.user == null) return;
    _begun = true;
    // Under the page of a link there is nobody to see it, and later it would be late.
    _open = _dark = _page == null && !session.opened && !Motion.still;
    session.opened = true;
  }

  void _opened() => setState(() => _open = _dark = false);

  @override
  Widget build(BuildContext context) {
    final user = SessionScope.of(context).user;
    if (user == null) {
      _first = true;
      _open = _dark = false;
    }
    final page = _page;
    // Taken once: who signs in after this person begins at home.
    if (user != null) _page = null;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (user != null)
          TickerMode(
            key: const ValueKey('page'),
            enabled: !_first && !_dark,
            child: IgnorePointer(
              ignoring: _first,
              child: ExcludeSemantics(
                excluding: _first,
                child: Frame(key: _frame, first: page),
              ),
            ),
          ),
        if (_first)
          FirstPage(
            key: ValueKey(('first', _invite)),
            invite: _invite,
            mine: () => _frame.currentState?.mine,
            done: () => setState(() => _first = false),
          ),
        if (_open && !_first) Bowled(key: const ValueKey('open'), seen: () => setState(() => _dark = false), done: _opened),
      ],
    );
  }
}

enum _Stage { start, join, mailed, enter, waiting }

class FirstPage extends StatefulWidget {
  const FirstPage({super.key, this.invite, required this.mine, required this.done});
  final String? invite;

  /// What belongs to the person, once the home page lies below.
  final Mine? Function() mine;
  final VoidCallback done;

  @override
  State<FirstPage> createState() => _FirstPageState();
}

class _FirstPageState extends State<FirstPage> with TickerProviderStateMixin, Bowls {
  late final Session _session = context.session;
  late var _stage = widget.invite != null
      ? _Stage.join
      : _session.waiting != null && _session.accounts.signedIn
      ? _Stage.waiting
      : _session.notice != null || _session.waiting != null
      ? _Stage.enter
      : _Stage.start;

  late final _rise = AnimationController(vsync: this, duration: opening)
    ..addStatusListener((status) => status.isCompleted && mounted ? setState(() {}) : null);
  late final _shut = _rise.drive(CurveTween(curve: const Interval(0.45 / 2.7, 1.05 / 2.7, curve: Curves.easeInOutCubic)));
  late final _gone = AnimationController(vsync: this, duration: Motion.long);
  late final _life = AppLifecycleListener(onHide: () => _next?.cancel(), onResume: _back);
  final _light = GlobalKey<SpotlightState>();

  late final _name = TextEditingController(text: _session.waiting);
  final _email = TextEditingController(), _password = TextEditingController();
  bool _shown = false;

  /// This page is signing in, so it stays until the home page has loaded.
  bool _own = false;

  @override
  void initState() {
    super.initState();
    _life;
    if (widget.invite case final token?) _session.invited(token);
    _back();
    if (_session.opened || Motion.still || _stage != _Stage.start) {
      _skip();
    } else {
      bowlThen(() => _rise.forward(from: 0.08).ignore());
    }
    _session.opened = true;
  }

  void _skip() {
    bowl.value = 1;
    _rise.value = 1;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Signed in by the page of a link that lies over this one.
    if (SessionScope.of(context).user != null && !_own) {
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? widget.done() : null);
    }
  }

  @override
  void dispose() {
    _next?.cancel();
    _life.dispose();
    for (final c in [_rise, _gone]) {
      c.dispose();
    }
    for (final c in [_name, _email, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  void _to(_Stage stage) {
    FocusScope.of(context).unfocus();
    _light.currentState?.home(top: true);
    if (stage == _Stage.join) _askWaits().ignore();
    setState(() {
      _seen = null;
      _stage = stage;
      _went = true;
    });
  }

  /// Another panel than the first one has been there.
  bool _went = false;

  // ---------- The ways to play ----------

  /// The one looked at, with its sentence.
  (String, String)? _seen;

  void _look(Spot spot, String title, String text) {
    if (_stage != _Stage.start) return;
    if (_seen?.$1 == title) return _home();
    setState(() => _seen = (title, text));
    _light.currentState!.look(spot);
  }

  void _home() {
    if (_seen == null) return;
    setState(() => _seen = null);
    _light.currentState!.home();
  }

  static const _immortal = 'Eight regions, each with a champion to beat. Win all eight crowns.';

  // ---------- The account ----------

  /// Somebody new has to be approved first. It is not said while the server has not answered.
  bool _waits = false;

  Future<void> _askWaits() async {
    if (_session.invite != null) return;
    final answer = await _session.api.call('GET', '/v1/sign-in/new');
    if (mounted) setState(() => _waits = answer['waits']);
  }

  Future<void> _join() async {
    await _session.accounts.create(_name.text.trim(), _email.text.trim());
    if (mounted) _to(_Stage.mailed);
  }

  Future<void> _enter() async {
    _own = true;
    try {
      await _session.signIn(_name.text.trim(), _password.text);
    } on Refused catch (e) {
      if (e.code != 'account_pending') rethrow;
      _pending();
    } finally {
      if (_session.user == null) _own = false;
    }
    if (mounted && _own) await _arrive();
  }

  /// Goes once the home page has loaded below.
  Future<void> _arrive() async {
    TextInput.finishAutofillContext();
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final mine = widget.mine();
    if (mine == null) return _leave();
    final loaded = Completer<void>();
    void look() {
      if ((mine.cups != null || mine.error != null) && !loaded.isCompleted) loaded.complete();
    }

    mine.addListener(look);
    look();
    await loaded.future.timeout(const Duration(seconds: 15), onTimeout: () {});
    if (!mounted) return;
    if (_session.user == null) {
      _own = false;
      return _to(_Stage.enter);
    }
    mine.removeListener(look);
    _leave();
  }

  void _leave() {
    FocusScope.of(context).unfocus();
    if (Motion.still) return widget.done();
    _gone.forward().whenComplete(widget.done).ignore();
  }

  // ---------- Waiting for approval ----------

  Timer? _next;
  DateTime? _checked;
  bool _checking = false, _lost = false;
  final _tries = <DateTime>[];

  void _pending() {
    _session.waitFor(_name.text.trim());
    if (!mounted) return;
    _checked = DateTime.now();
    _to(_Stage.waiting);
    _plan();
  }

  void _back() => _stage == _Stage.waiting ? _plan(soon: true) : null;

  /// After 5 seconds, 15, and then once a minute, and never more than 6 times in 5 minutes.
  void _plan({bool soon = false}) {
    _next?.cancel();
    final now = DateTime.now();
    _tries.removeWhere((t) => now.difference(t) > const Duration(minutes: 5));
    final wait = _tries.length >= 6
        ? const Duration(minutes: 5, seconds: 1) - now.difference(_tries.first)
        : Duration(
            seconds: soon
                ? 0
                : switch (_tries.length) {
                    0 => 5,
                    1 => 15,
                    _ => 60,
                  },
          );
    _next = Timer(wait, _check);
  }

  Future<void> _check() async {
    if (_checking || _stage != _Stage.waiting) return;
    _checking = true;
    _tries.add(DateTime.now());
    _own = true;
    try {
      await _session.letIn();
      if (mounted && _stage == _Stage.waiting) return await _arrive();
    } on NoAnswer {
      _again(lost: true);
    } on Refused catch (e) {
      if (e.code == 'account_pending' || e.status == 429 || e.status >= 500) return _again(lost: e.status >= 500);
      _own = false;
      _session.accounts.signOut().ignore();
      _session.waitFor(null);
      if (!mounted || _stage != _Stage.waiting) return;
      _session.notice = e.message;
      _to(_Stage.enter);
    } finally {
      _checking = false;
    }
  }

  bool _asking = false, _told = false;

  /// The same by hand. Within a minute the time of the last answer reads the same, so that the words have to change.
  Future<void> _press() async {
    setState(() => _asking = true);
    await _check();
    if (!mounted) return;
    setState(() {
      _asking = false;
      _told = true;
    });
  }

  void _again({bool lost = false}) {
    _own = false;
    if (!mounted || _stage != _Stage.waiting) return;
    setState(() {
      _lost = lost;
      if (!lost) _checked = DateTime.now();
    });
    _plan();
  }

  void _forget() {
    _next?.cancel();
    _tries.clear();
    _session.accounts.signOut().ignore();
    _session.waitFor(null);
    for (final c in [_name, _email, _password]) {
      c.clear();
    }
    _to(_Stage.start);
  }

  // ---------- The page ----------

  /// The height of the panel at the start: the map ends above it.
  double _foot = 0;
  Object? _footFor;

  /// While its text changes the panel is higher than it is at the start, never lower.
  double _footOf(BuildContext context, double now) {
    final page = (MediaQuery.sizeOf(context), MediaQuery.textScalerOf(context));
    if (_footFor != page || now < _foot || _foot == 0) _foot = now;
    _footFor = page;
    return _foot;
  }

  @override
  Widget build(BuildContext context) {
    final start = _stage == _Stage.start;
    final map = AbsorbPointer(
      absorbing: !start,
      child: ExcludeSemantics(
        excluding: !start,
        child: Spotlight(
          key: _light,
          // The panel gets a line longer than it is at the start.
          foot: _foot + MediaQuery.textScalerOf(context).scale(40),
          sample: sampleTeams[1],
          onDark: _home,
          child: WorldMap(
            title: appName,
            glory: 'Climb ten divisions',
            immortal: 'Eight crowns to win',
            regions: untouched,
            friendly: 'Cups with your friends',
            teams: sampleTeams,
            onGlory: () =>
                _look((Mode.glory, null), 'Glory', 'Take your franchise up ten divisions against other managers, season after season.'),
            onImmortal: () => _look((Mode.immortal, null), 'Immortal', _immortal),
            onRegion: (i) => _look((Mode.immortal, i), untouched[i].name, _immortal),
            onFriendly: () =>
                _look((Mode.friendly, null), 'Friendly', 'Play a cup with your friends: everyone buys a squad, then plays the league.'),
            rise: _rise,
          ),
        ),
      ),
    );
    // Over everything in the opening, and under the panel once it is the mark at the top left.
    final night = IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(painter: Night(bowl, _shut, MediaQuery.viewPaddingOf(context).top, menu: false), size: Size.infinite),
      ),
    );
    return PopScope(
      canPop: _seen == null && (start || _stage == _Stage.waiting),
      onPopInvokedWithResult: (done, _) {
        if (done || _gone.value > 0) return;
        _seen != null ? _home() : _to(_Stage.start);
      },
      child: FadeTransition(
        opacity: _gone.drive(Tween(begin: 1.0, end: 0.0).chain(CurveTween(curve: const Interval(0.55, 1)))),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Scaffold(
              resizeToAvoidBottomInset: false,
              extendBody: true,
              extendBodyBehindAppBar: true,
              appBar: AppBar(toolbarHeight: 64, backgroundColor: Colors.transparent, automaticallyImplyLeading: false),
              body: Stack(
                fit: StackFit.expand,
                children: [
                  Builder(
                    builder: (context) {
                      final p = MediaQuery.paddingOf(context);
                      return MediaQuery(
                        data: MediaQuery.of(context).copyWith(padding: p.copyWith(bottom: start ? _footOf(context, p.bottom) : _foot)),
                        child: map,
                      );
                    },
                  ),
                  if (_rise.isCompleted) night,
                ],
              ),
              // It is out before the home page shows through, or the text of both would mix.
              bottomNavigationBar: SlideTransition(
                position: _gone.drive(
                  Tween(
                    begin: Offset.zero,
                    end: const Offset(0, 1),
                  ).chain(CurveTween(curve: const Interval(0, 0.7, curve: Curves.easeInQuad))),
                ),
                child: _panel(),
              ),
            ),
            if (!_rise.isCompleted) ...[
              night,
              GestureDetector(behavior: HitTestBehavior.opaque, excludeFromSemantics: true, onTapDown: (_) => _skip()),
            ],
          ],
        ),
      ),
    );
  }

  Widget _panel() => switch (_stage) {
    _Stage.start => PanelCard(
      key: const ValueKey(_Stage.start),
      rise: _went ? null : _rise,
      foot: Choices([
        FilledButton(onPressed: () => _to(_Stage.join), child: const Text('Create account')),
        FilledButton(style: second, onPressed: () => _to(_Stage.enter), child: const Text('Sign in')),
      ]),
      children: [
        Turning(switch (_seen) {
          (final title, final text) => Column(
            key: ValueKey(title),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 4,
            children: [
              PanelTitle(title, back: _home),
              Text(text, style: soft),
            ],
          ),
          null => const PanelTitle('Buy your players at auction and win the world.'),
        }),
      ],
    ),
    _Stage.join => _form('Create account', _join, [
      _line(_name, 'Username', AutofillHints.newUsername),
      _line(_email, 'Email', AutofillHints.email, TextInputType.emailAddress),
      Text('We send you a link to choose a password. The account opens every Superboar game.', style: soft),
      if (_waits && _session.invite == null) Text('An administrator approves new people first.', style: soft),
    ]),
    _Stage.mailed => PanelCard(
      key: const ValueKey(_Stage.mailed),
      foot: FilledButton(onPressed: () => _to(_Stage.enter), child: const Text('Sign in')),
      children: [
        PanelTitle('Look at your mail', back: () => _to(_Stage.join)),
        Text('We sent a link to ${_email.text.trim()}. Open it to choose a password, then come back and sign in.', style: soft),
      ],
    ),
    _Stage.enter => _form(
      'Sign in',
      _enter,
      [
        if (_session.notice ??
                (_session.waiting == null ? null : 'Your account is waiting for approval. You get an email once you can sign in.')
            case final notice?)
          Notice(notice, warn: true),
        _line(_name, 'Username or email', AutofillHints.username),
        _secret(),
      ],
      FilledButton(
        style: second,
        onPressed: () => openSheet<void>(
          context,
          Fill('Forgot your password?', [line('name', 'Username or email', start: _name.text.trim())], 'Send the link', (v) async {
            await _session.accounts.forgotten(v['name']);
            if (mounted) say(context, 'If there is such an account, a link is on its way.');
          }, about: 'We send you a link to choose a new password.'),
        ),
        child: const Text('Forgot your password?'),
      ),
    ),
    _Stage.waiting => PanelCard(
      key: const ValueKey(_Stage.waiting),
      foot: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Go('Check again', _press),
          FilledButton(style: second, onPressed: _forget, child: const Text('Use another account')),
        ],
      ),
      children: [
        const PanelTitle('Waiting for approval'),
        Text(
          'An administrator looks at every new account, and has not approved ${_name.text.trim()} yet. '
          'You get an email, and this page goes on by itself.',
          style: soft,
        ),
        Text(
          _asking
              ? 'Asking the server'
              : _lost
              ? 'No answer from the server. It is asked again.'
              : '${_told ? 'Not approved yet. ' : ''}Last asked at ${timeText(context, _checked ?? DateTime.now())}',
          style: soft,
        ),
      ],
    ),
  };

  Widget _form(String title, Future<void> Function() go, List<Widget> lines, [Widget? more]) => AutofillGroup(
    key: ValueKey(title),
    child: PanelCard(
      foot: Go(title, go, key: _button, inline: true),
      children: [
        PanelTitle(title, back: () => _to(_Stage.start)),
        ...lines,
        ?more,
      ],
    ),
  );

  Widget _line(TextEditingController text, String name, String fill, [TextInputType? keys]) => Named(
    name,
    TextField(controller: text, keyboardType: keys, autocorrect: false, textInputAction: TextInputAction.next, autofillHints: [fill]),
  );

  final _button = GlobalKey<GoState>();

  Widget _secret() => Named(
    'Password',
    TextField(
      controller: _password,
      obscureText: !_shown,
      onSubmitted: (_) => _button.currentState?.press(),
      autofillHints: const [AutofillHints.password],
      decoration: InputDecoration(
        suffixIcon: IconButton(
          tooltip: _shown ? 'Hide password' : 'Show password',
          icon: Icon(_shown ? Icons.visibility_off : Icons.visibility, color: Shade.onSea),
          onPressed: () => setState(() => _shown = !_shown),
        ),
      ),
    ),
  );
}
