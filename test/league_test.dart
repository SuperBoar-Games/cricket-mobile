/// The pages after the auction in their states, on the smallest phone and with very large text, and what they send.
library;

import 'dart:async';
import 'dart:convert';

import 'package:cricket/account.dart';
import 'package:cricket/api.dart';
import 'package:cricket/chat.dart';
import 'package:cricket/cup.dart';
import 'package:cricket/fixture.dart';
import 'package:cricket/ground.dart';
import 'package:cricket/fixtures.dart' show MatchRow;
import 'package:cricket/inbox.dart';
import 'package:cricket/main.dart';
import 'package:cricket/match.dart';
import 'package:cricket/models.dart';
import 'package:cricket/organise.dart';
import 'package:cricket/sign_off.dart';
import 'package:cricket/room.dart';
import 'package:cricket/scene.dart' show OnSand;
import 'package:cricket/session.dart';
import 'package:cricket/settings.dart';
import 'package:cricket/team_sheet.dart';
import 'package:cricket/theme.dart';
import 'package:cricket/trades.dart';
import 'package:cricket/watch.dart';
import 'package:cricket/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures.dart';

Json _may(List<String> can, [Map<String, String> why = const {}]) => {
  for (final a in can) a: {'allowed': true},
  for (final MapEntry(:key, :value) in why.entries) key: {'allowed': false, 'reason': value},
};

final _teams = [
  team(1, 'Bremen Badgers', manager: 'me', squad: [for (final id in pool.keys) bought(id, 550)]),
  team(2, 'The Extraordinarily Long Wanderers', manager: 'rival', squad: [bought('r1', 200), bought('r2', 1250)]),
  team(3, 'Hampi Chariots'),
];

Json _fixture(int id, {int home = 1, int away = 2, String stage = 'league', DateTime? at, Json? proposal, Json? result, int? strip}) => {
  'id': id, 'stage': stage, 'round': id, 'slot': 'night', 'home': home, 'away': away, 'host': home, //
  'ground': 'M. Chinnaswamy Stadium', 'pitch': 'flat', 'strip': strip, 'startsAt': at?.toUtc().toIso8601String(), //
  'proposal': proposal, 'startedAt': null, 'result': result,
};

final _won = {
  'winner': 2, 'text': 'The Extraordinarily Long Wanderers won by 23 runs', 'abandoned': false, 'awarded': false, //
  'runs': [140, 163], 'wickets': [10, 7], 'balls': [113, 120], 'allOut': [true, false], //
};

Json _message(String status, {Json? me, List<Json>? fixtures, List<Json> trades = const [], int? champion, Json more = const {}}) {
  final m = cupMessage(status: status, me: me ?? you(auction: false), teams: _teams);
  (m['state'] as Json).addAll({
    'impactPlayer': true, 'powerSurge': true, 'champion': champion, 'trades': trades, //
    'tradingEndsAt': '2026-12-24T19:00:00.000Z',
    'rounds': [
      {'round': 1, 'stage': 'league', 'startsAt': null, 'open': true},
      {'round': 2, 'stage': 'final', 'startsAt': null, 'open': true},
    ],
    'fixtures':
        fixtures ??
        [
          _fixture(1, result: _won, at: DateTime(2026, 12, 20, 19, 30)),
          _fixture(2, at: DateTime(2027, 1, 2, 19, 30), proposal: {'team': 2, 'at': '2027-01-03T19:30:00.000Z'}),
          _fixture(3, home: 2, away: 3),
          _fixture(4, home: 1, away: 3, stage: 'final'),
        ],
    'table': [
      for (final (i, t) in _teams.indexed)
        {
          'team': t['id'], 'played': 5, 'won': 4 - i, 'lost': 1 + i, 'tied': 0, 'noResult': i, 'points': 8 - 2 * i, //
          'netRunRate': 1.234 - i, 'form': ['W', 'L', 'T', 'N', 'W'], 'streak': 1, 'behind': 0, 'place': i == 0 ? 'in' : '', //
        },
    ],
    ...more,
  });
  return m;
}

final Json _offer = {
  'id': 9, 'from': 2, 'to': 1, 'status': 'open', 'version': 2, 'at': '2026-12-24T12:00:00.000Z', //
  'terms': [
    {
      'by': 1,
      'from': ['r1'],
      'to': ['p1', 'p2'],
      'message': '',
    },
    {
      'by': 2,
      'from': ['r2'],
      'to': ['p1'],
      'message': 'Fair swap?',
    },
  ],
  'actions': _may(['counter', 'reject'], {'accept': 'Bremen Badgers: A squad has 16 to 22 players.'}),
};

