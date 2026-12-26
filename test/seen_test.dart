/// Nothing is asked for or built anew where nobody sees it.
library;

import 'package:cricket/api.dart';
import 'package:cricket/cups.dart';
import 'package:cricket/frame.dart';
import 'package:cricket/models.dart';
import 'package:cricket/seen.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket/session.dart';

import 'fixtures.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('cricket/phone'),
      (_) async => null,
    );
  });

  Future<Session> show(WidgetTester tester, Api api, Widget page) async {
    tester.view
      ..physicalSize = const Size(780, 1688)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final s = session(api);
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: page),
      ),
    );
    await tester.pumpAndSettle();
    return s;
  }

  testWidgets('a part is built anew only for what it shows, and behind another page not before it is seen again', (tester) async {
    final by = ValueNotifier(0), seen = ValueNotifier(true);
    var built = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ValueListenableBuilder(
          valueListenable: seen,
          child: Told(by, () => by.value ~/ 10, (_) {
            built++;
            return Text('${by.value ~/ 10}');
          }),
          builder: (_, on, child) => TickerMode(enabled: on, child: child!),
        ),
      ),
    );
    expect(built, 1);
    by.value = 5;
    await tester.pump();
    expect(built, 1);
    by.value = 10;
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
    expect(built, 2);
    seen.value = false;
    await tester.pump();
    for (final n in [20, 30, 40]) {
      by.value = n;
      await tester.pump();
    }
    expect(built, 2);
    seen.value = true;
    await tester.pump();
    expect(find.text('4'), findsOneWidget);
    expect(built, 3);
  });

  testWidgets('a page behind another one asks once, when it is in front again', (tester) async {
    final api = FakeApi({
      'GET /v1/thing': (_) => {'n': 1},
    });
    int asked() => api.asked.where((a) => a.$1 == 'GET /v1/thing').length;
    final s = await show(tester, api, Scaffold(body: Fetch('/v1/thing', (_, answer, _) => Text('${answer['n']}'))));
    expect(asked(), 1);
    s.api.held.forgetAfter();
    await tester.pumpAndSettle();
    expect(asked(), 2);
    Navigator.push(tester.element(find.text('1')), MaterialPageRoute<void>(builder: (_) => const Scaffold())).ignore();
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      s.api.held.forgetAfter();
      await tester.pumpAndSettle();
    }
    expect(asked(), 2);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(asked(), 3);
  });

  testWidgets('a short look at another app asks for no more than the inbox', (tester) async {
    final api = FakeApi({
      'GET /v1/inbox': (_) => {'unread': 0, 'messages': <Json>[]},
      'GET /v1/gullyverse': (_) => {'franchise': null},
      'GET /v1/gullyverse/world': (_) => {'regions': <Json>[], 'divisions': <String>[]},
      for (final path in ['me/fixtures', 'me/results', 'matches', 'cups?limit=50', 'season'])
        'GET /v1/$path': (_) => {'fixtures': <Json>[], 'results': <Json>[], 'matches': <Json>[], 'cups': <Json>[], 'season': null},
    });
    final s = await show(tester, api, const Frame());
    final before = api.asked.length;
    s
      ..foreground(false)
      ..foreground(true);
    await tester.pumpAndSettle();
    expect([for (final (what, _) in api.asked.skip(before)) what], ['GET /v1/inbox']);
    s.link.close();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 12));
  });

  testWidgets('more cups are asked for up to the hundred that the server gives', (tester) async {
    Json cup(int id) => {
      'id': id,
      'name': 'Cup $id',
      'status': 'open',
      'organiser': 'someone',
      'size': 8,
      'managers': 1,
      'private': false,
      'organising': false,
      'team': null,
    };
    final api = FakeApi({
      for (final n in [50, 100])
        'GET /v1/cups?limit=$n': (_) => {
          'cups': [for (var i = 0; i < n; i++) cup(i)],
          'more': true,
        },
    });
    await show(tester, api, const FriendlyPage());
    final more = find.text('Show more');
    await tester.dragUntilVisible(more, find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(more);
    await tester.pumpAndSettle();
    await tester.fling(find.byType(CustomScrollView), const Offset(0, -20000), 9000);
    await tester.pumpAndSettle();
    expect(more, findsNothing);
    expect(
      [
        for (final (what, _) in api.asked)
          if (what.contains('cups?')) what,
      ],
      ['GET /v1/cups?limit=50', 'GET /v1/cups?limit=100'],
    );
  });
}
