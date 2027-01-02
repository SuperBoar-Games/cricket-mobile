/// The Gullyverse in its states, on the smallest phone and with very large text, and what a tap asks the server.
library;

import 'package:cricket/chronicle.dart';
import 'package:cricket/cup.dart';
import 'package:cricket/cup_teams.dart';
import 'package:cricket/cups.dart';
import 'package:cricket/franchise.dart';
import 'package:cricket/frame.dart';
import 'package:cricket/front.dart';
import 'package:cricket/gullyverse.dart';
import 'package:cricket/immortal.dart';
import 'package:cricket/kit.dart';
import 'package:cricket/kit_picker.dart';
import 'package:cricket/legacy.dart';
import 'package:cricket/market.dart';
import 'package:cricket/menu.dart';
import 'package:cricket/models.dart';
import 'package:cricket/room.dart';
import 'package:cricket/scene.dart';
import 'package:cricket/sea_chart.dart';
import 'package:cricket/session.dart';
import 'package:cricket/team_sheet.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/verse_news.dart';
import 'package:cricket/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

const _regions = ['Amberfell', 'Mosswick', 'Thornmere', 'Vellara', 'Kestrow', 'Dunmarch', 'Osprey Bay', 'Halcyon'];

final _world = {
  'regions': [
    for (final (i, name) in _regions.indexed)
      {
        'id': name.toLowerCase(),
        'name': name,
        'tournament': 'The $name Crown',
        'champion': '$name Royals',
        'manager': 'Corvin Ashdale',
        'personality': 'Cold and analytical',
        'philosophy': 'The Fortress',
        'slogan': 'Every ball asks a question.',
        'crown': 'Master of $name',
        'pitch': 'flat',
        'climate': i,
        'culture': 'Fearless batting on hot, dry wickets',
        'history': 'They built their empire on aggressive batting beneath the blazing sun.',
        'contenders': ['Dawn Chargers', 'Ember Blades', 'Golden Arrows'],
        'legendSquad': [
          for (final p in ['Tavish Merrow', 'Arlo Fenwick']) {'name': p, 'role': 'batter'},
        ],
        'clubs': [
          {'name': '$name Royals', 'manager': 'Corvin Ashdale', 'ground': 'The Citadel'},
          {'name': 'Dawn Chargers', 'manager': 'Isolde Wren', 'ground': 'Ember Field'},
        ],
      },
  ],
  'philosophies': ['The Fortress', 'Spin Dynasty'],
  'divisions': ['The Elite', 'The Masters', 'The Contenders', 'The Beginning'],
  'difficulties': ['contender', 'elite', 'legendary', 'immortal'],
  'groupSize': 8,
  'up': 4,
  'down': 2,
  'championsLeast': 16,
  'contract': 3,
  'retiresAt': 40,
  'sloganLeast': 3,
  'sloganMost': 50,
  'purse': 10000,
  'squadLeast': 18,
  'squadMost': 25,
  'divisionMatches': 7,
  'regionMatches': 7,
  'lastMatches': 8,
};

Json _signed(String id, String name, {int price = 300, int left = 2, bool kept = true}) => {
  ...player(id, name: name),
  'price': price,
  'contractLeft': left,
  'kept': kept,
  'gains': {'timing': 2},
  'injury': {'kind': 'hamstring', 'misses': 2},
};

Json _tournament(int cup, String name, {String status = 'finished', String kind = 'division', bool champion = false}) => {
  'cup': cup,
  'name': name,
  'status': status,
  'team': 1,
  'mode': kind == 'division' ? 'glory' : 'immortal',
  'kind': kind,
  if (kind == 'division') ...{'division': 4, 'cycle': 1, 'group': 1} else ...{'region': 'amberfell', 'difficulty': 'elite', 'attempt': 1},
  'startedAt': '2026-12-01T10:00:00Z',
  'finishedAt': status == 'finished' ? '2026-12-08T10:00:00Z' : null,
  'rank': status == 'finished' ? 1 : null,
  'points': 12,
  'played': 7,
  'won': 6,
  'lost': 1,
  'netRunRate': 1.2,
  'champion': champion,
  'nextDivision': kind == 'division' && status == 'finished' ? 3 : null,
  'bestPlayer': status == 'finished' ? {'id': 'g1', 'name': 'Milo Thornbury'} : null,
  'legendsBeaten': 0,
};

