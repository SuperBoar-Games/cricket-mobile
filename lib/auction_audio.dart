/// The optional auctioneer. Named calls retain the device voice. Additional
/// recorded calls use confirmed public changes and never participate in bidding.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'auction_commentary.dart';

import 'room.dart';
import 'session.dart';
import 'theme.dart';

class AuctionAudio extends StatefulWidget {
  const AuctionAudio(this.room, {super.key, this.child});
  final Room room;
  final Widget? child;
  @override
  State<AuctionAudio> createState() => _AuctionAudioState();
}

class _AudioScope extends InheritedWidget {
  const _AudioScope(this.on, this.allowed, this.toggle, {required super.child});
  final bool on, allowed;
  final VoidCallback toggle;
  @override
  bool updateShouldNotify(_AudioScope old) => on != old.on || allowed != old.allowed;
}

class AuctionAudioButton extends StatelessWidget {
  const AuctionAudioButton(this.room, {super.key});
  final Room room;
  @override
  Widget build(BuildContext context) {
    final host = context.dependOnInheritedWidgetOfExactType<_AudioScope>();
    if (host == null) return AuctionAudio(room);
    return Align(
      alignment: Alignment.centerRight,
      child: TextButton.icon(
        onPressed: host.allowed ? host.toggle : null,
        icon: Icon(host.on && host.allowed ? Icons.volume_up_outlined : Icons.volume_off_outlined),
        label: Text(host.on && host.allowed ? 'Mute auctioneer' : 'Enable auctioneer'),
      ),
    );
  }
}

typedef _Pending = ({AuctionCall line, String player, int offered, int expires});

class _AuctionAudioState extends State<AuctionAudio> with WidgetsBindingObserver {
  static const _phone = MethodChannel('cricket/phone');
  late final Session _session = context.session;
  bool _on = true, _visible = false, _allowed = false, _loading = false, _trying = false;
  Timer? _clock;
  AuctionCalls? _catalog;
  AuctionFrame? _seen;
  _Pending? _pending;
  int _said = 0, _lastBid = 0, _quietUntil = 0, _clipUntil = 0, _retry = 0;
  bool _timerComment = false, _protectSale = false, _checkingSpeech = false;
  int? _speechStarted;
  int _coreVersion = 0;
  int get _now => _session.link.now;
  bool get _active =>
      _on && _visible && _allowed && (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) == AppLifecycleState.resumed;
  AuctionFrame? _read() =>
      widget.room.loaded ? AuctionFrame((cup: widget.room.cup, lot: widget.room.cup.auction, version: widget.room.version)) : null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.room.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.valuesOf(context).enabled;
    _allowed = SessionScope.of(context).hears(.matches);
    _watch();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _watch();
  @override
  void dispose() {
    widget.room.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    _watch(stop: true);
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    if (_loading || _catalog != null) return;
    _loading = true;
    try {
      final catalogue = AuctionCalls.read(await widget.room.api.get('/v1/auction-commentary'));
      if (!mounted || !_active) return;
      _catalog = catalogue;
      if (catalogue != null) {
        for (final line in catalogue.lines.where((l) => {'A001', 'A071', 'A081', 'A095'}.contains(l.id))) {
          if (line.clip case final file?) _session.voices.prepareAuction(file).ignore();
        }
      }
    } on Exception {
      // Older servers still have the complete on-device auctioneer.
    } finally {
      _loading = false;
    }
  }

  void _watch({bool stop = false}) {
    if (stop || !_active) {
      if (_clock != null) {
        _discard();
        _phone.invokeMethod<void>('stopAuctionSpeech').ignore();
      }
      _clock?.cancel();
      _clock = null;
      return;
    }
    if (_clock != null) return;
    _seen = _read();
    _said = 0;
    _lastBid = _now;
    _timerComment = false;
    _clock = Timer.periodic(const Duration(milliseconds: 150), (_) => _tick());
    _loadCatalog().ignore();
    if (_seen case final frame? when frame.phase == 'bidding' && !frame.paused) _introduce(frame);
  }

