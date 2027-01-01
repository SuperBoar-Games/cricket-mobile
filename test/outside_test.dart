/// The app opened by a link: whatever becomes of its page, a tap leads to Home, or without an account to the start page.
library;

import 'dart:async';
import 'dart:io';

import 'package:cricket/api.dart';
import 'package:cricket/buzz.dart';
import 'package:cricket/cup.dart';
import 'package:cricket/cup_teams.dart';
import 'package:cricket/first.dart';
import 'package:cricket/fixture.dart';
import 'package:cricket/frame.dart';
import 'package:cricket/front.dart';
import 'package:cricket/link.dart';
import 'package:cricket/main.dart';
import 'package:cricket/match.dart';
import 'package:cricket/match_room.dart';
import 'package:cricket/models.dart';
import 'package:cricket/organise.dart';
import 'package:cricket/room.dart';
import 'package:cricket/session.dart';
import 'package:cricket/watch.dart';
import 'package:cricket/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

enum _End {
  loading(null),
  failed('This did not load'),
  gone('This page cannot be shown');

  const _End(this.says);
  final String? says;
}

/// What a link asks for ends as [end] says. Nothing else is answered.
class _Api extends FakeApi {
  _Api(this.end);
  final _End end;

  @override
  Future<dynamic> call(String method, String path, {Json? body, Duration within = const Duration(seconds: 10), Kept? kept}) =>
      switch (end) {
        _ when !path.contains('takeover') && !path.contains('/watch/links/') => throw const NoAnswer(),
        _End.loading => Completer<dynamic>().future,
        _End.failed => throw const NoAnswer(),
        _End.gone => throw const Refused(404, 'gone', 'This link does not work.'),
      };
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('cricket/phone'),
      (_) async => null,
    );
  });

  // While something loads, its ring never rests.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  void refuse(Watcher watcher, _End end) {
    if (end == _End.loading) return;
    watcher.receive({
      'type': 'error',
      'error': {'code': end == _End.gone ? 'no_cup' : 'internal', 'message': 'No.'},
    });
  }

  Future<Session> start(WidgetTester tester, _End end, {String route = '/', bool known = true}) async {
    tester.view
      ..physicalSize = const Size(720, 1280)
      ..devicePixelRatio = 2;
    tester.platformDispatcher.defaultRouteNameTestValue = route;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final s = session(_Api(end))..opened = true;
    if (!known) s.user = null;
    await tester.pumpWidget(App(s));
    await settle(tester);
    return s;
  }

  Future<void> back(WidgetTester tester, Type page, _End end, {Type to = Frame}) async {
    await settle(tester);
    expect(find.byType(page), findsOneWidget);
    if (end.says case final says?) expect(find.text(says), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
    expect(find.byType(page), findsNothing);
    expect(find.byType(to).hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  for (final end in _End.values) {
    for (final host in ['', 'cricket://open', 'https://cricket.example']) {
      testWidgets('a cup by $host/cups/7, ${end.name}', (tester) async {
        final s = await start(tester, end, route: '$host/cups/7?code=ABC123');
        refuse((s.link as DeadLink).watcher, end);
        await back(tester, CupPage, end);
      });
    }

    testWidgets('a team to take over, ${end.name}', (tester) async {
      await start(tester, end, route: 'cricket://open/cups/7/takeover?code=abc');
      await back(tester, TakeOverPage, end);
    });

    for (final known in [true, false]) {
      testWidgets('a cup to watch, ${end.name}, ${known ? 'signed in' : 'without an account'}', (tester) async {
        await start(tester, end, route: 'cricket://open/watch/abc', known: known);
        await back(tester, WatchPage, end, to: known ? Frame : FirstPage);
      });
    }

    testWidgets('a cup by a link while the app is open, ${end.name}', (tester) async {
      final s = await start(tester, end);
      await tester.binding.handlePushRoute('cricket://open/cups/7');
      await settle(tester);
      refuse((s.link as DeadLink).watcher, end);
      await back(tester, CupPage, end);
    });

    testWidgets('a match by its address on the website, ${end.name}', (tester) async {
      final s = await start(tester, end, route: 'https://cricket.example/matches/2');
      expect(tester.widget<MatchPage>(find.byType(MatchPage)).match, 2);
      refuse((s.link as DeadLink).watcher as MatchRoom, end);
      await back(tester, MatchPage, end);
    });

    // No link leads to these: they lie on another page always.
    testWidgets('a match, ${end.name}', (tester) async {
      final s = await start(tester, end);
      open<void>(tester.element(find.byType(FrontPage)), const MatchPage(2)).ignore();
      await settle(tester);
      refuse((s.link as DeadLink).watcher as MatchRoom, end);
      await back(tester, MatchPage, end);
    });

    for (final (name, page, shown) in [
      ('Gully Buzz', BuzzPage.new, find.byType(BuzzPage)),
      ('a match of a cup', (Room r) => FixturePage(r, 2), find.byType(FixturePage)),
      ('a team', null, find.text('Team')),
    ]) {
      // Their cup has loaded before one can open them.
      if (end == _End.loading) continue;
      testWidgets('$name, ${end.name}', (tester) async {
        final s = await start(tester, end), home = tester.element(find.byType(FrontPage));
        final room = Room(s.api, s.link, 1, me: 1)..receive(cupMessage());
        page == null ? showSquad(home, room, 1) : open<void>(home, page(room)).ignore();
        await settle(tester);
        refuse(room, end);
        await settle(tester);
        expect(shown, findsOneWidget);
        expect(find.text(end.says!), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await settle(tester);
        expect(shown, findsNothing);
        expect(find.byType(Frame).hitTestable(), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        room.dispose();
      });
    }
  }

  test('Android hands over the addresses that have a page here', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(
      [for (final m in RegExp('android:pathPrefix="(.+?)"').allMatches(manifest)) m[1]],
      ['/cups/', '/glory/cups/', '/matches/', '/watch/', '/join/'],
    );
  });

  testWidgets('a link that is copied is the address on the website', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      SessionScope(
        session: session(FakeApi()),
        child: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(address(context, '/cups/7', 'ABC123'), 'http://test/cups/7?code=ABC123');
    expect(address(context, '/watch/abc'), 'http://test/watch/abc');
  });
}