Json _career({
  List<Json> squad = const [],
  List<Json> tournaments = const [],
  int? glory,
  int? immortal,
  String? since,
  List<String> can = const [],
  Json? finances,
}) => {
  'franchise': {
    'id': 1,
    'name': 'The Extraordinarily Long Wanderers',
    'region': 'amberfell',
    'slogan': 'We never stop running between the wickets',
    'philosophy': 'The Fortress',
    'pitch': 'flat',
    'ground': 'Lantern Lane',
    'climate': 1,
    'jersey': 'mantas',
    'backupJersey': 'outlaws',
    'emblem': 'Tiger',
    'division': 3,
    'bestDivision': 2,
    'season': 2,
    'title': 'The Challenger',
    'foundedAt': '2026-12-01T10:00:00Z',
    'squad': squad,
    'finances': ?finances,
  },
  'tournaments': tournaments,
  'current': {'glory': glory, 'immortal': immortal},
  'crowns': [
    for (final t in tournaments)
      if (t['region'] != null && t['champion'] == true) t['region'],
  ],
  'qualified': false,
  'waiting': {'division': since == null ? 0 : 3, 'since': since, 'champions': 0, 'championsSince': null},
  'you': {
    for (final a in ['edit', 'enterSeason', 'leaveSeason', 'enterChampions', 'leaveChampions', 'enterCampaign', 'enterImmortality'])
      a: {'allowed': can.contains(a), 'reason': 'Finish your tournament first.'},
  },
};

final Json _nobody = {
  ..._career(can: ['edit']),
  'franchise': null,
};

final _climates = {
  'climates': [
    for (var i = 0; i < 8; i++) {'id': i, 'label': 'Hot and dry $i', 'note': 'Little rain.', 'wetDays': 0.1},
  ],
};

final _hall = {
  'franchises': [
    for (var i = 1; i < 4; i++)
      {
        'id': i,
        'name': 'Franchise number $i',
        'manager': 'someone',
        'emblem': 'Tiger',
        'jersey': 'mantas',
        'region': 'amberfell',
        'title': 'The Challenger',
        'you': i == 2,
        'division': i,
        'bestDivision': i,
        'played': 14,
        'won': 9,
        'crowns': 1,
        'legendsBeaten': 1,
        'championsLeagues': 0,
        'titles': 1,
        'tiers': [
          {
            'difficulty': 'elite',
            'attempts': 2,
            'crowns': 1,
            'legendsBeaten': 1,
            'unbeaten': 1,
            'lastTournamentsWon': 0,
            'played': 7,
            'won': 6,
          },
        ],
      },
  ],
};

const _cup = {'id': 5, 'name': 'Division 3 Group 1', 'mode': 'glory'};
const _team = {'id': 1, 'name': 'Bremen Badgers', 'cup': 5, 'jersey': 'yetis', 'emblem': 'Rhino'};

final _news = <String, dynamic Function(Json?)>{
  'GET /v1/gullyverse/stories': (_) => {
    'stories': [
      {
        'id': 's1',
        'cup': 5,
        'type': 'Match report',
        'title': 'The Badgers win from nowhere',
        'body': 'Nine runs were needed from the last over.',
        'teams': [1],
        'at': '2026-12-01T10:00:00Z',
        'importance': 80,
      },
    ],
    'more': false,
    'cups': [_cup],
    'teams': [_team],
  },
  'GET /v1/gullyverse/supporters': (_) => {
    'supporters': [
      {'id': 'f1', 'cup': 5, 'team': 1, 'handle': 'badger_fan', 'personality': 'Loyal', 'body': 'I never doubted it.', 'reactions': 12},
    ],
    'more': false,
    'cups': [_cup],
    'teams': [_team],
  },
  'GET /v1/gullyverse/rivals': (_) => {
    'rivals': [
      {
        'id': 'r1',
        'mode': 'glory',
        'name': 'The Extraordinarily Long Wanderers',
        'manager': 'Corvin Ashdale',
        'computer': true,
        'cup': 5,
        'team': 2,
        'jersey': 'rhinos',
        'emblem': 'Rhino',
        'wins': 2,
        'losses': 1,
        'ties': 1,
        'intensity': 64,
        'status': 'Established rivalry',
        'events': [
          {'id': 'e1', 'label': 'A win by one run', 'points': 8, 'at': '2026-12-01T10:00:00Z', 'cup': 5},
        ],
      },
    ],
    'cups': [_cup],
  },
  'GET /v1/gullyverse/records?mode=glory': (_) => {
    'formats': [
      {
        'kind': 'division',
        'records': [
          {
            'title': 'Most runs in an innings',
            'text': '104 (55)',
            'cup': 5,
            'name': 'Division 3 Group 1',
            'team': 1,
            'teamName': 'Bremen Badgers',
            'players': [
              {'id': 'g1', 'name': 'Milo Thornbury'},
            ],
          },
        ],
      },
    ],
  },
};

Json _event(int id) => {'id': id, 'cup': null, 'kind': 'founded', 'detail': 'Event number $id.', 'at': '2026-12-0${id % 3 + 1}T10:00:00Z'};