  void _discard() {
    if (_pending != null) _stats.discarded++;
    _pending = null;
    if (_clipUntil > _now || _trying) {
      if (_clipUntil > _now) _stats.interrupted++;
      _session.voices.stop();
    }
    if (_speechStarted case final start?) {
      _phone.invokeMethod<void>('stopAuctionSpeech').ignore();
      _stats.duration(_now - start);
      _speechStarted = null;
    }
    _clipUntil = 0;
  }

  void _speak(String text, {bool after = false, bool sale = false}) {
    if (!_active) return;
    _discard();
    _quietUntil = _now + 300;
    final spoken = text.replaceAllMapped(RegExp(r'\b[A-Z]{2,4}\b'), (m) => m[0]!.split('').join(' '));
    if (sale) _protectSale = true;
    if (_protectSale && !sale && !after) {
      final at = ++_coreVersion;
      _phone.invokeMethod<bool>('auctionVoiceBusy').then((busy) {
        if (!_active || !mounted || at != _coreVersion || busy == true) return;
        _protectSale = false;
        _phone.invokeMethod<void>('auctionSpeech', {'text': spoken, 'after': false}).ignore();
      }).ignore();
    } else {
      _coreVersion++;
      _phone.invokeMethod<void>('auctionSpeech', {'text': spoken, 'after': after}).ignore();
    }
  }

  void _introduce(AuctionFrame frame, {bool after = false}) {
    if (frame.player case final id?) _speak('Next in the set is ${_session.players[id]?.name ?? 'the next player'}.', after: after);
  }

  void _changed() {
    if (!_active) return;
    final current = _read(), old = _seen;
    if (current == null) {
      _seen = null;
      _discard();
      _phone.invokeMethod<void>('stopAuctionSpeech').ignore();
      return;
    }
    if (old != null && current.version <= old.version) return;
    _seen = current;
    // Reconnects may jump over numerous lots; establish the current baseline.
    if (old == null || current.version != old.version + 1) {
      _discard();
      _phone.invokeMethod<void>('stopAuctionSpeech').ignore();
      _lastBid = _now;
      _said = 0;
      _timerComment = false;
      return;
    }
    final events = current.changes(old);
    final result = current.sales == old.sales + 1 ? widget.room.cup.results.firstOrNull : null;
    final same = current.sameLot(old);
    if (!same || current.end != old.end || events.contains('BID_ACCEPTED') || current.paused != old.paused) {
      _discard();
      _said = 0;
      _lastBid = _now;
      _timerComment = false;
    }
    if (result != null) {
      _session.play('gavel');
      final buyer = widget.room.cup.team(result.team);
      _speak(buyer == null ? 'Unsold.' : 'Sold to ${buyer.name}, ${money(result.price ?? 0)}. Thank you.', sale: true);
    }
    if (current.paused && result == null) {
      _phone.invokeMethod<void>('stopAuctionSpeech').ignore();
      return;
    }
    if (current.running && current.phase == 'bidding' && !current.paused) {
      if (!same) {
        _introduce(current, after: result != null);
      } else if (events.contains('BID_ACCEPTED') && result == null) {
        final team = widget.room.cup.team(current.leader);
        if (team != null) _speak('${money(current.price!)} with ${team.name}. Any advance?');
      }
    }
    if (old.running && !current.running && widget.room.cup.j['commentarySquadsComplete'] == true) {
      _offer({'A100'}, {'AUCTION_COMPLETED'}, '');
    } else if (result != null && result.player == old.player) {
      _offer(old.ids, {result.team == null ? 'PLAYER_UNSOLD' : 'PLAYER_SOLD'}, result.player);
    } else {
      _offer(current.ids, events, current.player ?? '');
    }
    _tick();
  }

  final _stats = AuctionAudioStats();

