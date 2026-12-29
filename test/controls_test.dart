/// The drop-down, which is a route of its own, the settings, and deleting the game.
library;

import 'package:cricket/account.dart';
import 'package:cricket/api.dart';
import 'package:cricket/controls.dart';
import 'package:cricket/scene.dart';
import 'package:cricket/session.dart';
import 'package:cricket/settings.dart';
import 'package:cricket/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  /// A page over another one, on the smallest phone, with a [Pick] between [above] and the foot.
  Future<List<int?>> show(WidgetTester tester, {double above = 0, int choices = 3, double text = 1}) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final way = GlobalKey<NavigatorState>(), picked = <int?>[];
    int? value = 1;
    await tester.pumpWidget(MaterialApp(navigatorKey: way, theme: theme, home: const Text('Below')));
    way.currentState!
        .push(
          MaterialPageRoute<void>(
            builder: (_) => OnSand(
              child: Scaffold(
                body: Padding(
                  padding: EdgeInsets.fromLTRB(16, above, 16, 0),
                  child: StatefulBuilder(
                    builder: (_, change) => Column(
                      children: [
                        Pick<int?>(value, {null: 'Nobody', for (var i = 1; i < choices; i++) i: 'Team $i'}, (v) {
                          picked.add(v);
                          change(() => value = v);
                        }, label: 'Team'),
                        const TextField(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        )
        .ignore();
    await tester.pumpAndSettle();
    return picked;
  }

  final list = find.byType(Scrollbar);

  testWidgets('the list drops 8 below its field, as wide, and gives what was chosen, nobody too', (tester) async {
    final picked = await show(tester);
    final field = tester.getRect(find.byType(InputDecorator).first);
    await tester.tap(find.text('Team 1'));
    await tester.pumpAndSettle();
    expect(tester.getRect(list), Rect.fromLTWH(field.left, field.bottom + 8, field.width, 3 * 48 + 12));
    expect(tester.widget<Arrow>(find.byType(Arrow)).open, isTrue);
    await tester.tap(find.text('Nobody'));
    await tester.pumpAndSettle();
    expect(picked, [null]);
    expect(list, findsNothing);
    expect(find.text('Nobody'), findsOneWidget);
    expect(tester.widget<Arrow>(find.byType(Arrow)).open, isFalse);
  });

  testWidgets('going back or touching beside it closes the list and not the page', (tester) async {
    final picked = await show(tester);
    for (final close in [() => tester.binding.handlePopRoute(), () => tester.tapAt(const Offset(180, 600))]) {
      await tester.tap(find.byType(Arrow));
      await tester.pumpAndSettle();
      expect(list, findsOneWidget);
      await close();
      await tester.pumpAndSettle();
      expect((list.evaluate().length, find.byType(Arrow).evaluate().length), (0, 1));
    }
    expect(picked, isEmpty);
  });

  testWidgets('a long list near the foot opens above its field and shows what is chosen', (tester) async {
    for (final text in [1.0, 2.0]) {
      final picked = await show(tester, above: 420, choices: 30, text: text);
      await tester.tap(find.byType(Arrow));
      await tester.pumpAndSettle();
      final field = tester.getRect(find.byType(InputDecorator).first), at = tester.getRect(list);
      expect((at.bottom, at.top >= 8), (field.top - 8, true));
      await tester.scrollUntilVisible(
        find.text('Team 25'),
        200,
        scrollable: find.descendant(of: list, matching: find.byType(Scrollable)),
      );
      await tester.tap(find.text('Team 25'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Arrow));
      await tester.pumpAndSettle();
      expect(at.contains(tester.getCenter(find.text('Team 25').last)), isTrue);
      expect(picked, [25]);
    }
  });

  testWidgets('the list stays at its field while the keyboard goes', (tester) async {
    await show(tester, above: 60);
    await tester.tap(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Arrow));
    await tester.pump(const Duration(milliseconds: 50));
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
    expect(tester.getRect(list).top, tester.getRect(find.byType(InputDecorator).first).bottom + 8);
  });

  testWidgets('the game is deleted once the name is typed, and signs out', (tester) async {
    final api = FakeApi({
      'GET /v1/me': (_) => {'accountPage': 'https://accounts.example/account'},
      'POST /v1/me/delete': (body) => body!['username'] == 'me' ? null : throw const Refused(400, 'wrong_name', 'Type your username.'),
    });
    final s = session(api);
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: const AccountPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Delete your game'));
    await tester.pump();
    await tester.tap(find.text('Delete your game'));
    await tester.pumpAndSettle();
    for (final (name, stays) in [('somebody', true), ('me', false)]) {
      await tester.enterText(find.byType(TextField), name);
      await tester.tap(find.text('Delete it'));
      await tester.pumpAndSettle();
      expect((find.text('Type your username.').evaluate().isNotEmpty, s.user != null), (stays, stays));
    }
  });

  testWidgets('a group of messages is turned on and off as one, and shows again what the server knows when that fails', (tester) async {
    final push = {'outbid': true, 'auctionSoon': false, 'sold': true};
    var works = true;
    final api = FakeApi({
      'GET /v1/push': (_) => {
        'groups': [
          {
            'label': 'Auctions',
            'kinds': [
              for (final MapEntry(:key, :value) in push.entries) {'kind': key, 'label': 'Message $key', 'push': value},
            ],
          },
        ],
      },
      for (final kind in push.keys)
        'PUT /v1/push/kinds/$kind': (body) => works ? push[kind] = body!['push'] : throw const Refused(500, 'internal', 'Not now'),
    });
    await tester.pumpWidget(
      SessionScope(
        session: session(api),
        child: MaterialApp(theme: theme, home: const SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Auctions'), 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(find.text('2 of 3'), findsOneWidget);
    final all = find.descendant(of: find.byType(SandMore), matching: find.byType(Switch));

    List<(String, dynamic)> sent() => [
      for (final (what, body) in api.asked)
        if (what.startsWith('PUT')) (what.split('/').last, body!['push']),
    ];
    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(sent(), [('outbid', false), ('sold', false)]);
    expect(find.text('None'), findsOneWidget);
    expect(find.text('Message outbid'), findsNothing);

    works = false;
    await tester.tap(all);
    await tester.pumpAndSettle();
    expect((find.text('Not now').evaluate().length, find.text('None').evaluate().length), (1, 1));

    works = true;
    // The message goes, which lies over the rows.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Auctions'));
    await tester.pumpAndSettle();
    // In the middle, as the bar lies over the top of the list.
    await Scrollable.ensureVisible(tester.element(find.text('Message sold')), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Message sold'));
    await tester.pumpAndSettle();
    expect((sent().last, push['sold']), (('sold', true), true));
    expect(find.text('1 of 3'), findsOneWidget);
  });

  testWidgets('a group of sounds turned on lets one be heard', (tester) async {
    final played = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('cricket/phone'), (call) async {
      if (call.method == 'play') played.add(call.arguments);
      return null;
    });
    final s = session(FakeApi());
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: const SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Matches and auctions'));
      await tester.pumpAndSettle();
      expect(s.settings['soundMatches'], i == 1);
    }
    expect(played, ['six']);
  });

  testWidgets('the settings end with whose game this is and its version', (tester) async {
    const phone = MethodChannel('cricket/phone');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      phone,
      (call) async => call.method == 'about' ? ['0.1.0 (1)', 'Pixel 8, Android 16'] : null,
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(phone, null));
    await tester.pumpWidget(
      SessionScope(
        session: session(FakeApi()),
        child: MaterialApp(theme: theme, home: const SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    final owner = find.text('© ${DateTime.now().year} Superboar Pvt Ltd. All rights reserved.');
    await tester.scrollUntilVisible(owner, 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('A product of Superboar'), findsOneWidget);
    expect(find.text('0.1.0 (1)'), findsOneWidget);
    // The tests are built without the address of the real server, as the development app is.
    expect(find.text('GullySquare Dev'), findsOneWidget);
  });
}
