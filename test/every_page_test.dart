/// The menu around every page: it is reached from all of them, leads away from all of them, and leaves them as they were.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cricket/account.dart';
import 'package:cricket/ball_view.dart';
import 'package:cricket/buzz.dart';
import 'package:cricket/career.dart';
import 'package:cricket/chat.dart';
import 'package:cricket/chronicle.dart';
import 'package:cricket/cup.dart';
import 'package:cricket/fixture.dart';
import 'package:cricket/fixtures.dart';
import 'package:cricket/franchise.dart';
import 'package:cricket/frame.dart';
import 'package:cricket/front.dart';
import 'package:cricket/ground.dart';
import 'package:cricket/gullyverse.dart';
import 'package:cricket/immortal.dart';
import 'package:cricket/inbox.dart';
import 'package:cricket/legacy.dart';
import 'package:cricket/licences.dart';
import 'package:cricket/match.dart';
import 'package:cricket/match3d.dart';
import 'package:cricket/market.dart';
import 'package:cricket/menu.dart';
import 'package:cricket/models.dart';
import 'package:cricket/motion.dart';
import 'package:cricket/organise.dart';
import 'package:cricket/people.dart';
import 'package:cricket/contest.dart';
import 'package:cricket/room.dart';
import 'package:cricket/scene.dart';
import 'package:cricket/session.dart';
import 'package:cricket/settings.dart';
import 'package:cricket/statistics.dart';
import 'package:cricket/team_form.dart';
import 'package:cricket/team_sheet.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/trades.dart';
import 'package:cricket/verse_news.dart';
import 'package:cricket/watch.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

final _world = World({
  'regions': [
    {
      for (final part in ['champion', 'manager', 'personality', 'philosophy', 'slogan', 'crown', 'culture', 'history']) part: 'Royals',
      'id': 'amberfell',
      'name': 'Amberfell',
      'tournament': 'The Amberfell Crown',
      'contenders': <String>[],
      'climate': 1,
      'pitch': 'flat',
    },
  ],
  'philosophies': ['The Fortress'],
  'divisions': ['The Elite', 'The Beginning'],
  'difficulties': ['contender'],
  'groupSize': 8, 'up': 4, 'down': 2, 'championsLeast': 16, 'contract': 3, 'retiresAt': 40, 'sloganLeast': 3, 'sloganMost': 50, //
  'purse': 10000, 'squadLeast': 18, 'squadMost': 25, 'divisionMatches': 7, 'regionMatches': 7, 'lastMatches': 8,
});

final _career = Career({
  'franchise': {
    'id': 1, 'name': 'The Extraordinarily Long Wanderers', 'region': 'amberfell', 'slogan': 'We never stop', //
    'philosophy': 'The Fortress', 'pitch': 'flat', 'ground': 'Lantern Lane', 'climate': 1, 'jersey': 'mantas', //
    'backupJersey': 'outlaws', 'emblem': 'Tiger', 'division': 2, 'bestDivision': 2, 'season': 2, 'title': 'The Challenger', //
    'foundedAt': '2026-12-01T10:00:00Z', 'squad': <Json>[],
  },
  'tournaments': <Json>[],
  'current': {'glory': null, 'immortal': null},
  'crowns': <String>[],
  'waiting': {'division': 0, 'since': null, 'champions': 0, 'championsSince': null},
  'you': <String, dynamic>{},
});

final _sheet = TeamSheetPage(
  rival: 'The Extraordinarily Long Wanderers',
  players: [...pool.keys],
  edge: List.filled(40, 68.5),
  from: const {
    'xi': ['p1', 'p2', 'p3'],
    'leaders': {'captain': 'p1', 'vice': '', 'keeper': 'p2'},
    'tactics': {
      'bat': [3, 2, 4],
      'bowl': [1, 2, 255],
      'fields': <Json>[],
    },
  },
  save: (_, _) async => false,
);