  void _offer(Set<String> ids, Set<String> events, String player, {bool timer = false}) {
    final frame = _seen, now = _now;
    if (frame == null || events.isEmpty || ids.isEmpty || _catalog == null) return;
    final left = frame.running && frame.phase == 'bidding' && frame.end != null ? frame.end! - now : null;
    final available = left == null ? 8000 : left - 4000;
    final call = _catalog!.choose(ids, events, player: player, now: now, availableMs: available, idleMs: now - _lastBid, remainingMs: left);
    if (call == null || _pending != null && _pending!.line.priority <= call.priority) return;
    if (_pending != null) _stats.discarded++;
    _pending = (line: call, player: player, offered: now, expires: now + (available < 8000 ? available : 8000));
    if (timer) _timerComment = true;
    if (call.clip case final file?) _session.voices.prepareAuction(file).ignore();
  }

  void _tick() {
    if (!_active) return;
    final frame = _seen, now = _now;
    if (frame == null || frame.paused) return;
    if (frame.running && frame.phase == 'bidding' && frame.end != null) {
      final left = frame.end! - now;
      final call = left <= 0
          ? 0
          : left <= 2000
          ? 2
          : left <= 4000
          ? 1
          : 0;
      if (call > _said) {
        _said = call;
        _speak(call == 1 ? 'Going once.' : 'Going twice.');
      } else if (left > 4000 && !_timerComment && _pending == null && _catalog != null && now >= _retry) {
        _retry = now + 500;
        _offer(frame.ids, {'NO_BID_ACTIVITY', 'COUNTDOWN_STARTED'}, frame.player ?? '', timer: true);
      }
    }
    _measureSpeech().ignore();
    _playPending().ignore();
  }

  Future<void> _measureSpeech() async {
    final started = _speechStarted;
    if (started == null || _checkingSpeech) return;
    _checkingSpeech = true;
    try {
      final busy = await _phone.invokeMethod<bool>('auctionVoiceBusy');
      if (!mounted || started != _speechStarted) return;
      if (busy != true || _now >= _clipUntil) {
        if (busy == true) _phone.invokeMethod<void>('stopAuctionSpeech').ignore();
        _stats.duration(_now - started);
        _speechStarted = null;
        _clipUntil = 0;
      }
    } finally {
      _checkingSpeech = false;
    }
  }

  Future<void> _playPending() async {
    final pending = _pending, now = _now;
    if (pending == null || _trying || now < _quietUntil || now < _clipUntil) return;
    bool current() => mounted && _active && _pending == pending && _now + pending.line.budgetMs <= pending.expires;
    if (!current()) {
      _pending = null;
      _stats.discarded++;
      return;
    }
    _trying = true;
    try {
      final clip = pending.line.clip;
      int? actual;
      if (clip != null) {
        try {
          actual = await _session.voices.playAuction(clip, current);
        } on Exception {
          _stats.failed++;
        }
        if (!current()) return;
      }
      if (actual == null) {
        if (!current()) return;
        final started = await _phone.invokeMethod<bool>('auctionReaction', {'text': pending.line.text});
        if (!current()) return;
        if (started != true) {
          _quietUntil = _now + 250;
          return;
        }
        _speechStarted = _now;
      } else {
        _stats.duration(actual);
      }
      _pending = null;
      _clipUntil = _now + (actual ?? pending.line.budgetMs);
      _catalog?.played(pending.line, pending.player, _now);
      _stats.played(pending.line, _now - pending.offered);
    } on Exception {
      if (_pending == pending) {
        _pending = null;
        _stats.failed++;
      }
    } finally {
      _trying = false;
    }
  }

  void _toggle() {
    setState(() => _on = !_on);
    if (_on) {
      _stats.enabled++;
    } else {
      _stats.muted++;
    }
    _watch();
    final current = _seen;
    if (_active && current != null && !current.paused && current.phase == 'bidding') _introduce(current);
  }

  @override
  Widget build(BuildContext context) => _AudioScope(_on, _allowed, _toggle, child: widget.child ?? AuctionAudioButton(widget.room));
}
