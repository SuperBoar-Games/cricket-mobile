/// The first open: from the launcher's picture to the home page, and what can go wrong on the way.
library;

import 'dart:io';

import 'package:cricket/api.dart';
import 'package:cricket/first.dart';
import 'package:cricket/first_parts.dart';
import 'package:cricket/frame.dart';
import 'package:cricket/models.dart';
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

final _world = {
  'regions': [
    {'id': 'mayavan', 'name': 'Mayavan', 'pitch': 'green', 'climate': 2, 'philosophy': 'Spin Dynasty'},
  ],
  'divisions': [for (var i = 1; i <= 10; i++) 'Tier $i'],
};

Json _career(Json? franchise) => {
  'franchise': franchise == null ? null : {...franchise, 'id': 1, 'division': 10, 'bestDivision': 10, 'season': 1, 'squad': <Json>[]},
  'tournaments': <Json>[],
  'current': {'glory': null, 'immortal': null},
  'crowns': <String>[],
  'waiting': {'division': 0, 'since': null, 'champions': 0, 'championsSince': null},
  'you': {
    'enterSeason': {'allowed': franchise != null},
  },
};

class _Server {
  bool pending = false, lost = false;
  Json? franchise;

  /// What the sign-in service says to a password.
  (int, Json)? refused;

  late final accounts = FakeAccounts(
    (path, _) => lost
        ? throw const SocketException('lost')
        : path == '/oauth/authorize-challenge'
        ? refused
        : null,
  );

  int get asked => api.asked.where((a) => a.$1 == 'POST /v1/sign-in/app').length;

  late final api = FakeApi({
    'POST /v1/sign-in/app': (body) => lost
        ? throw const NoAnswer()
        : pending && body!['invite'] == null
        ? throw const Refused(403, 'account_pending', 'Your account is waiting for approval.')
        : {
            'user': {'id': 9, 'name': 'nila'},
          },
    'GET /v1/sign-in/new': (_) => lost ? throw const NoAnswer() : {'waits': pending},
    'GET /v1/gullyverse': (_) => _career(franchise),
    'GET /v1/gullyverse/world': (_) => _world,
    'GET /v1/cups?limit=50': (_) => {'cups': <Json>[], 'more': false},
    'GET /v1/inbox': (_) => {'unread': 0},
    'GET /v1/players': (_) => {'players': <Json>[], 'sets': <String>[]},
  });
}

