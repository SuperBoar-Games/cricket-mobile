/// When the app opens, everything that comes in comes in once, also when the server takes its time.
library;

import 'package:cricket/api.dart';
import 'package:cricket/first.dart';
import 'package:cricket/first_parts.dart';
import 'package:cricket/front.dart';
import 'package:cricket/legacy.dart';
import 'package:cricket/map.dart';
import 'package:cricket/models.dart';
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

class _Slow extends FakeApi {
  _Slow(super.answers, this.after);
  final Duration after;

  @override
  Future<dynamic> call(String method, String path, {Json? body, Duration within = const Duration(seconds: 10), Kept? kept}) async {
    if (after > Duration.zero) await Future<void>.delayed(after);
    return super.call(method, path, body: body);
  }
}

/// How often something appeared, and how often it began to move.
class _Track {
  _Track(this.what, this.at);
  final Finder what;
  final double Function(WidgetTester tester, Finder what) at;
  int came = 0, moved = 0;
  double? _last;
  bool _moving = false;

  void look(WidgetTester tester) {
    final now = what.evaluate().isEmpty ? null : at(tester, what);
    if (now != null && _last == null) came++;
    final moving = now != null && _last != null && (now - _last!).abs() > 0.01;
    if (moving && !_moving) moved++;
    _moving = moving;
    _last = now;
  }
}

void main() {
  final played = <Object?>[];
  setUpAll(() async {
    for (final font in ['InstrumentSans', 'RobotoCondensed']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });
  setUp(() {
    played.clear();
    FlutterSecureStorage.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('cricket/phone'), (
      call,
    ) async {
      if (call.method == 'play') played.add(call.arguments);
      return null;
    });
  });

  Json career() => {
    'franchise': {
      'id': 1,
      'name': 'Lantern Lane Larks',
      'jersey': 'grove',
      'emblem': 'Banyan',
      'division': 5,
      'bestDivision': 5,
      'season': 3,
      'squad': <Json>[],
    },
    'tournaments': <Json>[],
    'current': {'glory': null, 'immortal': null},
    'crowns': ['mayavan'],
    'waiting': {'division': 0, 'since': null, 'champions': 0, 'championsSince': null},
    'you': <String, dynamic>{},
  };

  const nila = {'id': 9, 'name': 'nila'};
  for (final after in [Duration.zero, const Duration(milliseconds: 120), const Duration(milliseconds: 2600)]) {
    final slow = after == Duration.zero ? 'a quick server' : 'a server that takes ${after.inMilliseconds} ms';

    /// Opens the app, and looks at every frame of its first ten seconds.
    Future<Session> open(WidgetTester tester, Entry entry, void Function(Session s) before, List<_Track> tracks) async {
      tester.view
        ..physicalSize = const Size(780, 1688)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final api = _Slow({
        'POST /v1/sign-in/app': (_) => throw const Refused(403, 'account_pending', 'Your account is waiting for approval.'),
        'GET /v1/sign-in/new': (_) => {'waits': true},
        'GET /v1/gullyverse': (_) => career(),
        'GET /v1/gullyverse/world': (_) => {
          'regions': [
            {'id': 'mayavan', 'name': 'Mayavan', 'pitch': 'green', 'climate': 2, 'philosophy': 'Spin Dynasty'},
          ],
          'divisions': [for (var i = 1; i <= 10; i++) 'Tier $i'],
        },
        'GET /v1/cups?limit=50': (_) => {'cups': <Json>[], 'more': false},
        'GET /v1/inbox': (_) => {'unread': 2, 'messages': <Json>[], 'more': false},
        'GET /v1/players': (_) => {'players': <Json>[], 'sets': <String>[]},
      }, after);
      final s = session(api, FakeAccounts())..user = null;
      before(s);
      // The pictures that the climb and the crown wait for are real.
      await tester.pumpWidget(
        SessionScope(
          session: s,
          child: MaterialApp(theme: theme, home: entry),
        ),
      );
      await tester.runAsync(() async {
        for (final name in ['assets/shirts/grove.webp', Crown.gold]) {
          await precacheImage(AssetImage(name), tester.element(find.byType(Entry)));
        }
      });
      for (var ms = 0; ms < 10000; ms += 16) {
        for (final t in tracks) {
          t.look(tester);
        }
        expect(find.byType(SnackBar), findsNothing);
        await tester.pump(const Duration(milliseconds: 16));
      }
      return s;
    }

    Future<void> end(WidgetTester tester, Session s) async {
      s
        ..user = null
        ..link.close();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 12));
    }

    _Track panel() =>
        _Track(find.byType(PanelCard), (t, f) => t.getTopLeft(find.descendant(of: f, matching: find.byType(Center)).first).dy);

    testWidgets('nobody signed in: the panel comes up once, with $slow', (tester) async {
      final track = panel();
      final s = await open(tester, const Entry(), (_) {}, [track]);
      expect((track.came, track.moved), (1, 1));
      expect(played, ['open']);
      await end(tester, s);
    });

    for (final (name, entry, before) in <(String, Entry, void Function(Session))>[
      ('an account that waits', const Entry(), (s) => s.waiting = 'nila'),
      ('a session that has ended', const Entry(), (s) => s.notice = 'Your session has ended. Please sign in again.'),
      ("a tester's link", const Entry(invite: 'token'), (_) {}),
    ]) {
      testWidgets('$name: the panel comes up once, with $slow', (tester) async {
        final track = panel();
        final s = await open(tester, entry, before, [track]);
        // The first step is taken before the first look.
        expect((track.came, track.moved), (1, 1));
        expect(played, isEmpty);
        await end(tester, s);
      });
    }

    testWidgets('signed in: one ball, one climb, one crown, and the bar of Home stays, with $slow', (tester) async {
      final ball = _Track(find.byType(Bowled), (_, _) => 0);
      final bar = _Track(
        find.descendant(of: find.byType(FrontPage), matching: find.byType(SafeArea)),
        (t, f) => t.getBottomLeft(f.last).dy,
      );
      final climb = _Track(find.byType(Climber), (t, f) => t.getTopLeft(find.descendant(of: f, matching: find.byType(Shirt))).dx);
      final s = await open(
        tester,
        const Entry(),
        (s) => s
          ..user = const User(nila)
          ..seen = {'user': 9, 'division': 6, 'crowns': <String>[]},
        [ball, bar, climb],
      );
      expect((ball.came, bar.came, bar.moved), (1, 1, 0));
      expect((climb.came, climb.moved), (1, 1));
      expect([...played]..sort((a, b) => '$a'.compareTo('$b')), ['crown', 'open', 'up']);
      await end(tester, s);
    });
  }
}