final Json _ground = {
  'team': 1, 'name': 'Bremen Badgers', 'climate': 3, //
  'shape': {'edge': List.filled(40, 68.5), 'altitude': 920, 'outfield': 0.1}, //
  'strips': [
    for (var i = 1; i <= 5; i++)
      {
        'id': i, 'type': 'dry', 'soil': 'red', 'soilFixed': i == 2, 'condition': 80, 'rest': 0, 'used': 1, 'reserved': i == 3, //
        'usable': i != 3, 'warning': i == 4, 'attributes': [8.6, 2.8, 2.8, 7.9, 9.3, 8.7], //
      },
  ],
  'attributeNames': <String>[], 'curatorChooses': false, //
  'record': {
    'matches': 3,
    'won': 1,
    'lost': 2,
    'tied': 0,
    'firstInnings': 171,
    'battingFirst': 2,
    'chasing': 1,
    'paceWickets': 20,
    'spinWickets': 9, //
  },
};

final Json _tactics = {
  'bat': [3, 2, 4],
  'bowl': [1, 2, 255],
  'fields': [
    for (var i = 0; i < 3; i++)
      {
        for (final kind in ['pace', 'spin'])
          kind: ['slip1', 'point', 'cover', 'midOff', 'midOn', 'midwicket', 'squareLeg', 'deepCover', 'deepSquare'],
      },
  ],
};

Json _preparation({Json? draft, List<String> can = const ['saveTeam', 'chooseStrip', 'acceptMove', 'declineMove'], Json? proposal}) => {
  'fixture': _fixture(2, at: DateTime(2027, 1, 2, 19, 30), proposal: proposal),
  'ground': _ground,
  'forecast': {
    'temperature': 28.4, 'humidity': 0.7, 'cloud': 0.39, 'windSpeed': 3.2, 'windTowards': 350, 'raining': false, //
    'earlierRain': 0, 'dewChance': 0.55, 'rainChance': 0.09, //
  },
  'report': null,
  'teams': [
    for (final id in [1, 2])
      {
        'team': id,
        'morale': {'rating': 70, 'text': 'Stable'},
        'lifts': ['Home crowd', 'Knockout experience'],
        'players': [
          for (final p in id == 1 ? pool.keys : ['r1', 'r2'])
            {
              'player': p,
              'fitness': 81.5,
              'band': {'name': 'Slightly fatigued', 'costs': 1},
              'form': 'Average form',
              'injury': p == 'p2' ? {'text': 'Hamstring strain, 2 matches'} : null,
              'batting': 80,
              'bowling': 20,
            },
        ],
      },
  ],
  'you': {
    'team': 1,
    'players': [...pool.keys],
    'draft': draft,
    'saved': null,
    'previous': null,
    'swaps': [
      {'out': 'p1', 'in': 'p2', 'text': 'Injured.'},
    ],
    'actions': _may(can),
  },
};

final Json _sheet = {
  'xi': ['p1', 'p2', 'p3'],
  'leaders': {'captain': 'p1', 'vice': '', 'keeper': 'p2'},
  'bowlers': ['p1'],
  'impact': <String>[],
  'substitute': 'p4',
  'tactics': _tactics,
};

const _fixturePath = 'GET /v1/cups/1/fixtures/2';

