/// What the pages of the Gullyverse share: the world, the career of this person, and the way to change it.
library;

import 'package:flutter/widgets.dart';

import 'cup.dart';
import 'franchise.dart';
import 'frame.dart';
import 'models.dart';
import 'seen.dart';
import 'widgets.dart' show open;

/// Every change answers with the whole career.
typedef Verse = ({
  World world,
  Career career,
  Future<Career> Function(String method, String path, [Json? body]) act,
  void Function(int cup) open,
});

/// For a page that shows the career, and asks for it itself: it is there at once as it was known last.
mixin Verses<T extends StatefulWidget> on State<T>, Asks<T> {
  late World? world = switch (Frame.around(context)?.mine.world) {
    null => session.api.held.last('/v1/gullyverse/world') as Json?,
    final known => known.j,
  } as World?;
  late Career? career = (session.api.held.last('/v1/gullyverse') as Json? ?? Frame.around(context)?.mine.career?.j) as Career?;
  String? error;
  int _asked = 0;

  @override
  bool get failed => error != null;

  @override
  Future<void> load() async {
    try {
      await ask(again: false);
    } on Exception catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> ask({bool again = true}) async {
    final asked = ++_asked;
    final world = this.world ?? World(await session.api.get('/v1/gullyverse/world'));
    final career = Career(await session.api.get('/v1/gullyverse', again: again));
    if (!mounted || asked != _asked) return;
    setState(() {
      this.world = world;
      this.career = career;
      error = null;
    });
  }

  Future<Career> act(String method, String path, [Json? body]) async {
    final career = Career(await session.api.call(method, '/v1/gullyverse/$path', body: body));
    _asked++;
    answered();
    if (mounted) setState(() => this.career = career);
    return career;
  }

  /// Opens a tournament over this page, which is there again on the way back.
  void enter(int cup) => open<void>(context, CupPage(CupLink(cup), room: Frame.around(context)?.mine.rooms[cup])).ignore();

  /// Creates the franchise, or changes it.
  void found({bool glory = false}) =>
      open<void>(context, FranchisePage(world!, (body) => act('PUT', 'franchise', body), own: career!.franchise, glory: glory)).ignore();

  Verse get verse => (world: world!, career: career!, act: act, open: enter);
}
