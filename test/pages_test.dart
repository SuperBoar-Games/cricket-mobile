/// The countdown, the cues, and every page in its states: on the smallest phone, with long names and very large text.
library;

import 'dart:math';

import 'package:cricket/api.dart';
import 'package:cricket/auction.dart';
import 'package:cricket/bid_bar.dart';
import 'package:cricket/countdown.dart';
import 'package:cricket/cup.dart';
import 'package:cricket/cup_way.dart';
import 'package:cricket/cups.dart';
import 'package:cricket/feel.dart';
import 'package:cricket/frame.dart';
import 'package:cricket/friendly.dart';
import 'package:cricket/guide.dart';
import 'package:cricket/main.dart';
import 'package:cricket/kit_picker.dart';
import 'package:cricket/models.dart';
import 'package:cricket/players.dart';
import 'package:cricket/room.dart';
import 'package:cricket/session.dart';
import 'package:cricket/settings.dart';
import 'package:cricket/team_form.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

const _bidding = ['bid', 'pass', 'extraTime', 'autoBid', 'chat', 'pause', 'pace', 'accelerate'];

void main() {
  setUpAll(() async {
    // The font of the tests is far wider than the real ones.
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

  Future<void> show(WidgetTester tester, Session s, Widget page, {double text = 1}) async {
    tester.view
      ..physicalSize = const Size(720, 1280)
      ..devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: page),
      ),
    );
    await tester.pump();
  }

  /// The cup page with [message] as the server's first words.
  Future<Room> cup(WidgetTester tester, Json message, {double text = 1, FakeApi? api}) async {
    final s = session(api ?? FakeApi());
    await show(tester, s, const CupPage(CupLink(1)), text: text);
    expect(find.byType(Loading), findsOneWidget);
    final room = (s.link as DeadLink).watcher as Room..receive(message);
    await tester.pump();
    return room;
  }

  testWidgets('the organiser gives the cup another name', (tester) async {
    final api = FakeApi({
      'PATCH /v1/cups/1': (_) => {'version': 2},
    });
    await cup(
      tester,
      cupMessage(
        status: 'open',
        me: you(can: ['editTeam', 'settings']),
      ),
      api: api,
    );
    await tester.ensureVisible(find.text('Change the name'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change the name'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, ' Lane Trophy ');
    await tester.tap(find.text('Save name'));
    await tester.pumpAndSettle();
    expect(api.asked.where((a) => a.$1.startsWith('PATCH')).single.$2, {'name': 'Lane Trophy'});
    expect(find.text('Save name'), findsNothing);
  });

  testWidgets('the emblem of another team cannot be chosen', (tester) async {
    final picked = <String>[];
    await show(
      tester,
      session(FakeApi()),
      Material(
        child: CustomScrollView(
          slivers: [
            KitPicker((jersey: 'tea', backup: null, emblem: 'Owl'), (k) => picked.add(k.emblem), wornEmblems: const {'Tiger'}),
          ],
        ),
      ),
    );
    await tester.tap(find.text('Emblem'));
    await tester.pump();
    expect(find.text('Taken'), findsOneWidget);
    await tester.tap(find.text('Taken'));
    await tester.tap(find.text('Wolf'));
    expect(picked, ['Wolf']);
  });

  group('at 360 by 640', () {
    final states = <String, Json>{
      'registering without a team': cupMessage(
        status: 'open',
        teams: [],
        me: {
          ...you(can: ['join', 'settings', 'invite', 'chat'], why: {'startAuction': 'Wait for at least one team to register.'}),
          'team': null,
        },
      ),
      'registered': cupMessage(
        status: 'open',
        me: you(can: ['editTeam', 'leave', 'ready', 'settings', 'invite', 'chat', 'startAuction']),
      ),
      'the opening': cupMessage(
        auction: lot(phase: 'break', player: null, next: null),
        me: you(can: ['endBreak', 'chat', 'pause', 'pace']),
      ),
      'bidding': cupMessage(
        auction: lot(price: 1250, leader: 2, next: 1275),
        me: you(can: _bidding),
        results: [
          {'player': 'p4', 'team': 1, 'price': 550, 'round': 0},
        ],
      ),
      'refused': cupMessage(
        auction: lot(price: 1250, leader: 1, next: 1275),
        me: you(can: ['chat'], why: {'bid': 'You have the highest bid, and this sentence is far too long for one line.'}, limit: 2000),
      ),
      'paused with a problem': cupMessage(
        auction: lot(paused: true, problem: 'Two squads cannot be completed.'),
        me: you(can: ['resume', 'chat', 'endAuction']),
      ),
      'nominating': cupMessage(
        auction: lot(phase: 'nominating', player: null, round: 1, next: null),
        me: you(can: ['nominate', 'chat']),
      ),
      'nominated': cupMessage(
        auction: lot(phase: 'nominating', player: null, round: 1, next: null),
        me: you(can: ['chat'], nominated: ['p2'], why: {'nominate': 'You have nominated.'}),
      ),
      'over': cupMessage(
        status: 'trading',
        me: you(can: ['chat'], auction: false),
        results: [
          {'player': 'p1', 'team': 2, 'price': 1550, 'round': 0},
          {'player': 'p2', 'team': null, 'price': null, 'round': 0},
        ],
      ),
    };
    for (final MapEntry(key: name, value: message) in states.entries) {
      for (final text in [1.0, 2.0]) {
        testWidgets('$name, text x$text', (tester) async {
          await cup(tester, message, text: text);
          for (final tab in ['Players', 'Teams', 'Chat', 'Auction']) {
            final there = find.descendant(of: find.byType(Row), matching: find.text(tab)).hitTestable();
            if (there.evaluate().isEmpty) continue;
            await tester.tap(there.last);
            await tester.pump(const Duration(milliseconds: 100));
          }
          final list = find.byType(Scrollable).hitTestable();
          if (list.evaluate().isNotEmpty) await tester.drag(list.first, const Offset(0, -1200));
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pumpWidget(const SizedBox());
        });
      }
    }

    testWidgets('sheets, forms and settings, with very large text', (tester) async {
      final s = session(FakeApi());
      final room = Room(s.api, DeadLink(), 1, me: 1)
        ..receive(
          cupMessage(
            status: 'open',
            me: you(can: ['editTeam']),
          ),
        );
      for (final page in [TeamForm(room), const SettingsPage()]) {
        await show(tester, s, page, text: 2);
      }
      for (final p in pool.values) {
        await show(
          tester,
          s,
          Builder(
            builder: (c) => TextButton(onPressed: () => showPlayer(c, p), child: const Text('open')),
          ),
          text: 2,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(ListView), const Offset(0, -900));
        await tester.pump();
        await tester.pumpWidget(const SizedBox());
      }
      room.dispose();
    });
  });

  group('the list of cups', () {
    Json summary(int id, {bool yours = true, String name = 'Granite Cup 1'}) => {
      'id': id,
      'name': name,
      'status': 'open',
      'organiser': 'someone_with_a_long_name',
      'size': 8,
      'managers': 1,
      'private': true,
      'organising': yours,
      'team': null,
    };
    const path = 'GET /v1/cups?limit=50';

    testWidgets('empty', (tester) async {
      await show(
        tester,
        session(
          FakeApi({
            path: (_) => {'cups': <Json>[], 'more': false},
          }),
        ),
        const FriendlyPage(),
        text: 2,
      );
      await tester.pump();
      await tester.scrollUntilVisible(find.text('No Gully Cup yet'), 200, scrollable: find.byType(Scrollable).first);
    });

    testWidgets('error, then another try', (tester) async {
      var up = false;
      final api = FakeApi({
        path: (_) => up
            ? {
                'cups': [summary(1), summary(2, yours: false, name: 'A cup with a really very long name')],
                'more': true,
              }
            : throw const NoAnswer(),
      });
      await show(tester, session(api), const FriendlyPage());
      await tester.pump();
      up = true;
      await tester.ensureVisible(find.text('Try again'));
      await tester.pump();
      await tester.tap(find.text('Try again'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Your cups'), findsOneWidget);
      expect(find.text('You organise it\nInvite only'), findsOneWidget);
      expect(find.text('1 of 8 teams'), findsWidgets);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pump();
      expect(find.text('All Gully Cups'), findsOneWidget);
    });
  });

  testWidgets('what is typed in a part of a cup stays while the others are shown, and the head does not move', (tester) async {
    await cup(
      tester,
      cupMessage(
        auction: lot(),
        me: you(can: ['chat', 'bid']),
      ),
    );
    Future<void> part(String name) async {
      await tester.tap(find.descendant(of: find.byType(Row), matching: find.text(name)).hitTestable().last);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    final parts = ['Players', 'Chat', 'Teams', 'Auction'];
    final box = find.descendant(of: find.byType(TabBarView), matching: find.byType(TextField)).hitTestable();
    final head = find.text('Granite Cup 1').first, element = tester.element(head), at = tester.getRect(head);
    await part('Players');
    await tester.tap(find.byIcon(Icons.search).hitTestable());
    await tester.pump();
    await tester.enterText(box.first, 'abc');
    await part('Chat');
    await tester.enterText(box.last, 'Good luck');
    for (final name in parts) {
      await part(name);
      expect(tester.element(head), same(element));
      expect(tester.getRect(head), at);
      if (name == 'Players') expect(find.descendant(of: box, matching: find.text('abc')), findsOneWidget);
      if (name == 'Chat') expect(find.descendant(of: box, matching: find.text('Good luck')), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a touch on a station tells its name and does not open the cup', (tester) async {
    var opened = 0;
    await show(
      tester,
      session(FakeApi()),
      Material(
        child: Padding(
          padding: const EdgeInsets.only(top: 80, left: 12, right: 12),
          child: Align(
            alignment: Alignment.topLeft,
            child: CupRow('Coral Cup', 'trading', about: 'Tigers', onTap: () => opened++),
          ),
        ),
      ),
    );
    final way = find.byType(CupWay), at = tester.getRect(way);
    double told(String text) =>
        tester.widget<AnimatedOpacity>(find.ancestor(of: find.text(text), matching: find.byType(AnimatedOpacity))).opacity;
    for (final (i, text) in [
      'Joining, done',
      'Auction, done',
      'Trading, now',
      'Signing off squads, to come',
      'League, to come',
      'Playoffs, to come',
    ].indexed) {
      await tester.tapAt(at.topLeft + Offset(min(at.width, 336) * (i + 0.5) / 6, 20));
      await tester.pumpAndSettle();
      expect(told(text), 1);
      final sign = tester.getRect(find.text(text));
      expect(sign.left, greaterThanOrEqualTo(at.left), reason: text);
      expect(sign.right, lessThanOrEqualTo(at.right), reason: text);
    }
    expect(opened, 0);
    await tester.tap(find.text('Coral Cup'));
    await tester.pumpAndSettle();
    expect(told('Playoffs, to come'), 0);
    expect(opened, 1);
    expect(find.bySemanticsLabel(RegExp('Stage 3 of 6: trading')), findsOneWidget);
  });

  testWidgets('the team for the seasons is saved with both jerseys, and what is typed stays while another part is shown', (tester) async {
    Json? kept;
    final api = FakeApi({
      'GET /v1/team': (_) => {'team': kept},
      'PUT /v1/team': (body) => {
        'team': kept = {...body!, 'id': 1, 'climate': null, 'trophies': 2},
      },
      'GET /v1/season': (_) => {'season': null},
      'GET /v1/climates': (_) => {'climates': <Json>[]},
    });
    await show(tester, session(api), const FriendlyPage());
    Future<void> part(String name) async {
      await tester.tap(find.widgetWithText(Tab, name));
      await tester.pumpAndSettle();
      expect(find.text('Friendly'), findsOneWidget);
    }

    await part('My team');
    expect(find.text('It plays in every season'), findsOneWidget);
    await tester.enterText(find.byType(TextField).hitTestable(), 'Harbour Hawks');
    await part('Season');
    expect(find.text('No season yet'), findsOneWidget);
    await part('My team');
    expect(find.text('Harbour Hawks'), findsOneWidget);
    await tester.tap(find.text('Save team'));
    await tester.pumpAndSettle();
    final sent = api.asked.lastWhere((a) => a.$1 == 'PUT /v1/team').$2!;
    expect(sent['name'], 'Harbour Hawks');
    expect({sent['jersey'], sent['backupJersey']}, hasLength(2));
    final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable().last;
    await tester.scrollUntilVisible(find.text('2 seasons'), 150, scrollable: list);
    expect(find.text('With this team'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the button of a form stays in sight above the keyboard', (tester) async {
    final s = session(
      FakeApi({
        'GET /v1/matches/squads': (_) => {
          'squads': [
            for (final id in ['a', 'b'])
              {
                'id': id,
                'name': 'Squad $id',
                'jersey': 'mantas',
                'players': <String>[], //
                'sheet': {'xi': <String>[], 'leaders': <String, dynamic>{}},
              },
          ],
        },
      }),
    );
    for (final (page, button) in const [(BugPage(), 'Send the report'), (QuickPage(), 'Start match')]) {
      await show(tester, s, page);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(find.text(button)).dy, greaterThan(560));
      tester.view.viewInsets = const FakeViewPadding(bottom: 560);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(find.text(button)).dy, lessThan(360));
      expect(tester.takeException(), isNull);
      tester.view.viewInsets = FakeViewPadding.zero;
    }
  });

  testWidgets('a bug report shows and sends the page one came from, the version and the phone', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    const phone = MethodChannel('cricket/phone');
    messenger.setMockMethodCallHandler(phone, (call) async => call.method == 'about' ? ['0.1.0 (1)', 'Pixel 8, Android 16'] : null);
    addTearDown(() => messenger.setMockMethodCallHandler(phone, null));
    final api = FakeApi({
      'POST /v1/bug-reports': (_) => {'id': 12},
      'GET /v1/season': (_) => {'season': null},
    });
    await show(tester, session(api), const Frame());
    final frame = tester.state<FrameState>(find.byType(Frame))..go(Place.friendly);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Season'));
    await tester.pumpAndSettle();
    frame.go(Place.bug);
    await tester.pumpAndSettle();
    final titleField = tester.widget<TextField>(find.widgetWithText(TextField, 'Title, in a few words'));
    expect(titleField.decoration!.labelText, 'Title');
    expect(titleField.decoration!.floatingLabelBehavior, FloatingLabelBehavior.always);
    await tester.enterText(find.widgetWithText(TextField, 'Title, in a few words'), 'The clock');
    await tester.enterText(find.widgetWithText(TextField, 'What you did, what you saw, and what you expected instead'), 'It stops.');
    await tester.pumpAndSettle();
    for (final fact in ['me', 'Friendly, Season', '0.1.0 (1)', 'Pixel 8, Android 16', 'Chat, email address, codes']) {
      expect(
        find.descendant(of: find.byType(BugPage), matching: find.text(fact, skipOffstage: false)),
        findsOneWidget,
        reason: fact,
      );
    }
    await tester.tap(find.text('Send the report'));
    await tester.pumpAndSettle();
    final told = {...api.asked.where((a) => a.$1 == 'POST /v1/bug-reports').single.$2! as Map};
    expect(told.remove('trail'), allOf(startsWith('Window: '), contains('opened Friendly'), isNot(contains('Report a bug'))));
    expect(told, {
      'title': 'The clock',
      'text': 'It stops.',
      'screen': 'Friendly, Season',
      'appVersion': '0.1.0 (1), Pixel 8, Android 16',
      'picture': false,
    });
    expect(find.text('Your report was sent as number 12.'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('No season yet').hitTestable(), findsOneWidget);
  });

  testWidgets('How to play closes the previous rule when another opens', (tester) async {
    await show(tester, session(FakeApi()), const GuidePage());
    expect(find.textContaining('₹100 crore'), findsNothing);
    await tester.tap(find.text('Auction'));
    await tester.pumpAndSettle();
    expect(find.textContaining('₹100 crore'), findsOneWidget);
    await tester.ensureVisible(find.text('Register'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Register'));
    await tester.pumpAndSettle();
    expect(find.textContaining('₹100 crore'), findsNothing);
    expect(find.textContaining('Choose a name, a home ground'), findsOneWidget);
  });

  testWidgets('a refused sign-in shows the sentence of the server', (tester) async {
    final accounts = FakeAccounts((_, _) => (403, {'error': 'insufficient_authorization', 'error_description': 'Wrong name or password.'}));
    await tester.pumpWidget(App(session(FakeApi(), accounts)..user = null));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'nila');
    await tester.enterText(find.byType(TextField).last, 'not this one');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Wrong name or password.'), findsOneWidget);
  });

  testWidgets('the bid button sends the price that was on it when the finger came down', (tester) async {
    final api = FakeApi({
      'POST /v1/cups/1/auction/bids': (_) => {'version': 6},
      'GET /v1/cups/1/shortlist': (_) => {'players': []},
    });
    final room = await cup(
      tester,
      cupMessage(
        auction: lot(next: 200),
        me: you(can: _bidding),
      ),
      api: api,
    );
    final finger = await tester.startGesture(tester.getCenter(find.bySemanticsLabel('Bid ₹2 Cr')));
    await tester.pump(const Duration(milliseconds: 120));
    room.receive(
      cupMessage(
        version: 6,
        auction: lot(price: 200, leader: 2, next: 220),
        me: you(can: _bidding),
      ),
    );
    await tester.pump();
    expect(find.bySemanticsLabel('Bid ₹2.2 Cr'), findsOneWidget);
    await finger.up();
    await tester.pump();
    final sent = api.asked.where((request) => !request.$1.startsWith('GET ')).single;
    expect(sent.$1, 'POST /v1/cups/1/auction/bids');
    expect(sent.$2!['price'], 200);
    await tester.pumpWidget(const SizedBox());
  });

  for (final (width, text) in [(390.0, 1.0), (360.0, 1.0), (360.0, 1.25)]) {
    testWidgets('each part of the auction’s bar has one place on all tabs, whatever it says, at $width with text x$text', (tester) async {
      const reason = 'This bid would leave too little money for a team to complete its squad.';
      const sold = {'player': 'p4', 'team': 2, 'price': 550, 'round': 0};
      final states = {
        'open': (lot(next: 200), you(can: _bidding)),
        'someone leads': (lot(price: 1200, leader: 2, next: 1225), you(can: _bidding)),
        'automatic': (lot(price: 1200, leader: 2, next: 1225), you(can: _bidding, limit: 1225)),
        'you lead': (lot(price: 1225, leader: 1, next: 1250), you(can: ['autoBid'], why: {'bid': 'You have the highest bid.'})),
        'paused': (lot(price: 1225, leader: 2, paused: true), you(why: {'bid': 'The auction is paused.'})),
        'sold, the next one': (lot(player: 'p3', next: 200), you(can: _bidding)),
        'passed': (lot(price: 1225, leader: 2, next: 1250), you(why: {'bid': 'You passed on this player.'})),
        'refused': (lot(price: 1225, leader: 2, next: 1250), you(why: {'bid': reason})),
        'the clock ran out': (lot(price: 1225, leader: 2, endsAt: DateTime(2020)), you(can: _bidding)),
        'break': (lot(phase: 'break', player: null, next: null), you()),
        'nominating': (lot(phase: 'nominating', player: null, round: 1, next: null), you(can: ['nominate'])),
        'nominated': (lot(phase: 'nominating', player: null, round: 1, next: null), you(nominated: ['p2'])),
      };
      final bar = find.byType(AuctionBar);
      Finder inBar(Finder what) => find.descendant(of: bar, matching: what);
      List<Rect> places() => [
        for (final what in [find.byType(Countdown), find.byKey(const ValueKey('price')), find.byType(FilledButton)])
          for (final e in inBar(what).evaluate()) tester.getRect(find.byElementPredicate((x) => x == e)),
      ];
      Room? room;
      List<Rect>? first;
      var version = 5;
      for (final part in ['Auction', 'Players', 'Teams', 'Chat']) {
        for (final MapEntry(key: name, value: (state, me)) in states.entries) {
          // Or the chat and its tab would go.
          (me['actions'] as Map)['chat'] = {'allowed': true};
          final message = cupMessage(version: version++, auction: state, me: me, results: name.startsWith('sold') ? [sold] : const []);
          if (room == null) {
            tester.view.physicalSize = Size(width * 2, 1560);
            room = await cup(tester, message, text: text);
            tester.view.physicalSize = Size(width * 2, 1560);
          } else {
            room.receive(message);
          }
          if (name == 'open') await tester.tap(find.text(part).hitTestable().last);
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          first ??= places();
          expect(first, hasLength(6));
          expect(places(), first, reason: '$name, on $part');
          if (name.startsWith('sold')) expect(inBar(find.textContaining(', ₹5.5 Cr')), findsOneWidget);
          expect(tester.takeException(), isNull, reason: '$name, on $part');
        }
      }
      for (final r in first!.skip(2)) {
        expect(r.shortestSide, greaterThanOrEqualTo(44));
      }
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('the bar of the auction says who bought the last player for a moment, and that the clock ran out', (tester) async {
    final room = await cup(
      tester,
      cupMessage(
        auction: lot(price: 200, leader: 2),
        me: you(can: _bidding),
      ),
    );
    expect(find.descendant(of: find.byType(AuctionBar), matching: find.textContaining('Led by ')), findsOneWidget);
    room.receive(
      cupMessage(
        version: 6,
        auction: {
          ...lot(price: 250, leader: 2),
          'bids': [
            {'team': 2, 'price': 250},
            {'team': 1, 'price': 225},
          ],
        },
        me: you(can: _bidding),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Outbid by '), findsOneWidget);
    room.receive(
      cupMessage(
        version: 7,
        auction: lot(player: 'p3', endsAt: DateTime(2020)),
        me: you(can: _bidding),
        results: [
          {'player': 'p1', 'team': 1, 'price': 200, 'round': 0},
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final sale = find.descendant(of: find.byType(AuctionBar), matching: find.textContaining(', ₹2 Cr\nto you'));
    expect(sale, findsOneWidget);
    expect(find.descendant(of: find.byType(AuctionBar), matching: find.text('Waiting')), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 300));
    expect(sale, findsNothing);
    expect(find.descendant(of: find.byType(AuctionBar), matching: find.text('No bids yet')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a price that moved meanwhile is no error, any other refusal is', (tester) async {
    var code = 'price_moved';
    final api = FakeApi({'POST /v1/cups/1/auction/bids': (_) => throw Refused(409, code, 'Not taken.')});
    await cup(
      tester,
      cupMessage(
        auction: lot(),
        me: you(can: _bidding),
      ),
      api: api,
    );
    for (final said in [findsNothing, findsOneWidget]) {
      await tester.tap(find.bySemanticsLabel('Bid ₹2 Cr'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Not taken.'), said);
      code = 'too_late';
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('who is nominated stays while other parts are shown, and the bar sends it', (tester) async {
    final api = FakeApi({
      'GET /v1/cups/1/shortlist': (_) => {'players': []},
      'PUT /v1/cups/1/auction/nominations': (_) => {'version': 5},
    });
    await cup(
      tester,
      cupMessage(
        auction: lot(phase: 'nominating', player: null, round: 1, next: null),
        me: you(can: ['nominate']),
      ),
      api: api,
    );
    Future<void> part(String name) async {
      await tester.tap(find.text(name).hitTestable().last);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    final send = find.descendant(of: find.byType(AuctionBar), matching: find.text('Nominate'));
    await tester.tap(send);
    expect(api.asked.where((r) => r.$1 != 'GET /v1/cups/1/shortlist' && r.$1 != 'GET /v1/auction-commentary'), isEmpty);
    await tester.tap(find.byType(Tick).hitTestable().first);
    await tester.pump(const Duration(milliseconds: 300));
    await part('Players');
    expect(find.text('1 of 4').hitTestable(), findsOneWidget);
    await tester.tap(send);
    await tester.pump();
    expect(api.asked.last.$2!['players'], hasLength(1));
    await part('Auction');
    expect(find.byWidgetPredicate((w) => w is Tick && w.on).hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('short squads are accepted for the state that was seen, not for a newer one', (tester) async {
    final api = FakeApi({
      'GET /v1/cups/1/shortlist': (_) => {'players': []},
      'POST /v1/cups/1/auction/end': (_) => {'version': 7},
    });
    Json paused(int version) => cupMessage(
      version: version,
      auction: lot(paused: true, accelerated: true, round: 1, problem: 'Two squads cannot be completed.'),
      me: you(can: ['pace', 'endAuction']),
    );
    final room = await cup(tester, paused(5), api: api);
    final button = find.text('Finish with short squads');
    await tester.scrollUntilVisible(
      button,
      200,
      scrollable: find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first,
    );
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await tester.pumpAndSettle();
    room.receive(paused(6));
    await tester.pump();
    await tester.tap(button.last);
    await tester.pump();
    final end = api.asked.where((r) => r.$1 != 'GET /v1/cups/1/shortlist' && r.$1 != 'GET /v1/auction-commentary').single;
    expect(end.$1, 'POST /v1/cups/1/auction/end');
    expect(end.$2, {'problemSeen': 5});
    room.receive(paused(7));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('everything to press is large enough for a thumb, and all text can be read', (tester) async {
    final semantics = tester.ensureSemantics();
    await cup(
      tester,
      cupMessage(
        auction: lot(price: 200, leader: 2, next: 220),
        me: you(can: _bidding),
        // About as long as a name can be.
        teams: [
          team(1, 'Bremen Badgers', manager: 'me'),
          team(2, 'The Very Long Named Wanderers', manager: 'rival'),
        ],
      ),
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the countdown follows the corrected clock, stops at zero and goes on after a bid', (tester) async {
    var now = 1000000;
    final link = DeadLink(device: () => now);
    final seconds = <int>[];
    Widget at(int end) => MaterialApp(
      home: Center(
        child: Countdown(link: link, end: DateTime.fromMillisecondsSinceEpoch(end), size: 72, onSecond: seconds.add),
      ),
    );
    Future<void> pass(int ms) {
      now += ms;
      return tester.pump(Duration(milliseconds: ms));
    }

    await tester.pumpWidget(at(1003000));
    for (var i = 0; i < 8; i++) {
      await pass(500);
    }
    expect(seconds, [3, 2, 1, 0]);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(at(now + 10000));
    await pass(500);
    expect(seconds.last, 10);
    expect(tester.binding.hasScheduledFrame, isTrue);
  });

  test('a clock is written as seconds, then as minutes', () {
    expect([0, 1, 999, 1001, 59000, 60000, 61500].map(clockText), ['0', '1', '1', '2', '59', '1:00', '1:02']);
  });

  test('money', () => expect([0, 20, 100, 105, 1250, 10000].map(shortMoney), ['₹0', '₹20 L', '₹1 Cr', '₹1.05 Cr', '₹12.5 Cr', '₹100 Cr']));

  testWidgets('the most a team can bid is the number of the server', (tester) async {
    final teams = [team(1, 'Granite Badgers', manager: 'me', left: 5280), team(2, 'Wanderers')..['mostToBid'] = 0];
    await cup(
      tester,
      cupMessage(
        auction: lot(),
        me: you(can: _bidding),
        teams: teams,
      ),
    );
    expect(find.text('You can bid up to ₹50 Cr'), findsOneWidget);
    await tester.tap(find.text('Teams'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('₹52.8 Cr left', findRichText: true), findsOneWidget);
  });

  testWidgets('the last sale, the set on sale, and the robot of a computer that leads', (tester) async {
    Json message(int version, int? buyer) => cupMessage(
      version: version,
      auction: lot(price: 200, leader: 2, next: 220),
      me: you(can: _bidding),
      teams: [
        team(1, 'Granite Badgers', manager: 'me'),
        team(2, 'Wanderers'),
      ],
      results: [
        {'player': 'p4', 'team': buyer, 'price': buyer == null ? null : 550, 'round': 0},
      ],
    );
    final room = await cup(tester, message(5, 1)), name = pool['p4']!.name, words = saleText(room, pool);
    expect(find.text('to you'), findsOneWidget);
    expect(find.text(words), findsOneWidget);
    expect(words, 'Set 1 of 2, 1 more');
    expect(room.cup.team(2)!.computer, isTrue);
    expect(find.byType(Robot).hitTestable(), findsOneWidget);
    room.receive(message(6, null));
    await tester.pump(const Duration(seconds: 1));
    // On the sea, and among the last sales.
    expect(find.text('Unsold', skipOffstage: false), findsNWidgets(2));
    expect(find.text(name), findsWidgets);
    expect(find.text('to you'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  test('a link to a cup', () {
    final link = CupLink.read('https://example.com/cups/7?code=ABC123')!;
    expect((link.id, link.code), (7, 'ABC123'));
    expect(CupLink.read('/cups/7')!.code, isNull);
    expect(CupLink.read('ABC123'), isNull);
  });

  test('one cue for each change', () {
    const base = (player: 'a', round: 0, leader: null, bidding: true, results: 3);
    Moment m({String? player = 'a', int? leader, bool bidding = true, int results = 3}) =>
        (player: player, round: 0, leader: leader, bidding: bidding, results: results);
    Cue? cue(Moment before, Moment after, {int? buyer}) => cueFor(before, after, you: 1, buyer: buyer);
    expect(cueFor(null, base), isNull);
    expect(cue(base, m(leader: 2)), Cue.bid);
    expect(cue(m(leader: 2), m(leader: 1)), Cue.own);
    expect(cue(m(leader: 1), m(leader: 2)), Cue.outbid);
    expect(cue(m(leader: 1), m(player: 'b', results: 4), buyer: 1), Cue.bought);
    expect(cue(m(leader: 2), m(player: 'b', results: 4), buyer: 2), Cue.sold);
    expect(cue(base, m(player: 'b', results: 4)), Cue.unsold);
    expect(cue(m(player: null, bidding: false), base), Cue.lot);
    expect(cue(base, m(player: null, bidding: false)), isNull);
  });
}
