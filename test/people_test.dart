/// What administrators see of the people who wait and of the links for testers, and what nobody else sees.
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cricket/api.dart';
import 'package:cricket/frame.dart';
import 'package:cricket/inbox.dart';
import 'package:cricket/menu.dart';
import 'package:cricket/models.dart';
import 'package:cricket/motion.dart';
import 'package:cricket/people.dart';
import 'package:cricket/scene.dart';
import 'package:cricket/session.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/trend.dart';
import 'package:cricket/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

final _screen = GlobalKey();

class _Server {
  _Server({this.administrator = true, List<String> waiting = const [], this.open = false})
    : waiting = [
        for (final (i, name) in waiting.indexed) {'id': 11 + i, 'name': name, 'createdAt': '2026-12-24T18:0$i:00Z'},
      ];
  bool administrator;
  final bool open;

  /// A server from before the count of the players has none.
  bool counts = true;
  final List<Json> waiting;
  final invites = <Json>[];

  /// Holds back the answers to what changes something.
  Completer<void>? hold;
  Object? fails;

  Future<dynamic> _change(void Function() change) async {
    await hold?.future;
    if (fails case final fails?) throw fails;
    change();
    return null;
  }

  dynamic _only(dynamic answer) => administrator ? answer : throw const Refused(403, 'forbidden', 'Only administrators can do this.');

  late final api = _Api({
    'GET /v1/me': (_) => {
      'user': {'id': 1, 'name': 'me'},
      'administrator': administrator,
      'createdAt': '2026-10-01T10:00:00Z',
      'accountPage': 'https://accounts.example/account',
    },
    'GET /v1/admin/sign-ups': (_) => _only({
      'open': open,
      'signUps': [...waiting],
      if (counts)
        'players': {
          'registered': 48,
          'activeToday': 9,
          'activeThisWeek': 21,
          'newThisWeek': 6,
          'days': [
            for (var i = 0; i < 30; i++)
              {'day': DateTime.utc(2026, 11, 29 + i).toIso8601String().substring(0, 10), 'registered': 19 + i, 'played': i % 7},
          ],
        },
    }),
    'GET /v1/admin/tester-invites': (_) => _only({
      'invites': [...invites],
    }),
    for (final id in [11, 12]) ...{
      'POST /v1/admin/sign-ups/$id/approve': (_) => _change(() => waiting.removeWhere((s) => s['id'] == id)),
      'DELETE /v1/admin/sign-ups/$id': (_) => _change(() => waiting.removeWhere((s) => s['id'] == id)),
    },
    'POST /v1/admin/tester-invites': (_) async {
      await _change(
        () => invites.insert(0, {
          'id': 5,
          'madeBy': 'me',
          'createdAt': '2026-12-26T10:00:00Z',
          'expiresAt': '2027-01-02T10:00:00Z',
          'uses': 0,
        }),
      );
      return {'id': 5, 'link': 'https://game.example/signup#token=abc', 'expiresAt': '2027-01-02T10:00:00Z'};
    },
    'DELETE /v1/admin/tester-invites/5': (_) => _change(invites.clear),
    'GET /v1/inbox': (_) => {
      'unread': 0,
      'more': false,
      'messages': [
        {
          'id': 90,
          'kind': 'signUp',
          'title': 'New sign-up',
          'body': 'orla is waiting for approval.',
          'data': {'who': 'orla'},
          'createdAt': '2026-12-24T18:00:00Z',
          'read': true,
        },
      ],
    },
  });

  List<String> get changes => [
    for (final (what, _) in api.asked)
      if (!what.startsWith('GET')) what,
  ];
}

/// Waits for an answer that takes its time.
class _Api extends FakeApi {
  _Api(super.answers);

  @override
  Future<dynamic> call(String method, String path, {Json? body, Duration within = const Duration(seconds: 10), Kept? kept}) async {
    if (method == 'GET') return super.call(method, path, body: body);
    asked.add(('$method $path', body));
    try {
      return await answers['$method $path']!(body);
    } finally {
      held.forgetAfter(path);
    }
  }
}