void main() {
  setUpAll(() async {
    for (final font in ['InstrumentSans', 'RobotoCondensed']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('cricket/phone'),
      (_) async => null,
    );
  });

  Future<Session> show(
    WidgetTester tester,
    _Server server, {
    String? invite,
    Size size = const Size(360, 640),
    double text = 1,
    bool still = false,
    void Function(Session)? before,
  }) async {
    tester.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2
      ..viewPadding = const FakeViewPadding(top: 48, bottom: 48)
      ..padding = const FakeViewPadding(top: 48, bottom: 48);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    if (still) tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final s = session(server.api, server.accounts)..user = null;
    before?.call(s);
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(
          theme: theme,
          home: Entry(invite: invite),
        ),
      ),
    );
    return s;
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.widgetWithText(FilledButton, label);

  Future<void> fill(WidgetTester tester, List<String> words) async {
    for (final (i, word) in words.indexed) {
      await tester.enterText(find.byType(TextField).at(i), word);
    }
    await tester.pumpAndSettle();
  }

  /// A new account, up to the page that asks for its password.
  Future<void> create(WidgetTester tester) async {
    await tap(tester, button('Create account'));
    await fill(tester, ['nila', 'nila@example.com']);
    await tap(tester, button('Create account'));
    expect(find.textContaining('nila@example.com'), findsOneWidget);
    await tap(tester, button('Sign in'));
    expect(find.text('nila'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'long enough');
    await tester.pumpAndSettle();
  }

  Future<void> end(WidgetTester tester, Session s) async {
    s
      ..user = null
      ..link.close();
    await tester.pumpWidget(const SizedBox());
    // The connection that never comes gives up.
    await tester.pump(const Duration(seconds: 12));
  }

  for (final (size, text) in [
    (const Size(360, 640), 1.0),
    (const Size(360, 640), 2.0),
    (const Size(360, 640), 3.0),
    (const Size(800, 1280), 1.0),
  ]) {
    testWidgets('from nothing to home once the account is approved, $size, text x$text', (tester) async {
      final server = _Server()..pending = true;
      final s = await show(tester, server, size: size, text: text);
      await tester.pumpAndSettle();
      await create(tester);
      tester.view
        ..viewInsets = const FakeViewPadding(bottom: 520)
        ..padding = const FakeViewPadding(top: 48);
      await tester.pumpAndSettle();
      // Neither the line being typed in nor, when scrolled to, the button is under the keyboard.
      final edge = size.height - 260;
      expect(tester.getBottomLeft(find.byType(TextField).last).dy, lessThanOrEqualTo(edge));
      await tester.ensureVisible(button('Sign in'));
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(button('Sign in')).dy, lessThanOrEqualTo(edge));
      await tester.tap(button('Sign in'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      tester.view.viewInsets = FakeViewPadding.zero;
      expect(find.text('Waiting for approval'), findsOneWidget);
      expect(s.waiting, 'nila');
      await tester.pumpAndSettle();
      final asked = server.asked;
      await tester.ensureVisible(button('Check again'));
      await tester.tap(button('Check again'));
      await tester.pump();
      expect(server.asked, asked + 1);
      expect(find.text('Waiting for approval'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.textContaining('Not approved yet. Last asked at'), findsOneWidget);
      server.pending = false;
      await tester.ensureVisible(button('Check again'));
      await tester.tap(button('Check again'));
      await tester.pumpAndSettle();
      expect(s.waiting, isNull);
      expect(find.byType(FirstPage), findsNothing);
      expect(find.byType(Frame), findsOneWidget);
      expect(find.text('Your first match'), findsOneWidget);
      await end(tester, s);
    });
  }

  /// The stumps have stood and are bowled now.
  Future<void> bowled(WidgetTester tester) async {
    for (final part in [settling, bowling]) {
      await tester.pump();
      await tester.pump(part + const Duration(milliseconds: 1));
    }
    await tester.pump();
  }

  double ball(WidgetTester tester) =>
      tester.widgetList<CustomPaint>(find.byType(CustomPaint)).map((w) => w.painter).whereType<Night>().single.bowl.value;

  testWidgets('signed in, the stumps are bowled over a page that loads meanwhile, once', (tester) async {
    final server = _Server();
    final s = await show(tester, server, before: (s) => s.user = User(const {'id': 9, 'name': 'nila'}));
    await tester.pump();
    expect(server.api.asked, contains(('GET /v1/gullyverse', null)));
    expect(find.byType(Bowled), findsOneWidget);
    expect(find.byType(Frame), findsOneWidget);
    expect(ball(tester), 0);
    await bowled(tester);
    // It ends at the mark, and only then the page is uncovered.
    expect(ball(tester), 1);
    expect(find.byType(Bowled), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 751));
    await tester.pump();
    expect(find.byType(Bowled), findsNothing);
    expect(find.text('Your first match').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: const Entry()),
      ),
    );
    expect(find.byType(Bowled), findsNothing);
    await end(tester, s);
  });

  testWidgets('a tap ends the bowling at any time', (tester) async {
    for (final wait in [Duration.zero, const Duration(milliseconds: 500)]) {
      final s = await show(tester, _Server(), before: (s) => s.user = User(const {'id': 9, 'name': 'nila'}));
      await tester.pump();
      await tester.pump(wait);
      await tester.tapAt(const Offset(180, 300));
      await tester.pump();
      expect(find.byType(Bowled), findsNothing);
      await tester.pumpAndSettle();
      expect(find.byType(Frame), findsOneWidget);
      await end(tester, s);
    }
  });

  testWidgets('no bowling without animations, over the page of a link, or for a session that has ended', (tester) async {
    void nila(Session s) => s.user = User(const {'id': 9, 'name': 'nila'});
    final still = await show(tester, _Server(), still: true, before: nila);
    expect(find.byType(Bowled), findsNothing);
    await end(tester, still);
    tester.platformDispatcher.clearAllTestValues();

    final s = session(_Server().api);
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(
          theme: theme,
          home: const Entry(page: Scaffold(body: Text('A cup'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('A cup').hitTestable(), findsOneWidget);
    expect(find.byType(Bowled, skipOffstage: false), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('A cup'), findsNothing);
    expect(find.byType(Frame), findsOneWidget);
    expect(find.byType(Bowled), findsNothing);
    await end(tester, s);

    final ended = await show(tester, _Server(), before: nila);
    await tester.pump();
    ended
      ..user = null
      ..notice = 'Your session has ended. Please sign in again.'
      ..notifyListeners();
    await tester.pumpAndSettle();
    expect(find.byType(FirstPage), findsOneWidget);
    expect(find.byType(Bowled), findsNothing);
    await end(tester, ended);
  });

  testWidgets('the opening is over in four seconds, at once with a tap, and is not played again', (tester) async {
    final s = await show(tester, _Server());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    double top() => tester.getTopLeft(button('Create account')).dy;
    final low = top();
    await tester.tapAt(const Offset(180, 300));
    await tester.pump();
    expect(top(), lessThan(low));
    final there = top();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: const Entry()),
      ),
    );
    expect(top(), there);
    s.opened = false;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: const Entry()),
      ),
    );
    await tester.pump();
    await bowled(tester);
    expect(ball(tester), 1);
    expect(top(), greaterThan(there));
    await tester.pump(const Duration(milliseconds: 2500));
    expect(top(), there);
    await end(tester, s);
  });

  testWidgets('without animations the scene is there at once', (tester) async {
    final s = await show(tester, _Server(), still: true);
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.getBottomLeft(button('Sign in')).dy, lessThan(640));
    await end(tester, s);
  });

  testWidgets('the camera goes to an island and back, without the server', (tester) async {
    final server = _Server()..lost = true, s = await show(tester, server);
    await tester.pumpAndSettle();
    final island = find.text('Haritpur'), before = tester.getSize(find.byType(Entry));
    final wide = tester.getRect(island).width;
    await tester.tapAt(tester.getCenter(island) - const Offset(0, 40));
    await tester.pumpAndSettle();
    expect(find.textContaining('Win all eight crowns'), findsOneWidget);
    expect(tester.getRect(island.first).width, greaterThan(wide * 1.2));
    expect(tester.getSize(find.byType(Entry)), before);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.getRect(island).width, moreOrLessEquals(wide, epsilon: 0.5));
    expect(server.api.asked, isEmpty);
    await end(tester, s);
  });

  for (final (name, refused, says) in [
    (
      'a wrong password',
      (403, {'error': 'insufficient_authorization', 'error_description': 'Wrong username or password.'}),
      'Wrong username or password.',
    ),
    (
      'too many tries',
      (429, {'error': 'slow_down', 'error_description': 'Too many tries. Wait a minute.'}),
      'Too many tries. Wait a minute.',
    ),
    ('no network', null, 'No answer from the server. Check your connection.'),
  ]) {
    for (final text in [1.0, 2.0]) {
      testWidgets('$name is said over the button, text x$text, and the next try goes through', (tester) async {
        final server = _Server()
          ..refused = refused
          ..lost = refused == null
          ..franchise = {'name': 'Lantern Lane Larks', 'jersey': 'grove', 'emblem': 'Banyan'};
        final s = await show(tester, server, text: text);
        await tester.pumpAndSettle();
        await tap(tester, button('Sign in'));
        await fill(tester, ['nila', 'long enough']);
        await tap(tester, button('Sign in'));
        expect(find.text(says), findsOneWidget);
        server
          ..refused = null
          ..lost = false;
        await tap(tester, button('Sign in'));
        expect(find.byType(FirstPage), findsNothing);
        expect(find.text('Lantern Lane Larks'), findsOneWidget);
        await end(tester, s);
      });
    }
  }

  for (final still in [false, true]) {
    testWidgets('a tester with a link is home at once${still ? ', without animations' : ''}', (tester) async {
      final s = await show(tester, _Server()..pending = true, invite: 'tester', still: still);
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Back'));
      await create(tester);
      await tap(tester, button('Sign in'));
      expect(find.byType(FirstPage), findsNothing);
      expect(find.byType(Frame), findsOneWidget);
      await end(tester, s);
    });
  }

  for (final (name, pending, lost, invite, says) in [
    ('the game is closed', true, false, null, true),
    ('the game is open', false, false, null, false),
    ('they came with a link', true, false, 'tester', false),
    ('nobody answers', true, true, null, false),
  ]) {
    testWidgets('a new account hears of the approval before it is made: $name', (tester) async {
      final server = _Server()
        ..pending = pending
        ..lost = lost;
      final s = await show(tester, server, invite: invite);
      await tester.pumpAndSettle();
      if (invite != null) await tap(tester, find.byTooltip('Back'));
      await tap(tester, button('Create account'));
      expect(find.textContaining('approves new people first'), says ? findsOneWidget : findsNothing);
      await end(tester, s);
    });
  }

  testWidgets('waiting asks at most 6 times in 5 minutes, and stops with another account', (tester) async {
    final server = _Server()..pending = true, s = await show(tester, server);
    await tester.pumpAndSettle();
    await create(tester);
    await tester.tap(button('Sign in'));
    await tester.pump();
    await tester.pump();
    final before = server.asked;
    await tester.pump(const Duration(seconds: 6));
    expect(server.asked - before, 1);
    server.lost = true;
    await tester.pump(const Duration(seconds: 16));
    await tester.pump();
    expect(server.asked - before, 2);
    expect(find.textContaining('No answer from the server'), findsOneWidget);
    server.lost = false;
    for (var i = 0; i < 270; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(server.asked - before, 6);
    await tap(tester, button('Use another account'));
    await tester.pump(const Duration(minutes: 10));
    expect(server.asked - before, 6);
    expect((s.waiting, s.accounts.signedIn), (null, false));
    await end(tester, s);
  });

  testWidgets('an account that still waits, or a session that has ended, opens at signing in', (tester) async {
    for (final (before, says) in [
      ((Session s) => s.waiting = 'nila', 'Your account is waiting for approval'),
      ((Session s) => s.notice = 'Your session has ended. Please sign in again.', 'Your session has ended'),
    ]) {
      final s = await show(tester, _Server(), before: before);
      await tester.pumpAndSettle();
      expect(find.textContaining(says), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(2));
      await end(tester, s);
    }
  });
}
