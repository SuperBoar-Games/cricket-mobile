/// The optional on-device auctioneer and the gavel for confirmed results.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'room.dart';
import 'session.dart';
import 'theme.dart';

class AuctionAudio extends StatefulWidget {
  const AuctionAudio(this.room, {super.key});
  final Room room;

  @override
  State<AuctionAudio> createState() => _AuctionAudioState();
}

class _AuctionAudioState extends State<AuctionAudio> with WidgetsBindingObserver {
  static const _phone = MethodChannel('cricket/phone');
  late final Session _session = context.session;
  bool _on = false, _visible = false, _allowed = false;
  Timer? _clock;
  (int, String?)? _lot;
  (int?, int?)? _bid;
  (int, String?, DateTime?)? _countdown;
  int _said = 0, _sales = 0;

  bool get _active =>
      _on && _visible && _allowed && (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) == AppLifecycleState.resumed;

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

  void _watch({bool stop = false}) {
    if (stop || !_active) {
      if (_clock != null) _phone.invokeMethod<void>('stopAuctionSpeech').ignore();
      _clock?.cancel();
      _clock = null;
      return;
    }
    if (_clock != null) return;
    final cup = widget.room.cup, current = cup.auction;
    _sales = cup.results.length;
    _lot = current == null ? null : (current.round, current.player);
    _bid = (current?.leader, current?.price);
    _countdown = null;
    _said = 0;
    _clock = Timer.periodic(const Duration(milliseconds: 150), (_) => _closing());
  }

  void _speak(String text, {bool after = false}) {
    if (!_active) return;
    final initials = text.replaceAllMapped(RegExp(r'[A-Z]{2,4}'), (m) => m[0]!.split('').join(' '));
    _phone.invokeMethod<void>('auctionSpeech', {'text': initials, 'after': after}).ignore();
  }

  void _introduce(Lot lot, {bool after = false}) {
    if (lot.player case final id?) {
      _speak('Next in the set is ${_session.players[id]?.name ?? 'the next player'}.', after: after);
    }
  }

  void _changed() {
    if (!_active) return;
    final cup = widget.room.cup, lot = cup.auction;
    final result = cup.results.length > _sales ? cup.results.firstOrNull : null;
    _sales = cup.results.length;
    if (result != null) {
      _session.play('gavel');
      final team = cup.team(result.team);
      _speak(team == null ? 'Unsold.' : 'Sold to ${team.name}, ${money(result.price ?? 0)}. Thank you.');
    }
    if (lot == null || lot.phase != 'bidding' || lot.paused) {
      _countdown = null;
      if (lot?.paused == true && result == null) _phone.invokeMethod<void>('stopAuctionSpeech').ignore();
      return;
    }
    final next = (lot.round, lot.player), bid = (lot.leader, lot.price);
    if (next != _lot) {
      _lot = next;
      _introduce(lot, after: result != null);
    } else if (result == null && bid != _bid && lot.leader != null && lot.price != null) {
      final team = cup.team(lot.leader);
      if (team != null) _speak('${money(lot.price!)} with ${team.name}. Any advance?');
    }
    _bid = bid;
    _closing();
  }

  void _closing() {
    if (!_active) return;
    final lot = widget.room.cup.auction;
    if (lot == null || lot.paused || lot.phase != 'bidding' || lot.endsAt == null) return;
    final current = (lot.round, lot.player, lot.endsAt);
    if (current != _countdown) {
      _countdown = current;
      _said = 0;
    }
    final left = lot.endsAt!.millisecondsSinceEpoch - _session.link.now;
    final call = left <= 0
        ? 0
        : left <= 2000
        ? 2
        : left <= 4000
        ? 1
        : 0;
    if (call <= _said) return;
    _said = call;
    _speak(call == 1 ? 'Going once.' : 'Going twice.');
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: TextButton.icon(
      onPressed: !_allowed
          ? null
          : () {
              setState(() => _on = !_on);
              _watch();
              final lot = widget.room.cup.auction;
              if (_active && lot != null && !lot.paused && lot.phase == 'bidding') _introduce(lot);
            },
      icon: Icon(_on && _allowed ? Icons.volume_up_outlined : Icons.volume_off_outlined),
      label: Text(_on && _allowed ? 'Mute auctioneer' : 'Enable auctioneer'),
    ),
  );
}