void main() {
  final shared = <Object?>[], copied = <Object?>[];
  var sheet = true;

  setUpAll(() async {
    await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    for (final font in ['InstrumentSans', 'RobotoCondensed']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });
  setUp(() {
    shared.clear();
    copied.clear();
    sheet = true;
    FlutterSecureStorage.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(const MethodChannel('cricket/phone'), (call) async {
        if (call.method != 'share') return null;
        shared.add(call.arguments);
        return sheet;
      })
      ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied.add(call.arguments['text']);
        return null;
      });
  });

  Future<(FrameState, Session)> show(WidgetTester tester, _Server server, {double text = 1, Size size = const Size(390, 844)}) async {
    tester.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final s = session(server.api);
    await tester.pumpWidget(
      RepaintBoundary(
        key: _screen,
        child: SessionScope(
          session: s,
          child: MaterialApp(theme: theme, debugShowCheckedModeBanner: false, home: const Frame()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (tester.state<FrameState>(find.byType(Frame)), s);
  }

  Future<void> end(WidgetTester tester, Session s) async {
    s
      ..user = null
      ..link.close();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 12));
  }

  /// Kept only where a folder for it is named, to be looked at.
  Future<void> keep(WidgetTester tester, String name) async {
    final folder = Platform.environment['SHOTS'];
    if (folder == null) return;
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() async {
      final image = await (_screen.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$folder/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  Finder entry() =>
      find.descendant(of: find.byType(Menu), matching: find.byWidgetPredicate((w) => w is Press && (w.label ?? '').startsWith('Players')));
  Finder go(String label) => find.widgetWithText(FilledButton, label).hitTestable();
  bool can(WidgetTester tester, String label) =>
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, label).first).onPressed != null;

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  testWidgets('only an administrator finds the way in the menu, who asks once', (tester) async {
    for (final administrator in [false, true]) {
      final server = _Server(administrator: administrator, waiting: ['orla', 'tamsin']);
      final (frame, s) = await show(tester, server);
      expect(server.api.asked.where((a) => a.$1 == 'GET /v1/me'), isEmpty, reason: 'the start asks for no more than before');
      for (var i = 0; i < 2; i++) {
        frame.toggle();
        await tester.pumpAndSettle();
        expect(entry(), administrator ? findsOneWidget : findsNothing);
        frame.close();
        await tester.pumpAndSettle();
      }
      expect(server.api.asked.where((a) => a.$1 == 'GET /v1/me'), hasLength(1));
      expect(server.api.asked.where((a) => a.$1.contains('/admin/')), isEmpty);
      if (administrator) {
        frame.toggle();
        await tester.pumpAndSettle();
        await tap(tester, entry());
        expect(find.text('orla').hitTestable(), findsOneWidget);
        expect(frame.beside, PeoplePage);
        frame.toggle();
        await tester.pumpAndSettle();
        expect(find.descendant(of: entry(), matching: find.text('2')), findsOneWidget);
        await keep(tester, 'menu');
      }
      await end(tester, s);
    }
  });

  testWidgets('who becomes an administrator finds the way when the app comes to the front again', (tester) async {
    final server = _Server(administrator: false);
    final (frame, s) = await show(tester, server);
    frame.toggle();
    await tester.pumpAndSettle();
    expect(entry(), findsNothing);
    frame.close();
    await tester.pumpAndSettle();
    server.administrator = true;
    // What is younger than half a minute counts as known.
    final now = server.api.held.clock();
    server.api.held.clock = () => now + 60000;
    s
      ..foreground(false)
      ..foreground(true);
    frame.toggle();
    await tester.pumpAndSettle();
    expect(entry(), findsOneWidget);
    await end(tester, s);
  });

  testWidgets('whoever is no administrator is told so by the page itself', (tester) async {
    final (frame, s) = await show(tester, _Server(administrator: false));
    frame.show(const PeoplePage());
    await tester.pumpAndSettle();
    expect(find.text('Only administrators can do this.'), findsOneWidget);
    expect(find.byType(Go), findsNothing);
    await end(tester, s);
  });

  testWidgets('how many play over the last days, where the server counts them', (tester) async {
    for (final counts in [true, false]) {
      final (frame, s) = await show(tester, _Server(waiting: ['orla'])..counts = counts);
      frame.show(const PeoplePage());
      await tester.pumpAndSettle();
      // Below those who wait and the links.
      await tester.drag(find.byType(SandList), const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(find.text('Registered'), counts ? findsOneWidget : findsNothing);
      expect(find.byType(Trend), counts ? findsNWidgets(2) : findsNothing);
      if (counts) {
        final all = find.byType(Trend).last;
        await tester.ensureVisible(all);
        await tester.pumpAndSettle();
        expect(find.descendant(of: all, matching: find.text('48')), findsOneWidget);
        // The day under the finger.
        final line = tester.getRect(find.descendant(of: all, matching: find.byType(GestureDetector)));
        final finger = await tester.startGesture(line.centerLeft + const Offset(40, 0));
        await finger.moveBy(const Offset(30, 0));
        await finger.moveTo(line.centerLeft + const Offset(36, 0));
        await tester.pump();
        expect(find.descendant(of: all, matching: find.text('19')), findsOneWidget);
        await finger.up();
        await tester.pump();
        expect(find.descendant(of: all, matching: find.text('48')), findsOneWidget);
      }
      if (counts) await keep(tester, 'players');
      await end(tester, s);
    }
  });

  testWidgets('approving, with the list and the count right at once, and only once', (tester) async {
    final server = _Server(waiting: ['orla', 'tamsin']);
    final (frame, s) = await show(tester, server);
    frame.show(const PeoplePage());
    await tester.pumpAndSettle();
    await keep(tester, 'waiting');
    server.hold = Completer();
    await tester.tap(go('Approve').first);
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Approve').first);
    await tester.pump();
    expect([can(tester, 'Approve'), can(tester, 'Refuse'), can(tester, 'Make a link')], everyElement(isFalse));
    server.hold!.complete();
    await tester.pumpAndSettle();
    expect(server.changes, ['POST /v1/admin/sign-ups/11/approve']);
    expect(find.text('orla can sign in now'), findsOneWidget);
    expect(find.text('orla'), findsNothing);
    expect(find.text('tamsin'), findsOneWidget);
    expect(waitingIn(s.api.held), 1);
    expect(can(tester, 'Approve'), isTrue);
    await end(tester, s);
  });

  testWidgets('refusing asks first', (tester) async {
    final server = _Server(waiting: ['orla']);
    final (frame, s) = await show(tester, server);
    frame.show(const PeoplePage());
    await tester.pumpAndSettle();
    await tap(tester, go('Refuse'));
    expect(find.text('Refuse orla?'), findsOneWidget);
    expect(find.text('Their account is deleted. They can sign up again.'), findsOneWidget);
    await tap(tester, go('Cancel'));
    expect(server.changes, isEmpty);
    await tap(tester, go('Refuse'));
    await tap(tester, find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, 'Refuse')));
    expect(server.changes, ['DELETE /v1/admin/sign-ups/11']);
    expect(find.text('orla was refused'), findsOneWidget);
    expect(find.text('Nobody is waiting'), findsOneWidget);
    await keep(tester, 'nobody');
    await end(tester, s);
  });

  testWidgets('what the server refuses and a lost connection are said, and everything can be tried again', (tester) async {
    final server = _Server(waiting: ['orla']);
    final (frame, s) = await show(tester, server);
    frame.show(const PeoplePage());
    await tester.pumpAndSettle();
    for (final (fails, words) in [
      (const Refused(409, 'answered', 'Somebody has answered already.'), 'Somebody has answered already.'),
      (const NoAnswer(), '${const NoAnswer()}'),
    ]) {
      server.fails = fails;
      await tap(tester, go('Approve'));
      expect(find.text(words), findsOneWidget);
      expect(can(tester, 'Approve'), isTrue);
    }
    await end(tester, s);
  });

  testWidgets('a link is made, shared, copied and disabled', (tester) async {
    final server = _Server(open: true);
    final (frame, s) = await show(tester, server);
    frame.show(const PeoplePage());
    await tester.pumpAndSettle();
    expect(find.text('Nobody has to wait'), findsOneWidget);
    await tap(tester, go('Make a link'));
    const link = 'https://game.example/signup#token=abc';
    expect(find.text(link), findsOneWidget);
    expect(find.text('Link 5'), findsOneWidget);
    expect(find.text('Make another link'), findsOneWidget);
    await keep(tester, 'invite');
    await tap(tester, go('Share the link'));
    expect(shared, [link]);
    expect(copied, isEmpty);
    sheet = false;
    await tap(tester, go('Share the link'));
    expect(copied, [link], reason: 'without a sheet it is copied');
    await tap(tester, go('Copy the link'));
    expect(copied, [link, link]);
    await tap(tester, go('Disable'));
    expect(server.changes.last, 'DELETE /v1/admin/tester-invites/5');
    expect(find.text(link), findsNothing);
    expect(find.text('Link 5'), findsNothing);
    await end(tester, s);
  });

  testWidgets('the message lets them in, and knows when that is done', (tester) async {
    final server = _Server(waiting: ['orla', 'tamsin']);
    final (frame, s) = await show(tester, server);
    frame.show(const InboxPage());
    await tester.pumpAndSettle();
    await keep(tester, 'message');
    await tap(tester, go('Approve'));
    expect(server.changes, ['POST /v1/admin/sign-ups/11/approve']);
    expect(find.text('Already answered'), findsOneWidget);
    expect(go('Approve'), findsNothing);
    await tap(tester, go('All sign-ups'));
    expect(find.byType(PeoplePage), findsOneWidget);
    expect(find.text('tamsin').hitTestable(), findsOneWidget);
    // Answered here, the message behind it is right as soon as it is seen again.
    server.waiting.add({'id': 11, 'name': 'orla', 'createdAt': '2026-12-26T18:00:00Z'});
    s.api.held.forgetAfter();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back').hitTestable());
    await tester.pumpAndSettle();
    expect(go('Approve'), findsOneWidget);
    await end(tester, s);
  });

  testWidgets('with large text nothing is cut', (tester) async {
    for (final text in [1.3, 2.0]) {
      final server = _Server(waiting: ['orla_with_a_rather_long_name', 'tamsin']);
      final (frame, s) = await show(tester, server, text: text, size: const Size(360, 740));
      frame.show(const PeoplePage());
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(find.text('Make a link'), find.byType(ListView), const Offset(0, -200));
      await tap(tester, find.text('Make a link'));
      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      frame.show(const InboxPage());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await end(tester, s);
    }
  });
}