/// All that lies on top of a place, by the name of its class.
final _pages = <String, Widget Function(Room)>{
  'AccountPage': (_) => const AccountPage(),
  'BuzzPage': BuzzPage.new,
  'CareerPage': (_) => CareerPage(pool['p2']!),
  'ChroniclePage': (_) => const ChroniclePage(),
  'CupPage': (_) => const CupPage(CupLink(1)),
  'CupStatistics': CupStatistics.new,
  'DatesPage': DatesPage.new,
  'EntryPage': (_) => EntryPage(_career.franchise!, title: 'The Amberfell Crown', submit: 'Begin with draft', save: (_) async => null),
  'FixturePage': (r) => FixturePage(r, 2),
  'FranchisePage': (_) => FranchisePage(_world, (_) async {}),
  'FriendlyPage': (_) => Place.friendly.page,
  'GlorySquadPage': (_) => GlorySquadPage(_career),
  'GroundPage': (r) => GroundPage(r, 1),
  'GullyversePage': (_) => const GullyversePage(part: 1),
  'HallOfFamePage': (_) => HallOfFamePage(_world),
  'ImmortalPage': (_) => const ImmortalPage(Contest.conquest),
  'InboxPage': (_) => const InboxPage(),
  'LicencesPage': (_) => const LicencesPage(),
  'MatchPage': (_) => const MatchPage(2),
  'NewsPage': (_) => const NewsPage(),
  'OfferPage': OfferPage.new,
  'OrganisePage': OrganisePage.new,
  'PeoplePage': (_) => const PeoplePage(),
  'PlanPage': (_) => const PlanPage(title: 'Tactics', parts: {'Fields': SizedBox()}, buttons: []),
  'QuickPage': (_) => Place.quick.page,
  'RecordsPage': (_) => RecordsPage(_world),
  'RegionPage': (_) => const RegionPage(Contest.conquest, 'amberfell'),
  'RivalsPage': (_) => const RivalsPage(),
  'SeasonStatistics': (_) => const SeasonStatistics({'id': 9, 'number': 3, 'status': 'running', 'champion': null}),
  'SettingsPage': (_) => const SettingsPage(),
  'TakeOverPage': (_) => const TakeOverPage(1, 'abc'),
  'TeamForm': TeamForm.new,
  'TeamSheetPage': (_) => _sheet,
  'WatchPage': (_) => WatchPage('abc', link: DeadLink()),
};

/// Those that are only places, those that are a part of another page, and the one before there is a team.
const _others = {
  'FrontPage', 'MatchesPage', 'StatisticsPage', 'GuidePage', 'BugPage', //
  'AuctionPage', 'ChatPage', 'HomePage', 'PlayersPage', 'SquadsPage', 'TablePage', 'TradesPage', 'RecruitmentPage', //
  'FirstPage', 'ScenePage',
};

final _record = [
  for (final line in const LineSplitter().convert(utf8.decode(gzip.decode(File('test/innings.jsonl.gz').readAsBytesSync()))))
    jsonDecode(line) as Json,
];

/// A match in plain play, as the only thing the app knows.
Json _playing() {
  final now = _record.lastWhere((m) => m['type'] == 'turn' && m['play'] != null && m['break'] == null && m['status'] == 'playing');
  return {..._record.first, ...now, 'type': 'match', 'endsAt': null};
}

const _channel = MethodChannel('cricket/match3d');
final _screen = GlobalKey();