void main() {
  setUpAll(() async {
    for (final font in ['InstrumentSans', 'RobotoCondensed']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
    pool.addAll({'r1': Player(player('r1', name: 'Tarin Velakoor', role: 'Batter')), 'r2': Player(player('r2', name: 'Idris Qamar'))});
    (_teams[0]['squad'] as List).removeWhere((p) => (p['player'] as String).startsWith('r'));
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<void> show(WidgetTester tester, Session s, Widget page, double text) async {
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
    await tester.pumpAndSettle();
  }

  /// Down to the end, building everything on the way: an overflow anywhere fails the test.
  Future<void> down(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      final lists = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable();
      if (lists.evaluate().isEmpty) return;
      await tester.fling(lists.last, const Offset(0, -500), 1500, warnIfMissed: false);
      await tester.pumpAndSettle();
    }
  }

  Room room(Session s, Json message) => Room(s.api, DeadLink(), 1, me: 1)..receive(message);

  group('the cup, tab by tab', () {
    final states = {
      'trading': _message(
        'trading',
        me: you(can: ['finishTrading', 'offerTrade', 'chat'], auction: false)..['trades'] = [_offer],
        trades: [
          {
            'id': 1, 'from': 2, 'to': 1, 'at': '2026-12-24T12:00:00.000Z', //
            'gave': ['r1'], 'got': ['p1', 'p2'], //
          },
        ],
      ),
      'signing': _message('signing', me: you(can: ['signOff', 'chat'], auction: false)),
      'league': _message('league', me: you(can: ['times', 'chat', 'soil'], auction: false)),
      'finished': _message('finished', champion: 2),
    };
    for (final MapEntry(key: name, value: message) in states.entries) {
      for (final text in [1.0, 2.0]) {
        testWidgets('$name, text x$text', (tester) async {
          final s = session(FakeApi({_fixturePath: (_) => _preparation()}));
          await tester.pumpWidget(const SizedBox());
          tester.view
            ..physicalSize = const Size(720, 1280)
            ..devicePixelRatio = 2;
          tester.platformDispatcher.textScaleFactorTestValue = text;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearAllTestValues);
          await tester.pumpWidget(
            SessionScope(
              session: s,
              child: MaterialApp(theme: theme, home: const CupPage(CupLink(1))),
            ),
          );
          ((s.link as DeadLink).watcher as Room).receive(jsonDecode(jsonEncode(message)));
          await tester.pumpAndSettle();
          for (final tab in ['Home', 'Trading', 'Matches', 'Table', 'Teams']) {
            final there = find.descendant(of: find.byType(Row), matching: find.text(tab)).hitTestable();
            if (there.evaluate().isEmpty) continue;
            await tester.tap(there.last);
            await tester.pumpAndSettle();
            await down(tester);
          }
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  });

  group('pages of their own', () {
    final answers = <String, dynamic Function(Json?)>{
      _fixturePath: (_) => _preparation(draft: _sheet, proposal: {'team': 2, 'at': '2027-01-03T19:30:00.000Z'}),
      'GET /v1/cups/1/teams/1/ground': (_) => _ground,
      'GET /v1/climates': (_) => {
        'climates': [
          {
            'id': 3, 'label': 'Hot and very humid', 'note': 'Moisture evaporates slowly.', 'afternoon': 33.1, 'evening': 28, //
            'humidity': 0.8, 'wetDays': 0.2, 'dewyEvenings': 0.6, 'cloud': 0.4, //
          },
        ],
      },
      'GET /v1/me': (_) => {
        'user': {'id': 1, 'name': 'me'},
      },
      'GET /v1/push': (_) => {
        'groups': [
          {
            'label': 'Auctions',
            'kinds': [
              {'kind': 'outbid', 'label': 'Outbid while you are away', 'push': true},
              {'kind': 'auctionSoon', 'label': 'An auction is about to start', 'push': false},
            ],
          },
        ],
      },
      'GET /v1/inbox': (_) => {
        'messages': [
          {
            'id': 7, 'title': 'The league has started', 'body': 'Granite Cup 1: check your first match.', 'data': {'cup': 1}, //
            'createdAt': '2026-12-24T12:00:00.000Z', 'read': false, //
          },
        ],
        'more': true,
        'unread': 1,
      },
      'PUT /v1/inbox/read': (_) => null,
    };
    final manage = you(can: ['coOrganiser', 'cancel', 'resetWatchLink', 'planAuction', 'times', 'soil', 'resetCode'], auction: false)
      ..addAll({
        'code': 'K7PQ2M',
        'watchCode': 'a8e851bc1f6e',
        'teams': {
          '2': {
            'handoverCode': null,
            'actions': _may(['handOver', 'removeManager', 'removeTeam']),
          },
        },
      });
    final pages = <String, Widget Function(Room)>{
      'match': (r) => FixturePage(r, 2),
      'ground': (r) => GroundPage(r, 1),
      'organise': OrganisePage.new,
      'offer': OfferPage.new,
      'counteroffer': (r) => OfferPage(r, offer: Offer(_offer)),
      'account': (_) => const AccountPage(),
      'settings': (_) => const SettingsPage(),
      'inbox': (_) => const InboxPage(),
    };
    for (final MapEntry(key: name, value: page) in pages.entries) {
      for (final text in [1.0, 2.0]) {
        testWidgets('$name, text x$text', (tester) async {
          final s = session(FakeApi(answers)), r = room(s, _message('league', me: manage));
          await show(tester, s, page(r), text);
          expect(find.text('Try again'), findsNothing);
          await down(tester);
          await tester.pumpWidget(const SizedBox());
          r.dispose();
        });
      }
    }

    testWidgets('cancelling a cup asks first, and the other answer keeps it', (tester) async {
      const path = 'POST /v1/cups/1/cancel';
      final api = FakeApi({
        path: (_) => {'version': 1},
      });
      Iterable<Object> sent() => api.asked.where((a) => a.$1 == path);
      final s = session(api), r = room(s, _message('league', me: manage));
      await show(tester, s, OrganisePage(r), 1);
      final dialog = find.byType(AlertDialog);
      for (final answer in ['Keep the cup', 'Cancel the cup']) {
        await down(tester);
        await tester.tap(find.text('Cancel the cup'));
        await tester.pumpAndSettle();
        expect(find.descendant(of: dialog, matching: find.text('Cancel')), findsNothing);
        expect(sent(), isEmpty);
        await tester.tap(find.descendant(of: dialog, matching: find.text(answer)));
        await tester.pumpAndSettle();
        expect(dialog, findsNothing);
      }
      expect(sent(), hasLength(1));
      await tester.pumpWidget(const SizedBox());
      r.dispose();
    });

    testWidgets('people are chosen from the list, and typed where the server gives none', (tester) async {
      final invited = <String>[];
      final api = FakeApi({
        'GET /v1/cups/1/people': (_) => {
          'people': [
            {'name': 'milo', 'mayInvite': !invited.contains('milo')},
            {'name': 'tarin', 'mayInvite': false},
          ],
        },
      });
      for (final given in [true, false]) {
        final s = session(given ? api : FakeApi()), r = room(s, _message('league', me: manage));
        await show(
          tester,
          s,
          Scaffold(body: PersonField(r, 'Invite', (name) async => invited.add(name), guests: true, key: ValueKey(given))),
          1,
        );
        await tester.pumpAndSettle();
        if (given) {
          await tester.tap(find.text('Choose a person'));
          await tester.pumpAndSettle();
          expect(find.text('tarin'), findsNothing);
          await tester.tap(find.text('milo').last);
        } else {
          await tester.enterText(find.byType(TextField), 'arlo ');
        }
        await tester.pumpAndSettle();
        await tester.tap(find.text('Invite'));
        await tester.pumpAndSettle();
        if (given) expect(find.text('There is nobody to choose now.'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        r.dispose();
      }
      expect(invited, ['milo', 'arlo']);
    });

    for (final text in [1.0, 2.0]) {
      testWidgets('what you give stands over what you get, with the prices of the squads they leave, text x$text', (tester) async {
        final s = session(FakeApi());
        final r = room(s, _message('trading', me: you(can: ['offerTrade'], auction: false)..['trades'] = [_offer]));
        await show(tester, s, OnSand(child: Scaffold(body: TradesPage(r))), text);
        await tester.scrollUntilVisible(find.text('You get'), 50, scrollable: find.byType(Scrollable).last);
        final give = tester.getTopLeft(find.text('You give')), get = tester.getTopLeft(find.text('You get'));
        expect(give.dx == get.dx && give.dy < get.dy, isTrue);
        // Your own squad has the same player for 5.5 crore.
        await tester.scrollUntilVisible(find.text('₹12.5 Cr'), 50, scrollable: find.byType(Scrollable).last);
        expect(tester.getTopLeft(find.text('₹12.5 Cr')).dy, greaterThan(tester.getTopLeft(find.text('You get')).dy));
        await tester.scrollUntilVisible(find.text('Counteroffer'), 50, scrollable: find.byType(Scrollable).last);
        expect(find.text('Reject'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        r.dispose();
      });
    }

    testWidgets('sending a message leaves the next draft intact', (tester) async {
      final sent = Completer<void>();
      final api = FakeApi({'POST /v1/cups/1/chat': (_) => sent.future});
      final s = session(api), r = room(s, _message('league', me: you(can: ['chat'], auction: false)));
      r.receive({'type': 'chatHistory', 'messages': <Json>[], 'more': false, 'removed': <int>[], 'lastRead': 0});
      await show(tester, s, OnSand(child: Scaffold(body: ChatPage(r))), 1);
      final field = find.byType(TextField), send = find.byTooltip('Send');
      await tester.enterText(field, '  First  ');
      await tester.tap(send);
      await tester.pump();
      expect(api.asked.last.$2!['body'], 'First');
      await tester.enterText(field, 'Second');
      sent.complete();
      await tester.pumpAndSettle();
      expect(r.chat.draft, 'Second');
      expect(find.text('Second'), findsOneWidget);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(api.asked.last.$2!['body'], 'Second');
      expect(r.chat.draft, isEmpty);
      await tester.pumpWidget(const SizedBox());
      r.dispose();
    });

    testWidgets('in the chat several by one person are one row, and the organiser can remove each', (tester) async {
      final s = session(FakeApi());
      final r = room(s, _message('league', me: you(can: ['chat'], auction: false)..['organiser'] = true));
      r.receive({
        'type': 'chatHistory',
        'messages': [
          for (final (i, text) in ['One', 'Two', 'Gone'].indexed)
            {
              'id': i + 1, 'from': {'id': 7, 'name': 'nila'}, 'body': text, 'sentAt': '2026-12-24T12:00:00.000Z', 'removed': i == 2, //
            },
        ],
        'more': false,
        'removed': <int>[],
        'lastRead': 3,
      });
      await show(tester, s, OnSand(child: Scaffold(body: ChatPage(r))), 1);
      expect(find.textContaining('nila'), findsOneWidget);
      expect(find.text('Message removed'), findsOneWidget);
      await tester.longPress(find.text('Two'));
      await tester.pumpAndSettle();
      expect(find.text('Remove this message?'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      r.dispose();
    });

    testWidgets('a sign-off tells who signed and when', (tester) async {
      final message = _message('signing');
      final Json first = (message['state']['teams'] as List).first;
      first.addAll({'signed': true, 'slogan': 'All in', 'signedAt': '2026-12-20T12:00:00.000Z'});
      final s = session(FakeApi()), r = room(s, message);
      await show(
        tester,
        s,
        Scaffold(
          body: SingleChildScrollView(child: Slogans(r, title: 'Teams')),
        ),
        1,
      );
      expect(find.textContaining(RegExp(r'^All in\nSigned by .+, .*20')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      r.dispose();
    });

    for (final text in [1.0, 2.0]) {
      testWidgets('watch link, text x$text', (tester) async {
        var runs = 81;
        final s = session(
          FakeApi({
            'GET /v1/watch/players?cup=1&code=abc': (_) => {'players': <Object>[]},
            'GET /v1/watch/links/abc': (_) => {'cup': 1, 'name': 'Granite Cup 1', 'status': 'league', 'matches': <Object>[]},
            'GET /v1/watch/matches/12?code=abc': (_) => {
              'status': 'playing',
              'play': {
                'cards': [
                  {'batting': 1, 'runs': runs, 'wickets': 3, 'balls': 58},
                ],
              },
            },
          }),
        );
        final link = DeadLink();
        await tester.pumpWidget(
          SessionScope(
            session: s,
            child: MaterialApp(
              theme: theme,
              home: WatchPage('abc', link: link),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        final message = _message(
          'league',
          me: you(auction: false)..['team'] = null,
          fixtures: [
            {..._fixture(1, result: _won, at: DateTime(2026, 12, 20, 19, 30)), 'match': 11},
            {..._fixture(2), 'match': 12, 'startedAt': '2026-12-24T19:30:00.000Z'},
            _fixture(3, home: 2, away: 3),
          ],
        );
        (link.watcher as Room).receive(message);
        await show(tester, s, WatchPage('abc', link: link), text);
        final watch = find.text('Watch the match', skipOffstage: false);
        expect(watch, findsOneWidget);
        for (final said in ['To bat', '81/3', '9.4 overs']) {
          expect(find.text(said, skipOffstage: false), findsOneWidget, reason: said);
        }
        final before = tester.getRect(watch);
        runs = 85;
        await tester.pump(const Duration(seconds: 11));
        await tester.pumpAndSettle();
        expect(find.text('85/3', skipOffstage: false), findsOneWidget);
        expect(tester.getRect(watch), before, reason: 'a new score moves nothing');
        await down(tester);
        // The one that has not begun cannot be watched.
        expect(find.byType(MatchRow, skipOffstage: false), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('a watch link to one match opens it, with its cup below', (tester) async {
      final s = session(
        FakeApi({
          'GET /v1/watch/players?cup=1&code=abc': (_) => {'players': <Object>[]},
          'GET /v1/watch/links/abc': (_) => {'cup': 1, 'name': 'Granite Cup 1', 'status': 'league', 'matches': <Object>[]},
        }),
      );
      await tester.pumpWidget(
        SessionScope(
          session: s,
          child: MaterialApp(
            theme: theme,
            home: WatchPage('abc', match: 12, link: DeadLink()),
          ),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      final page = tester.widget<MatchPage>(find.byType(MatchPage));
      expect((page.match, page.code, page.cup), (12, 'abc', 1));
      await tester.binding.handlePopRoute();
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.byType(MatchPage), findsNothing);
      expect(find.text('Granite Cup 1'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a watch link shows the latest result and the table while nothing is played', (tester) async {
      final s = session(
        FakeApi({
          'GET /v1/watch/players?cup=1&code=abc': (_) => {'players': <Object>[]},
          'GET /v1/watch/links/abc': (_) => {'cup': 1, 'name': 'Granite Cup 1', 'status': 'league', 'matches': <Object>[]},
        }),
      );
      final link = DeadLink();
      await tester.pumpWidget(
        SessionScope(
          session: s,
          child: MaterialApp(
            theme: theme,
            home: WatchPage('abc', link: link),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      Json message(List<Json> fixtures) => _message('league', me: you(auction: false)..['team'] = null, fixtures: fixtures);
      (link.watcher as Room).receive(message([_fixture(1)]));
      await tester.pumpAndSettle();
      expect(find.text('No match has started yet'), findsOneWidget);
      (link.watcher as Room).receive(
        message([
          {..._fixture(1, result: _won, at: DateTime(2026, 12, 20, 19, 30)), 'match': 11},
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.text('Won by 23 runs', skipOffstage: false), findsOneWidget);
      expect(find.text('163/7', skipOffstage: false), findsOneWidget);
      expect(find.text('See the match', skipOffstage: false), findsOneWidget);
      await down(tester);
      expect(find.text('Table'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('only what may come another time offers another try', (tester) async {
      Future<void> says(String title, {required bool again}) async {
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        expect(find.text('Try again'), again ? findsOneWidget : findsNothing);
      }

      final s = session(FakeApi({}));
      await tester.pumpWidget(
        SessionScope(
          session: s,
          child: MaterialApp(theme: theme, home: const CupPage(CupLink(1))),
        ),
      );
      expect(find.text('Gully Cup'), findsOneWidget);
      void refuse(String code) => ((s.link as DeadLink).watcher as Room).receive({
        'type': 'error',
        'error': {'code': code, 'message': 'No.'},
      });
      refuse('no_cup');
      await says('This page cannot be shown', again: false);
      refuse('internal');
      await says('This did not load', again: true);
      for (final (error, title, again) in [
        (const Refused(404, 'link_used', 'This link has been used.'), 'This page cannot be shown', false),
        (const Refused(500, 'internal', 'Something went wrong.'), 'This did not load', true),
        (const NoAnswer(), 'This did not load', true),
      ]) {
        final api = FakeApi({'GET /v1/cups/1/takeover?code=abc': (_) => throw error, 'GET /v1/watch/links/abc': (_) => throw error});
        for (final page in const [TakeOverPage(1, 'abc'), WatchPage('abc')]) {
          await tester.pumpWidget(const SizedBox());
          await show(tester, session(api), page, 1);
          await says(title, again: again);
        }
      }
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a match says when it is played without anybody', (tester) async {
      final answer = _preparation();
      answer['fixture'] = {...answer['fixture'] as Json, 'playsAt': DateTime(2027, 1, 3, 19, 30).toUtc().toIso8601String()};
      final s = session(FakeApi({'GET /v1/cups/1/fixtures/2': (_) => answer})), r = room(s, _message('league'));
      await show(tester, s, FixturePage(r, 2), 1);
      expect(find.textContaining('it is played with the saved teams'), findsOneWidget);
      await down(tester);
      expect(find.text('Home crowd, knockout experience', skipOffstage: false), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      r.dispose();
    });

    for (final text in [1.0, 2.0]) {
      testWidgets('a finished match names the best of both sides and tells how it was won, text x$text', (tester) async {
        final answer = _preparation();
        answer['fixture'] = _fixture(2, at: DateTime(2026, 12, 20, 19, 30), result: _won)..['match'] = 7;
        Json bat(String id, int runs, int balls, {String? how}) => {'player': id, 'runs': runs, 'balls': balls, 'how': how};
        Json bowl(String id, int wickets, int runs) => {'player': id, 'runs': runs, 'balls': 24, 'wickets': wickets};
        Json innings(int batting, int runs) => {
          'batting': batting,
          'overs': [
            for (var o = 0; o < 20; o++)
              {'over': o, 'bowler': 'p1', 'runs': 7, 'wickets': 0, 'score': runs * (o + 1) ~/ 20, 'down': 0, 'balls': 6 * o + 6},
          ],
          'falls': <Json>[],
          'phases': [
            for (var p = 0; p < 3; p++) {'phase': p, 'runs': 50, 'wickets': p, 'rate': 7.5 + p + batting},
          ],
        };
        final s = session(
          FakeApi({
            'GET /v1/cups/1/fixtures/2': (_) => answer,
            'GET /v1/matches/7/report': (_) => {
              'cards': [
                {
                  'batting': 1,
                  'bat': [bat('r1', 20, 9)],
                  'bowl': [bowl('p1', 2, 30), bowl('p4', 2, 21)],
                },
                {
                  'batting': 0,
                  'bat': [bat('p3', 61, 40, how: 'bowled'), bat('p4', 61, 38)],
                  'bowl': [bowl('r1', 3, 26)],
                },
              ],
            },
            'GET /v1/matches/7/analysis': (_) => {
              'innings': [innings(1, 163), innings(0, 140)],
              'story': {
                'result': {'winner': 1},
                'decider': null,
                'turning': null,
              },
            },
            'GET /v1/cups/1/fixtures/2/statistics': (_) => {
              'awards': {
                'playerOfTheMatch': 'p4',
                'teams': {'playerOfTheMatch': 1},
              },
            },
          }),
        )..players = {...pool, 'r1': Player(player('r1', name: 'Corvin Ashdale'))};
        final r = room(s, _message('league'));
        await show(tester, s, FixturePage(r, 2), text);
        for (final figure in ['61* off 38', '2/21 in 4', '20* off 9', '3/26 in 4']) {
          expect(find.text(figure, findRichText: true, skipOffstage: false), findsOneWidget);
        }
        expect(find.text('Player of the match', skipOffstage: false), findsOneWidget);
        expect(find.text('How it was won', skipOffstage: false), findsOneWidget);
        await down(tester);
        await tester.pumpWidget(const SizedBox());
        r.dispose();
      });
    }

    testWidgets('a match tells its hour at the ground, whatever the managers agreed on', (tester) async {
      for (final (slot, words) in [
        ('day', 'Day match, 3:30\u00a0PM at the ground'),
        ('night', 'Night match, 7:30\u00a0PM at the ground'),
      ]) {
        final answer = _preparation();
        answer['fixture'] = {...answer['fixture'] as Json, 'slot': slot};
        final s = session(FakeApi({'GET /v1/cups/1/fixtures/2': (_) => answer})), r = room(s, _message('league'));
        await show(tester, s, FixturePage(r, 2), 1);
        expect(find.textContaining(words), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        r.dispose();
      }
    });

    testWidgets('an hour in UTC is told in the time of the phone', (tester) async {
      final at = DateTime.utc(2027, 1, 9, 18, 5);
      const said = 'Choose a time until 9 January, 18:05 UTC. A match moves by 7 days at most.';
      final answer = _preparation(can: ['declineMove'], proposal: {'team': 2, 'at': '2027-01-12T19:30:00.000Z'});
      answer['you']['actions']['acceptMove'] = {'allowed': false, 'reason': said, 'at': at.toIso8601String()};
      final s = session(
        FakeApi({
          'GET /v1/cups/1/fixtures/2': (_) => answer,
          'POST /v1/cups/1/fixtures/2/move/answer': (_) => throw Refused(409, 'too_late', said, null, at.toLocal()),
          'GET /v1/inbox': (_) => {
            'messages': [
              {
                'id': 8, 'title': 'Play your match in time', 'body': 'If nobody starts it by 9 January, 18:05 UTC, it is played.', //
                'data': {'cup': 1, 'at': at.toIso8601String()}, 'createdAt': '2026-12-24T12:00:00.000Z', 'read': true, //
              },
            ],
            'more': false,
            'unread': 0,
          },
        }),
      );
      final r = room(s, _message('league'));
      await show(tester, s, FixturePage(r, 2), 1);
      final local = whenMid(tester.element(find.byType(FixturePage)), at.toLocal());
      final told = find.text('Choose a time until $local. A match moves by 7 days at most.');
      expect(told, findsOneWidget);
      await tester.ensureVisible(find.text('Decline'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      expect(told, findsNWidgets(2));
      await show(tester, s, const InboxPage(), 1);
      expect(find.textContaining('If nobody starts it by $local, it is played.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      r.dispose();
    });

    testWidgets('a match moves no further than the server says', (tester) async {
      final from = DateTime.now().add(const Duration(days: 1)), until = from.add(const Duration(days: 7));
      final s = session(FakeApi()), r = room(s, _message('league'));
      await show(tester, s, Builder(builder: (context) => Go('Move', () => pickWhen(context, from, until))), 1);
      await tester.tap(find.text('Move'));
      await tester.pumpAndSettle();
      expect(DateUtils.isSameDay(tester.widget<DatePickerDialog>(find.byType(DatePickerDialog)).lastDate, until), isTrue);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      r.dispose();
    });

    for (final text in [1.0, 2.0]) {
      testWidgets('team sheet, text x$text', (tester) async {
        final s = session(FakeApi()), r = room(s, _message('league'));
        await show(tester, s, TeamSheetPage.fixture(r, Preparation(_preparation(draft: _sheet))), text);
        for (final tab in ['Eleven', 'Bowling', 'Tactics', 'Fields']) {
          await tester.tap(find.descendant(of: find.byType(TabBar), matching: find.text(tab)));
          await tester.pumpAndSettle();
          await down(tester);
        }
        await tester.pumpWidget(const SizedBox());
        r.dispose();
      });
    }
  });

  group('what the person does', () {
    testWidgets('a dragged fielder goes into the draft, on a named place when it is near one', (tester) async {
      final api = FakeApi({
        'PUT /v1/cups/1/fixtures/2/team': (_) => {'version': 5},
      });
      final s = session(api), r = room(s, _message('league'));
      await show(tester, s, TeamSheetPage.fixture(r, Preparation(_preparation(draft: _sheet))), 1);
      await tester.tap(find.text('Fields'));
      await tester.pumpAndSettle();
      final ground = tester.getRect(find.byWidgetPredicate((w) => w is CustomPaint && '${w.painter.runtimeType}' == '_FieldPainter'));
      // The rope is 68.5 m from the middle, which is 9 m from the batter, and 4 m are left around it.
      const reach = 68.5 + 9 + 4;
      final metre = ground.width / (2 * reach);
      Offset at(double x, double y) => ground.center + Offset(-x * metre, y * metre);
      // From mid-off to extra cover, then from mid-on to nowhere in particular.
      await tester.timedDragFrom(at(7.6, 24.9), at(16.7, 18.6) - at(7.6, 24.9), const Duration(milliseconds: 300));
      await tester.timedDragFrom(at(-7.6, 24.9), at(-30, 40) - at(-7.6, 24.9), const Duration(milliseconds: 300));
      await tester.pump(const Duration(seconds: 2));
      final sent = api.asked.last.$2!;
      expect(sent['draft'], true);
      final List field = sent['team']['tactics']['fields'][0]['pace'];
      expect(field[3], 'extraCover');
      expect(field[4]['x'], closeTo(-30, 1));
      expect(field[4]['y'], closeTo(40, 1));
      expect(field, hasLength(9));
      await tester.pumpWidget(const SizedBox());
      r.dispose();
    });

    testWidgets('the order is dragged, a captain chosen and the team saved', (tester) async {
      final api = FakeApi({
        'PUT /v1/cups/1/fixtures/2/team': (_) => {'version': 5},
      });
      final s = session(api), r = room(s, _message('league'));
      final extra = {for (var i = 5; i <= 12; i++) 'p$i': Player(player('p$i', name: 'Club player $i', overseas: false))};
      s.players = {...s.players, ...extra};
      final preparation = _preparation(
        draft: {
          ..._sheet,
          'xi': ['p1', 'p2', 'p3', ...extra.keys],
        },
      );
      preparation['you']['players'] = [...s.players.keys];
      await show(tester, s, TeamSheetPage.fixture(r, Preparation(preparation)), 1);
      final finger = await tester.startGesture(tester.getCenter(find.byIcon(Icons.drag_handle).first));
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 0; i < 8; i++) {
        await finger.moveBy(const Offset(0, 11));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await finger.up();
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Arlo Fenwick'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Captain'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign off team'));
      await tester.pumpAndSettle();
      // At home with no strip chosen: saving would close that choice.
      await tester.tap(find.text('Sign off team').last);
      await tester.pumpAndSettle();
      final sent = api.asked.last.$2!;
      expect(sent['draft'], false);
      expect((sent['team']['xi'] as List).first, isNot('p1'));
      expect(sent['team']['leaders']['captain'], 'p3');
      expect(sent['team']['bowlers'], hasLength(20));
      r.dispose();
    });

    testWidgets('the curator’s warning has to be taken', (tester) async {
      final api = FakeApi({
        'PUT /v1/cups/1/fixtures/2/strip': (body) =>
            body!['acceptWarning'] ? {'version': 5} : throw const Refused(409, 'strip_warning', 'The curator advises against this strip.'),
      });
      final s = session(api), r = room(s, _message('league'));
      late BuildContext page;
      await show(
        tester,
        s,
        Builder(
          builder: (c) {
            page = c;
            return const SizedBox();
          },
        ),
        1,
      );
      final done = useStrip(page, r, 2, Strip((_ground['strips'] as List)[3]));
      await tester.pumpAndSettle();
      expect(find.textContaining('The curator advises against this strip.'), findsOneWidget);
      await tester.tap(find.text('Use it anyway'));
      await tester.pumpAndSettle();
      await done;
      expect(api.asked.map((a) => a.$2!['acceptWarning']), [false, true]);
      r.dispose();
    });

    testWidgets('an account that waits for approval says so', (tester) async {
      final api = FakeApi({
        'POST /v1/sign-in/app': (_) => throw const Refused(403, 'account_pending', 'Your account is waiting for approval.'),
      });
      final s = session(api)..user = null;
      await tester.pumpWidget(App(s));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      for (final (i, word) in ['new', 'password'].indexed) {
        await tester.enterText(find.byType(TextField).at(i), word);
      }
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Waiting for approval'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('large enough for a thumb, labelled, and readable', (tester) async {
    final semantics = tester.ensureSemantics();
    final s = session(FakeApi({_fixturePath: (_) => _preparation(draft: _sheet)}));
    final r = room(s, _message('league', me: you(can: ['times'], auction: false)));
    for (final page in [OfferPage(r), FixturePage(r, 2), TeamSheetPage.fixture(r, Preparation(_preparation(draft: _sheet)))]) {
      await show(tester, s, page, 1);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    }
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
    r.dispose();
  });
}