FakeApi _api(Json career, [Map<String, dynamic Function(Json?)> more = const {}]) => FakeApi({
  'GET /v1/gullyverse': (_) => career,
  'GET /v1/gullyverse/world': (_) => _world,
  'GET /v1/climates': (_) => _climates,
  'GET /v1/gullyverse/franchises': (_) => _hall,
  'GET /v1/gullyverse/immortals': (_) => {'champions': []},
  'GET /v1/gullyverse/chronicle': (_) => {
    'events': [_event(9), _event(8)],
    'more': true,
  },
  'GET /v1/gullyverse/chronicle?before=8': (_) => {
    'events': [_event(7)],
    'more': false,
  },
  ..._news,
  ...more,
});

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

  Future<Session> show(WidgetTester tester, FakeApi api, Widget page, {double text = 1, double width = 360}) async {
    tester.view
      ..physicalSize = Size(width * 2, 1280)
      ..devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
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

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Future<void> scroll(WidgetTester tester, String to) async {
    await tester.scrollUntilVisible(find.text(to), 200, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
  }

  final won = _career(
    tournaments: [
      _tournament(3, 'The Amberfell Crown', kind: 'region', champion: true),
      _tournament(2, 'Division 4 Group 1', champion: true),
      _tournament(1, 'Division 4 Group 2', status: 'closed'),
    ],
    squad: [_signed('g1', 'Milo Thornbury'), _signed('g2', 'Arlo Fenwick', price: 900, left: 0, kept: false)],
    can: ['edit', 'enterSeason', 'enterCampaign'],
  );
  final states = {
    'nobody': _nobody,
    'a new franchise': _career(can: ['edit', 'enterSeason', 'enterCampaign']),
    'between two seasons': won,
    'waiting': _career(since: '2026-12-20T10:00:00Z', can: ['leaveSeason']),
    'in both modes': _career(
      tournaments: [
        _tournament(5, 'Division 3 Group 1', status: 'auction'),
        _tournament(4, 'The Amberfell Crown', status: 'league', kind: 'region'),
      ],
      glory: 5,
      immortal: 4,
    ),
  };
  for (final text in [1.0, 2.0]) {
    for (final MapEntry(key: name, value: career) in states.entries) {
      testWidgets('$name, text x$text', (tester) async {
        await show(tester, _api(career), const GullyversePage(), text: text);
        if (career['franchise'] == null) return scroll(tester, 'Create club');
        expect(find.widgetWithText(Tab, 'Immortal'), findsNothing);
        for (final part in ['Glory', 'Legacy']) {
          await tap(tester, find.widgetWithText(Tab, part));
          await tester.drag(find.byType(TabBarView), const Offset(0, -3000));
          await tester.pumpAndSettle();
        }
      });
    }
    testWidgets('the regions, the last tournaments, the squad and the form, text x$text', (tester) async {
      for (final mode in Contest.values) {
        for (final region in ['amberfell', null]) {
          await tester.pumpWidget(const SizedBox());
          await show(tester, _api(won), RegionPage(mode, region), text: text);
          await tester.drag(find.byType(Scrollable).last, const Offset(0, -6000));
          await tester.pumpAndSettle();
        }
        await tester.pumpWidget(const SizedBox());
        await show(tester, _api(won), ImmortalPage(mode), text: text);
      }
      await show(tester, _api(won), GlorySquadPage(Career(won)), text: text);
      await scroll(tester, 'Milo Thornbury');
      expect(find.text('New contract'), findsOneWidget);
      expect(find.text('Misses 2 matches'), findsWidgets);
      await show(tester, _api(won), FranchisePage(World(_world), (_) async {}, own: Career(won).franchise), text: text);
      for (final step in ['Club', 'Colours']) {
        await tap(tester, find.widgetWithText(Tab, step));
      }
    });
    testWidgets('the chronicle, the news, the rivals, the hall of fame and the records, text x$text', (tester) async {
      final world = World(_world);
      for (final page in [const ChroniclePage(), const RivalsPage(), HallOfFamePage(world), RecordsPage(world), const NewsPage()]) {
        await show(tester, _api(won), page, text: text);
        expect(find.byType(Blank), findsNothing);
        await tester.drag(find.byType(Scrollable).last, const Offset(0, -3000));
        await tester.pumpAndSettle();
      }
      await tap(tester, find.widgetWithText(Tab, 'Supporters'));
      await show(tester, _api(won), HallOfFamePage(world), text: text);
      // The first three also stand on the rocks, unless the words are large.
      expect(find.text('Franchise number 1'), text == 1 ? findsNWidgets(2) : findsOneWidget);
      await tap(tester, find.text('Franchise number 1').last);
      expect(find.textContaining('Elite: 2 campaigns'), findsOneWidget);
    });
  }

  testWidgets('Glory only offers allowed queue actions and keeps its squad within Glory', (tester) async {
    final waiting = _career(since: '2026-12-20T10:00:00Z', can: ['leaveSeason'], immortal: 4);
    await show(tester, _api(waiting), const GullyversePage());
    final start = find.widgetWithText(FilledButton, 'Start with computer teams');
    await scroll(tester, 'Start with computer teams');
    expect(tester.widget<FilledButton>(start).onPressed, isNull);
    expect(find.textContaining('Finish your tournament first.'), findsWidgets);
    expect(find.text('Leave the queue'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await show(tester, _api(waiting), GlorySquadPage(Career(waiting)));
    expect(find.text('Squad of the campaign'), findsNothing);
    expect(find.textContaining('Join the season to get fixtures.'), findsOneWidget);
  });

  testWidgets('without a franchise Immortal has a page of its own', (tester) async {
    await show(tester, _api(_nobody), const GullyversePage(part: 1));
    expect(find.byType(ImmortalChoice), findsOneWidget);
    expect(find.byType(Beginning), findsNothing);
    expect(find.text('Explore Dominion'), findsOneWidget);
    await scroll(tester, 'Hall of Fame');
    expect(find.text('The first franchise to win the Immortality Tournament will appear here.'), findsOneWidget);
    await tap(tester, find.text('Explore Conquest'));
    expect(find.byType(SeaChart), findsOneWidget);
    await scroll(tester, 'Create franchise');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ImmortalChoice), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Glory'), findsNothing);
    await show(tester, _api(_nobody), const GullyversePage());
    expect(find.byType(Beginning), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Legacy'), findsNothing);
  });

  for (final width in [360.0, 1280.0]) {
    testWidgets('a Glory club is created in three steps at $width px', (tester) async {
      Json? sent;
      final api = _api(_nobody, {
        'PUT /v1/gullyverse/franchise': (body) {
          sent = body;
          return _career(can: ['edit', 'enterSeason']);
        },
      });
      await show(tester, api, const GullyversePage(), width: width);
      await tap(tester, find.text('Create club'));
      expect(find.text('Create your Glory club'), findsOneWidget);
      expect(find.textContaining('is played with'), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Next')).onPressed, isNull);
      await tap(tester, find.text('Colours'));
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Create club')).onPressed, isNull);
      expect(find.textContaining('Still needed'), findsOneWidget);
      await tap(tester, find.text('Region'));
      await tap(tester, find.text('Mosswick'));
      await tap(tester, find.text('Next'));
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Lantern Lane XI ');
      await tester.enterText(fields.at(1), 'One more over');
      await tester.enterText(fields.at(2), 'Lantern Lane');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Next'));
      // The one on the island, over the grid.
      String emblem() => tester.widget<Shirt>(find.byType(Shirt).first).emblem!;
      final drawn = emblem();
      expect(emblems.keys, contains(drawn));
      await tap(tester, find.bySemanticsLabel(jerseys['rhinos']!.name));
      expect(emblem(), drawn);
      await tap(tester, find.text('Create club'));
      expect(sent, {
        'name': 'Lantern Lane XI',
        'region': 'mosswick',
        'slogan': 'One more over',
        'philosophy': 'The Fortress',
        'pitch': 'flat',
        'ground': 'Lantern Lane',
        'climate': 1,
        'jersey': 'rhinos',
        'backupJersey': 'outlaws',
        'emblem': drawn,
      });
      expect(find.text('Season 2'), findsOneWidget);
    });

    test('a new team gets an emblem nobody wears, while there is one', () {
      final all = emblems.keys.toSet();
      expect(someEmblem({...all}..remove('Banyan')), 'Banyan');
      expect(all, contains(someEmblem(all)));
    });
  }

  testWidgets('the squad goes into the next season as it is, and the season opens its cup', (tester) async {
    Json? sent;
    final api = _api(won, {
      'POST /v1/gullyverse/season': (body) {
        sent = body;
        return _career(tournaments: [_tournament(7, 'Division 3 Group 1', status: 'league')], glory: 7);
      },
    });
    await show(tester, api, const GullyversePage());
    await tester.tap(find.text('Join the season'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(sent, {'keep': <String>[], 'fill': false});
    expect(tester.widget<CupPage>(find.byType(CupPage)).link.id, 7);
  });

  testWidgets('Glory squad keeps a single wicketkeeper legible alongside larger roles', (tester) async {
    final career = _career(
      squad: [
        for (var i = 0; i < 6; i++) _signed('b$i', 'A batter $i'),
        {..._signed('k1', 'Aahan Hegde'), 'role': 'Keeper'},
        for (var i = 0; i < 3; i++) {..._signed('a$i', 'An all-rounder $i'), 'role': 'All-rounder'},
      ],
    );
    for (final width in [360.0, 800.0, 1280.0]) {
      await show(tester, _api(career), GlorySquadPage(Career(career)), width: width);
      final keepers = find.text('Wicketkeepers');
      await tester.scrollUntilVisible(keepers, 260);
      expect(keepers, findsOneWidget);
      await tester.scrollUntilVisible(find.text('Aahan Hegde'), 100);
      expect(find.text('Aahan Hegde'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a bid in the market is for the next price, and nobody bids more than they have', (tester) async {
    Json sale(String id, String name, int next, {bool leading = false}) => {
      'player': player(id, name: name),
      'price': next - 20,
      'next': next,
      'leading': leading,
      'closes': '2026-12-30T10:00:00Z',
    };
    Json? sent;
    final career = _career(
      can: ['edit', 'enterSeason'],
      finances: {
        'balance': 1000,
        'reserved': 400,
        'market': [sale('m1', 'Milo Thornbury', 520), sale('m2', 'Arlo Fenwick', 900), sale('m3', 'Tavish Merrow', 400, leading: true)],
      },
    );
    final api = _api(career, {
      'POST /v1/gullyverse/market/bid': (body) {
        sent = body;
        return career;
      },
    });
    await show(tester, api, const GullyversePage());
    bool on(String label) => tester.widget<FilledButton>(find.widgetWithText(FilledButton, label)).onPressed != null;
    await scroll(tester, 'Market');
    await tap(tester, find.text('Market'));
    await scroll(tester, 'Highest bidder');
    expect(on('Highest bidder'), isFalse);
    expect(on('Bid ₹9 Cr'), isFalse);
    await tap(tester, find.text('Bid ₹5.2 Cr'));
    expect(sent, {'player': 'm1', 'price': 520});
  });

  testWidgets('a campaign begins with the recruitment chosen, under a name of its own', (tester) async {
    Json? sent;
    final api = _api(won, {
      'POST /v1/gullyverse/campaigns': (body) {
        sent = body;
        return _career(
          tournaments: [_tournament(8, 'The Mosswick Crown', status: 'open', kind: 'region')..['region'] = 'mosswick'],
          immortal: 8,
        );
      },
    });
    await show(tester, api, const RegionPage(Contest.conquest, 'mosswick'));
    await tap(tester, find.text('Begin with draft'));
    final submit = find.widgetWithText(FilledButton, 'Begin with draft').last;
    // The name of the franchise is longer than a contest allows.
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tester.enterText(find.byType(TextField).first, 'Lantern Lane XI');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), 'Isolde Wren');
    await tester.pumpAndSettle();
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(sent!['region'], 'mosswick');
    expect(sent!['competition'], 'conquest');
    expect(sent!['recruitment'], 'draft');
    expect((sent!['identity'] as Json)['teamName'], 'Lantern Lane XI');
    expect(tester.widget<CupPage>(find.byType(CupPage)).link.id, 8);
  });

  testWidgets('a weekly championship takes a registration, and gives it back', (tester) async {
    var registered = false;
    Json contest() => {
      'defaultAt': '2027-01-10T14:00:00Z',
      'deadline': '2027-01-10T02:00:00Z',
      'auctionAt': '2027-01-10T14:00:00Z',
      'method': 'auction',
      'registered': registered,
      'open': true,
      'entries': registered ? 3 : 2,
      'identity': registered ? {'teamName': 'Lantern Lane XI', 'managerName': 'Isolde Wren', 'jersey': 'mantas', 'emblem': 'Tiger'} : null,
    };
    final sent = <Json>[];
    final api = _api(won, {
      'GET /v1/gullyverse/regions/mosswick/contest': (_) => contest(),
      'PUT /v1/gullyverse/regions/mosswick/contest/registration': (body) {
        sent.add(body!);
        registered = body['registered'];
        return contest();
      },
    });
    await show(tester, api, const RegionPage(Contest.dominion, 'mosswick'));
    await tap(tester, find.text('Register for contest'));
    await tester.enterText(find.byType(TextField).first, 'Lantern Lane XI');
    await tester.enterText(find.byType(TextField).at(1), 'Isolde Wren');
    await tester.pumpAndSettle();
    await tap(tester, find.widgetWithText(FilledButton, 'Register for contest').last);
    expect(sent.single['defaultAt'], '2027-01-10T14:00:00Z');
    expect((sent.single['identity'] as Json)['managerName'], 'Isolde Wren');
    expect(find.text('Lantern Lane XI'), findsOneWidget);
    expect(find.text('Auction player pool', skipOffstage: false), findsOneWidget);
    await tap(tester, find.text('Withdraw registration'));
    expect(sent.last['registered'], isFalse);
    expect(find.text('Auction player pool', skipOffstage: false), findsNothing);
    expect(find.text('Register for contest'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a scene moves once on arrival, and never for somebody who wants no movement', (tester) async {
    late Animation<double> at;
    Future<void> arrive(String name) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        Once(
          name,
          builder: (_, now) {
            at = now;
            return const SizedBox();
          },
        ),
      );
    }

    await arrive('first');
    expect(at.value, 0);
    await tester.pumpAndSettle();
    expect(at.value, 1);
    await arrive('first');
    expect(at.value, 1);
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await arrive('second');
    expect(at.value, 1);
  });

  testWidgets('the mountain says which division is yours', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, _api(won), const GullyversePage());
    expect(find.bySemanticsLabel('Division 3 of 4'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the sea chart names the crowns won and the region being played, and the list opens that campaign', (tester) async {
    final semantics = tester.ensureSemantics();
    final played = _career(
      tournaments: [
        _tournament(6, 'The Mosswick Crown', status: 'auction', kind: 'region')..['region'] = 'mosswick',
        _tournament(3, 'The Amberfell Crown', kind: 'region', champion: true),
      ],
      immortal: 6,
    );
    await show(tester, _api(played), const ImmortalPage(Contest.conquest));
    expect(find.bySemanticsLabel(RegExp('^Amberfell, crown won')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Mosswick, campaign on now')), findsOneWidget);
    await scroll(tester, 'Open contest');
    await tester.tap(find.text('Open contest'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<CupPage>(find.byType(CupPage)).link.id, 6);
    semantics.dispose();
  });

  testWidgets('the last tournament opens with all crowns, and says before what is missing', (tester) async {
    bool may() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Begin Immortality Tournament')).onPressed != null;
    await show(tester, _api(won), const RegionPage(Contest.conquest, null));
    expect(may(), isFalse);
    expect(find.text('Finish your tournament first.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await show(tester, _api(_career(can: ['enterImmortality'])), const RegionPage(Contest.conquest, null));
    expect(may(), isTrue);
  });

  testWidgets('somebody who waits for a season may stop, and the Champions League takes a registration', (tester) async {
    final api = _api(_career(since: '2026-12-20T10:00:00Z', can: ['leaveSeason']), {
      'DELETE /v1/gullyverse/season': (_) => _career(can: ['enterSeason', 'enterChampions']),
      'POST /v1/gullyverse/champions': (_) =>
          _career(can: ['leaveChampions'])
            ..['waiting'] = {'division': 0, 'since': null, 'champions': 1, 'championsSince': '2026-12-20T10:00:00Z'},
    });
    await show(tester, api, const GullyversePage());
    expect(find.text('Finding opponents'), findsOneWidget);
    await tap(tester, find.text('Leave the queue'));
    expect(find.text('Season 2'), findsOneWidget);
    await tap(tester, find.text('Register for Champions League'));
    expect(find.text('Withdraw registration'), findsOneWidget);
  });

  testWidgets('the map of the home page leads to a region, both modes and the cups', (tester) async {
    final api = _api(won, {
      'GET /v1/cups?limit=50': (_) => {'cups': <Json>[], 'more': false},
      'GET /v1/matches': (_) => {'matches': <Json>[]},
      'GET /v1/me/fixtures': (_) => {'fixtures': <Json>[], 'cups': <Json>[]},
      'GET /v1/me/results': (_) => {'results': <Json>[], 'more': false},
    });
    Future<void> open(String what) async {
      await tester.pumpWidget(const SizedBox());
      await show(tester, api, const Frame());
      final words = find.descendant(of: find.byType(FrontPage), matching: find.text(what));
      // In the middle, between the buttons above and the bar below.
      await Scrollable.ensureVisible(tester.element(words), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(words);
    }

    await open('Glory');
    await tester.pumpAndSettle();
    expect(DefaultTabController.of(tester.element(find.byType(TabBarView))).index, 0);
    await open('Immortal');
    await tester.pumpAndSettle();
    expect(find.byType(TabBarView), findsNothing);
    expect(find.byType(ImmortalChoice), findsOneWidget);
    // From the menu, over the page of Immortal, your franchise leads to Glory.
    await tester.tap(find.byTooltip('Open the menu').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(Menu), matching: find.text('The Extraordinarily Long Wanderers')));
    await tester.pumpAndSettle();
    expect(DefaultTabController.of(tester.element(find.byType(TabBarView))).index, 0);
    await open('Friendly');
    await tester.pumpAndSettle();
    expect(find.byType(FriendlyPage), findsOneWidget);
    await open('Mosswick');
    await tester.pumpAndSettle();
    expect(find.byType(TabBarView), findsNothing);
    expect(find.byType(ImmortalChoice), findsOneWidget);
  });

  for (final text in [1.0, 2.0]) {
    testWidgets('without a franchise the map asks for one, says why, and goes on from there, text x$text', (tester) async {
      for (final what in ['Glory']) {
        var career = _nobody;
        final api = _api(_nobody, {
          'GET /v1/cups?limit=50': (_) => {'cups': <Json>[], 'more': false},
          'GET /v1/matches': (_) => {'matches': <Json>[]},
          'GET /v1/me/fixtures': (_) => {'fixtures': <Json>[], 'cups': <Json>[]},
          'GET /v1/me/results': (_) => {'results': <Json>[], 'more': false},
          'PUT /v1/gullyverse/franchise': (_) => career = _career(can: ['edit', 'enterSeason', 'enterCampaign']),
        })..answers['GET /v1/gullyverse'] = (_) => career;
        await show(tester, api, const Frame(), text: text);
        expect(find.text('Your first match'), findsOneWidget);
        expect(find.text('Eight crowns to win'), findsOneWidget);
        final words = find.descendant(of: find.byType(FrontPage), matching: find.text(what));
        Future<void> go() async {
          await Scrollable.ensureVisible(tester.element(words), alignment: 0.5);
          await tester.pumpAndSettle();
          await tester.tap(words);
          await tester.pumpAndSettle();
          expect(find.text('Create your franchise'), findsOneWidget);
          expect(find.text('$what is played with a franchise of your own.'), findsOneWidget);
        }

        await go();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(FranchisePage), findsNothing);
        // The words of Glory stand beside the mountain, on the sky that takes the tap for them.
        expect(find.byType(FrontPage).hitTestable(), findsOneWidget);

        await go();
        Finder on(Finder what) => find.descendant(of: find.byType(FranchisePage), matching: what);
        await tester.scrollUntilVisible(on(find.text('Mosswick')), 100, scrollable: on(find.byType(Scrollable)).last);
        await tap(tester, on(find.text('Mosswick')));
        await tap(tester, find.text('Next'));
        for (final (name, word) in [('Name', 'Lantern Lane XI'), ('Slogan', 'One more over'), ('Home ground', 'Lantern Lane')]) {
          final field = find.descendant(of: find.widgetWithText(Named, name), matching: find.byType(TextField));
          await tester.scrollUntilVisible(
            field,
            100,
            scrollable: find.descendant(of: find.byKey(const PageStorageKey('club')), matching: find.byType(Scrollable)).first,
          );
          await tester.enterText(field, word);
          await tester.pumpAndSettle();
        }
        await tester.pumpAndSettle();
        await tap(tester, find.text('Next'));
        await tester.tap(find.widgetWithText(FilledButton, 'Create franchise'));
        await tester.pump();
        await tester.pump();
        // Not for a moment the page that begins a franchise.
        expect(find.byType(Beginning), findsNothing);
        await tester.pumpAndSettle();
        expect(find.byType(FranchisePage), findsNothing);
        expect(DefaultTabController.of(tester.element(find.byType(TabBarView))).index, 0);
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('the chronicle goes on with older events', (tester) async {
    await show(tester, _api(won), const GullyversePage());
    await tap(tester, find.widgetWithText(Tab, 'Legacy'));
    await scroll(tester, 'Chronicle');
    await tap(tester, find.text('Chronicle'));
    await scroll(tester, 'Show older');
    await tap(tester, find.text('Show older'));
    expect(find.text('Event number 7.'), findsOneWidget);
    expect(find.text('Show older'), findsNothing);
  });

  testWidgets('the chronicle tells a match, and the end of a tournament, in one stop each', (tester) async {
    Json event(int id, String kind, String detail, {int? fixture, int? cup = 2}) => {
      'id': id,
      'cup': cup,
      'fixture': fixture,
      'kind': kind,
      'detail': detail,
      'at': '2026-12-08T10:00:00Z',
    };
    final api = _api(won, {
      'GET /v1/gullyverse/chronicle': (_) => {
        'events': [
          event(9, 'cupCompleted', 'Division 4 Group 1: 6 wins in 7 matches · Champion.'),
          event(8, 'divisionWon', 'Won Division 4, Group 1.'),
          event(7, 'training', 'Milo Thornbury completed a training session.', fixture: 31),
          event(6, 'training', 'Arlo Fenwick completed a training session.', fixture: 31),
          event(5, 'matchPlayed', 'Lions · Lions won by 2 wickets', fixture: 31),
          event(4, 'matchPlayed', 'Tigers · Wanderers won by 9 runs', fixture: 30),
        ],
        'matches': [
          {
            'id': 31,
            'cup': {'id': 2, 'name': 'Division 4 Group 1'},
            'stage': 'league',
            'round': 7,
            'startsAt': null,
            'team': {'name': 'Wanderers', 'jersey': 'mantas', 'emblem': 'Tiger'},
            'against': 'Lions',
            'rival': {'jersey': 'stags', 'emblem': 'Lion'},
            'home': true,
            'match': 12,
            'result': {
              'text': 'Lions won by 2 wickets',
              'outcome': 'lost',
              'scorecard': true,
              'score': {
                'you': {'runs': 184, 'wickets': 10, 'balls': 111, 'allOut': true},
                'them': {'runs': 185, 'wickets': 8, 'balls': 120, 'allOut': false},
              },
            },
          },
        ],
        'more': false,
      },
    });
    int? opened;
    await show(
      tester,
      api,
      ChroniclePage(verse: (world: World(_world), career: Career(won), act: (_, _, [_]) async => Career(won), open: (cup) => opened = cup)),
    );
    expect(find.text('185/8'), findsOneWidget);
    expect(find.text('At home against Lions'), findsOneWidget);
    expect(find.text('Milo Thornbury and Arlo Fenwick trained'), findsOneWidget);
    // An older server does not send the match itself.
    expect(find.text('Tigers: Wanderers won by 9 runs'), findsOneWidget);
    expect(find.text('Division 4 Group 1: 6 wins in 7 matches, champion.'), findsOneWidget);
    await tap(tester, find.text('Won Division 4, Group 1'));
    expect(opened, 2);
  });

  testWidgets('one skill is trained, with what the server says it brings', (tester) async {
    Json? saved;
    Json load(String name, double progress, double costs) => {
      'load': name,
      'points': 1,
      'progress': progress,
      'costs': costs,
      'fitness': 80,
    };
    await show(
      tester,
      FakeApi(),
      TeamSheetPage(
        rival: 'Rivals',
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
        bySkill: true,
        states: [
          Fitness({
            'player': 'p3',
            'fitness': 81.5,
            'band': {'name': 'Rested'},
            'form': 'Average form',
            'injury': null,
            'batting': 80,
            'bowling': 20,
            'training': [
              {
                'skill': 'timing',
                'points': 1,
                'progress': 0.2,
                'loads': [load('light', 0.3, 0.5), load('standard', 0.45, 1.5), load('intensive', 0.6, 4)],
              },
            ],
          }),
        ],
        save: (_, sheet) async {
          saved = sheet;
          return false;
        },
      ),
    );
    await tap(tester, find.textContaining('Arlo Fenwick'));
    await tap(tester, find.text('No training'));
    expect(find.text('+1 and 20% of the next point'), findsOneWidget);
    await tap(tester, find.text('Timing').last);
    expect(find.text('Brings it to +1 and 45% of the next point\nCosts 1.5 fitness'), findsOneWidget);
    await tap(tester, find.text('Intensive'));
    await tester.tapAt(const Offset(180, 20));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Save team'));
    expect(saved!['training'], [
      {'player': 'p3', 'load': 'intensive', 'skill': 'timing'},
    ]);
  });

  testWidgets('a cup shows its tournament, its own players and what each place leads to', (tester) async {
    final message = cupMessage(
      status: 'league',
      teams: [
        team(1, 'Bremen Badgers', manager: 'me', squad: [bought('g7', 550)]),
        team(2, 'Rivals'),
      ],
    );
    (message['state'] as Json).addAll({
      'competition': 'glory',
      'ownPlayers': true,
      'skillTraining': true,
      'fixtures': <Json>[],
      'rounds': <Json>[],
      'table': [
        for (final t in [1, 2])
          {'team': t, 'played': 0, 'won': 0, 'lost': 0, 'noResult': 0, 'points': 0, 'netRunRate': 0, 'form': <String>[], 'place': ''},
      ],
    });
    (message['state']['teams'][1] as Json)['character'] = {
      'manager': 'Corvin Ashdale',
      'philosophy': 'The Fortress',
      'personality': 'Bold',
      'legend': true,
    };
    final api = FakeApi({
      'GET /v1/cups/1/players': (_) => {
        'players': [player('g7', name: 'Invented Player')],
        'sets': ['Marquee 1'],
      },
      'GET /v1/gullyverse/cups/1': (_) => {
        'name': 'Division 3 Group 1',
        'mode': 'glory',
        'kind': 'division',
        'division': 3,
        'divisionName': 'The Contenders',
        'cycle': 2,
        'places': ['up', 'down'],
      },
    });
    final s = session(api);
    tester.view
      ..physicalSize = const Size(720, 1280)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      SessionScope(
        session: s,
        child: MaterialApp(theme: theme, home: const CupPage(CupLink(1))),
      ),
    );
    await tester.pump();
    ((s.link as DeadLink).watcher as Room).receive(message);
    await tester.pumpAndSettle();
    expect(find.textContaining('Division 3, The Contenders'), findsOneWidget);
    expect(s.players['g7']!.name, 'Invented Player');
    expect(s.pool.any((p) => p.id == 'g7'), isFalse);
    await tester.tap(find.text('Table').last);
    await tester.pumpAndSettle();
    expect(find.text('Go up'), findsOneWidget);
    expect(find.text('Go down'), findsOneWidget);
    await tester.tap(find.text('Rivals'));
    await tester.pumpAndSettle();
    expect(find.text('Corvin Ashdale, The Fortress, Bold'), findsOneWidget);
    expect(find.widgetWithText(Tag, 'Legendary franchise'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    final manager = session(api);
    await tester.pumpWidget(
      SessionScope(
        session: manager,
        child: MaterialApp(theme: theme, home: const CupPage(CupLink(1), ownSquad: true)),
      ),
    );
    await tester.pump();
    ((manager.link as DeadLink).watcher as Room).receive(message);
    await tester.pumpAndSettle();
    expect(find.text('Bremen Badgers'), findsOneWidget);
    expect(tester.widget<SquadDetails>(find.byType(SquadDetails)).team.id, 1);
    expect(find.text('Rivals'), findsNothing);
  });
}