void main() {
  final asked = <String>[];

  setUpAll(() async {
    await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    for (final font in ['InstrumentSans', 'RobotoCondensed']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });
  setUp(() {
    asked.clear();
    FlutterSecureStorage.setMockInitialValues({});
    final phone = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    phone.setMockMethodCallHandler(const MethodChannel('cricket/phone'), (_) async => null);
    phone.setMockMethodCallHandler(_channel, (call) async {
      asked.add(call.method);
      return call.method == 'open' ? 5 : null;
    });
  });

  Future<FrameState> show(WidgetTester tester, Session s, {Size size = const Size(360, 740), double text = 1}) async {
    tester.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      RepaintBoundary(
        key: _screen,
        child: SessionScope(
          session: s,
          child: MaterialApp(theme: theme, debugShowCheckedModeBanner: false, home: const Frame()),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    return tester.state(find.byType(Frame));
  }

  // Not all of them come to rest: something loads, or a clock runs.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  /// Kept only where a folder for it is named, to be looked at.
  Future<void> keep(WidgetTester tester, String name) async {
    final folder = Platform.environment['SHOTS'];
    if (folder == null) return;
    // The shirts are read from files.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() async {
      final image = await (_screen.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$folder/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  final button = find.byTooltip('Open the menu').hitTestable();
  Finder entry(String label) => find.descendant(
    of: find.byType(Menu),
    matching: find.byWidgetPredicate((w) => w is Press && (w.label ?? '').startsWith(label) || w is Tooltip && w.message == label),
  );

  test('no page is forgotten here, and none has a header of its own', () {
    final own = <String>{}, bare = <String>{};
    for (final file in Directory('lib').listSync().whereType<File>()) {
      final code = file.readAsStringSync(), name = file.uri.pathSegments.last;
      own.addAll([for (final m in RegExp(r'class ([A-Z]\w*Page) extends').allMatches(code)) m[1]!]);
      if (RegExp(r'\b(Scaffold|AppBar)\(').hasMatch(code)) bare.add(name);
    }
    expect(own.difference({..._pages.keys, ..._others}), isEmpty);
    expect(bare, {'scene.dart', 'frame.dart', 'front.dart', 'first.dart'});
  });

  for (final text in [1.0, 2.0]) {
    testWidgets('every page has the menu, text x$text', (tester) async {
      final s = session(FakeApi()), room = Room(s.api, DeadLink(), 1, me: 1)..receive(cupMessage());
      final frame = await show(tester, s, text: text);
      for (final place in Place.values) {
        frame.go(place);
        await settle(tester);
        expect(button, findsOneWidget, reason: place.name);
        expect(find.byTooltip('Back').hitTestable(), findsNothing, reason: place.name);
      }
      for (final MapEntry(key: name, value: page) in _pages.entries) {
        frame.go(Place.home);
        frame.lay(page(room));
        await settle(tester);
        expect(tester.takeException(), isNull, reason: name);
        expect(button, findsOneWidget, reason: name);
        final menu = tester.getRect(button), back = tester.getRect(find.byTooltip('Back').hitTestable());
        expect(menu.size, const Size(48, 48), reason: name);
        expect((back.left, menu.right, menu.top), (12, 348, back.top), reason: name);
        for (final e in find.descendant(of: find.byType(Top).hitTestable(), matching: find.byType(IconButton)).evaluate()) {
          final other = tester.getRect(find.byWidget(e.widget));
          expect(other.right <= menu.left - 8 || other == menu, isTrue, reason: '$name: the buttons do not touch');
        }
        await tester.tap(button);
        await settle(tester);
        expect(frame.menu.value, 1, reason: name);
        frame.close();
        await settle(tester);
      }
      await tester.pumpWidget(const SizedBox());
      room.dispose();
      await tester.pump(const Duration(seconds: 1));
    });
  }

  testWidgets('three pages deep an entry of the menu leads there, and back from it to Home', (tester) async {
    final s = session(FakeApi()), frame = await show(tester, s);
    for (final (label, there) in [
      ('Matches', find.byWidget(Place.matches.page)),
      ('Home', find.byType(FrontPage)),
      ('Settings', find.byType(SettingsPage)),
    ]) {
      frame.go(Place.home);
      for (final page in [const CupPage(CupLink(1)), const MatchPage(2), CareerPage(pool['p2']!)]) {
        frame.lay(page);
        await settle(tester);
      }
      await tester.tap(button);
      await settle(tester);
      await tester.ensureVisible(entry(label).first);
      await tester.pump();
      await tester.tap(entry(label).first);
      await settle(tester);
      expect(there.hitTestable(), findsOneWidget, reason: label);
      for (final old in [CupPage, MatchPage, CareerPage]) {
        expect(find.byType(old, skipOffstage: false), findsNothing, reason: label);
      }
      if (label == 'Home') continue;
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.byType(FrontPage).hitTestable(), findsOneWidget, reason: label);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('keyboard focus stays on the visible side of the menu', (tester) async {
    final frame = await show(tester, session(FakeApi()));
    frame.lay(CareerPage(pool['p2']!));
    await settle(tester);
    final menu = find.byType(Menu, skipOffstage: false);
    final page = find.byType(CareerPage);
    bool blocked(Finder child) => tester
        .widgetList<ExcludeFocus>(find.ancestor(of: child, matching: find.byType(ExcludeFocus, skipOffstage: false)))
        .any((focus) => focus.excluding);

    expect(blocked(menu), isTrue);
    expect(blocked(page), isFalse);
    await tester.tap(button);
    await settle(tester);
    expect(blocked(menu), isFalse);
    expect(blocked(page), isTrue);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(blocked(menu), isTrue);
    expect(blocked(page), isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('back closes the menu first, and the phone knows that back stays in the app', (tester) async {
    final told = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.setFrameworkHandlesBack') told.add(call.arguments);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final frame = await show(tester, session(FakeApi()));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    frame.lay(CareerPage(pool['p2']!));
    await settle(tester);
    expect(told.last, isTrue);
    await tester.tap(button);
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(frame.menu.value, 0);
    expect(find.byType(CareerPage).hitTestable(), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(CareerPage), findsNothing);
    expect(told.last, isFalse, reason: 'on the home page back leaves the app');
    frame.go(Place.matches);
    await settle(tester);
    expect(told.last, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('a back gesture that shows where it leads closes the menu too, and otherwise takes the page', (tester) async {
    final frame = await show(tester, session(FakeApi()));
    Future<void> tell(String what, [Object? arguments]) => tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/backgesture',
      const StandardMethodCodec().encodeMethodCall(MethodCall(what, arguments)),
      (_) {},
    );
    Future<void> swipe() async {
      for (final (what, far) in [('startBackGesture', 0.0), ('updateBackGestureProgress', 0.6)]) {
        await tell(what, {
          'touchOffset': [5.0, 300.0],
          'progress': far,
          'swipeEdge': 0,
        });
        await tester.pump();
      }
      await tell('commitBackGesture');
      await settle(tester);
    }

    frame.lay(CareerPage(pool['p2']!));
    await settle(tester);
    await tester.tap(button);
    await settle(tester);
    await swipe();
    expect(frame.menu.value, 0);
    expect(find.byType(CareerPage).hitTestable(), findsOneWidget);
    await swipe();
    expect(find.byType(CareerPage), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('the menu marks the page in front', (tester) async {
    final frame = await show(tester, session(FakeApi()));
    Menu menu() => tester.widget(find.byType(Menu, skipOffstage: false));
    frame
      ..go(Place.matches)
      ..lay(const CupPage(CupLink(1)));
    await settle(tester);
    expect((menu().place, frame.beside), (Place.matches, null));
    frame.show(const SettingsPage());
    await settle(tester);
    expect((menu().place, frame.beside), (null, SettingsPage));
    // What was opened on it goes, and it stays the same page.
    final page = tester.element(find.byType(SettingsPage));
    frame.lay(const AccountPage());
    await settle(tester);
    expect(frame.beside, AccountPage);
    frame.show(const SettingsPage());
    await settle(tester);
    expect(tester.element(find.byType(SettingsPage).hitTestable()), page);
    expect(find.byType(AccountPage, skipOffstage: false), findsNothing);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect((menu().place, frame.beside), (Place.matches, null));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  Future<(Session, FrameState)> match(WidgetTester tester, Size size) async {
    final now = _playing();
    final ids = [for (final t in now['teams'] as List) ...(t['squad'] as List).cast<String>()];
    final s = Session(FakeApi(), FakeAccounts(), link: DeadLink(device: () => DateTime.parse(now['now']).millisecondsSinceEpoch))
      ..user = User({'id': 1, 'name': 'me'})
      ..players = {for (final (i, id) in ids.indexed) id: Player(player(id, name: 'Orlo ${'Velako'.substring(0, 3 + i % 4)}$i'))};
    final frame = await show(tester, s, size: size);
    frame.lay(const MatchPage(2));
    await settle(tester);
    (s.link as DeadLink).watcher.receive(now);
    await settle(tester);
    return (s, frame);
  }

  testWidgets('a match is as it was when the menu closes over it: one 3D view, and no 2D first', (tester) async {
    scene3d = Match3d.new;
    addTearDown(() => scene3d = null);
    final (_, _) = await match(tester, const Size(390, 844));
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      _channel.name,
      const StandardMethodCodec().encodeMethodCall(const MethodCall('said', [0, 0])),
      (_) {},
    );
    await tester.pump();
    expect(find.byType(Texture), findsOneWidget);
    final page = tester.state(find.byType(MatchPage)), view = tester.state(find.byType(Match3d));
    for (var i = 0; i < 2; i++) {
      await tester.tap(button);
      await settle(tester);
      expect(asked.last, 'see', reason: 'nothing is drawn behind the menu');
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.byType(Texture).hitTestable(), findsOneWidget, reason: 'and no 2D comes first');
      expect((tester.state(find.byType(MatchPage)), tester.state(find.byType(Match3d))), (page, view));
    }
    expect(asked.where((c) => c == 'open'), hasLength(1));
    expect(asked, isNot(contains('close')));
    await tester.pumpWidget(const SizedBox());
    expect(asked.last, 'close');
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a bar leads back to a match that is on, and leaves when the match is over', (tester) async {
    var status = 'playing';
    final now = _playing(),
        other = FakeApi({
          'GET /v1/matches/2': (_) => {...now, 'status': status},
        });
    final s = session(other), frame = await show(tester, s, size: const Size(360, 740));
    final back = find.text('Back to match').hitTestable();
    frame.lay(const MatchPage(2));
    await settle(tester);
    (s.link as DeadLink).watcher.receive(now);
    await settle(tester);
    expect(back, findsNothing);
    frame.show(const SettingsPage());
    await settle(tester);
    expect(back, findsOneWidget);
    await keep(tester, 'bar-settings');
    await tester.tap(back);
    await settle(tester);
    expect(find.byType(MatchPage), findsOneWidget);
    expect(back, findsNothing);
    frame.go(Place.matches);
    await settle(tester);
    expect(back, findsOneWidget);
    await keep(tester, 'bar-matches');
    frame.go(Place.home);
    await settle(tester);
    expect(back, findsNothing);
    frame.go(Place.statistics);
    await settle(tester);
    expect(back, findsOneWidget);
    status = 'finished';
    await tester.pump(const Duration(seconds: 10));
    await settle(tester);
    expect(back, findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('what is typed stays under the menu, and the keyboard goes', (tester) async {
    final s = session(FakeApi()), room = Room(s.api, DeadLink(), 1, me: 1)..receive(cupMessage());
    final frame = await show(tester, s);
    frame.lay(ScenePage(title: 'Chat', body: ChatPage(room)));
    await settle(tester);
    final field = find.byType(TextField).hitTestable();
    await tester.enterText(field, 'Well bowled');
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.tap(button);
    await settle(tester);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Well bowled').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    room.dispose();
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the tactics chosen so far stay under the menu', (tester) async {
    final frame = await show(tester, session(FakeApi()));
    frame.lay(_sheet);
    await settle(tester);
    await tester.tap(find.text('Tactics'));
    await settle(tester);
    final page = tester.state(find.byType(TeamSheetPage)), tabs = DefaultTabController.of(tester.element(find.text('Tactics')));
    expect(tabs.index, 2);
    await tester.tap(button);
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(tester.state(find.byType(TeamSheetPage).hitTestable()), page);
    expect((DefaultTabController.of(tester.element(find.text('Tactics'))), tabs.index), (tabs, 2));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('an auction runs on under the menu', (tester) async {
    final s = session(FakeApi()), frame = await show(tester, s);
    frame.lay(const CupPage(CupLink(1)));
    await settle(tester);
    ((s.link as DeadLink).watcher as Room).receive(cupMessage(auction: lot(price: 200, leader: 2, next: 220)));
    await settle(tester);
    final page = tester.state(find.byType(CupPage));
    await tester.tap(button);
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(tester.state(find.byType(CupPage)), page);
    expect(button, findsOneWidget);
    await keep(tester, 'auction');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the headers, to be looked at', skip: Platform.environment['SHOTS'] == null, (tester) async {
    const size = Size(390, 844);
    final (_, over) = await match(tester, size);
    await keep(tester, 'match');
    over.toggle();
    await settle(tester);
    await keep(tester, 'match-menu');
    await tester.pumpWidget(const SizedBox());
    for (final (name, page, text) in <(String, Widget, double)>[
      ('cup', const CupPage(CupLink(1)), 1),
      ('player', CareerPage(pool['p2']!), 1),
      ('player-360-x2', CareerPage(pool['p2']!), 2),
      ('settings', const SettingsPage(), 1),
    ]) {
      final s = session(
        FakeApi({
          'GET /v1/players/p2/career': (_) => {
            'figures': {
              'matches': 6, 'points': 412, 'catches': 3, 'keeping': 0, 'innings': 6, 'runs': 312, 'average': '52.0', //
              'strikeRate': '151.2', 'best': 88, 'fifties': 3, 'hundreds': 0, 'sixes': 14, 'fours': 30, //
              'longestSix': {'metres': 104}, 'averageSix': '86', 'bowled': 0, 'wickets': 0, 'economy': '0', //
              'bowlingAverage': '0', 'bestBowling': '0/0', 'dotsBowled': 0, 'maidens': 0, 'directHits': 1, //
              'assistedRunOuts': 1, 'stumpings': 0, 'runsIn': [100, 112, 100], 'ballsIn': [60, 80, 66], //
              'againstPace': {'runs': 200, 'balls': 130, 'outs': 4}, 'againstSpin': {'runs': 112, 'balls': 76, 'outs': 2}, //
              'bowledIn': [0, 0, 0], 'concededIn': [0, 0, 0], 'wicketsIn': [0, 0, 0], //
              'toLeftHanded': {'balls': 0, 'conceded': 0, 'wickets': 0}, 'toRightHanded': {'balls': 0, 'conceded': 0, 'wickets': 0}, //
            },
            'cups': <Json>[],
            'teams': <Json>[],
          },
        }),
      );
      final frame = await show(tester, s, size: text == 1 ? size : const Size(360, 740), text: text);
      name == 'settings' ? frame.show(page) : frame.lay(page);
      await settle(tester);
      if (name == 'cup') {
        ((s.link as DeadLink).watcher as Room).receive(
          cupMessage(
            status: 'open',
            me: you(can: ['chat'], auction: false),
          ),
        );
        await settle(tester);
      }
      await keep(tester, name);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }
  });
}
