/// Messages as the server sends them, and a session that answers without a network.
library;

import 'dart:async';
import 'dart:io';

import 'package:cricket/accounts.dart';
import 'package:cricket/api.dart';
import 'package:cricket/link.dart';
import 'package:cricket/models.dart';
import 'package:cricket/session.dart';

Json player(String id, {String name = 'Tavish Merrow', String role = 'Bowler', int set = 0, int price = 200, bool overseas = true}) => {
  'id': id,
  'name': name,
  'nation': overseas ? 'South Africa' : 'India',
  'role': role,
  'overseas': overseas,
  'capped': true,
  'age': 30,
  'basePrice': price,
  'set': set,
  'details': {
    'bat': {'timing': 40, 'power': 55, 'pace': 38, 'spin': 30, 'rotation': 41, 'defence': 35},
    if (role == 'Bowler' || role == 'All-rounder')
      'bowl': {
        'style': 'pace',
        'type': 'fast-medium',
        'leftArm': false,
        'pace': 94,
        'swing': 86,
        'seam': 94,
        'control': 86,
        'variations': 88,
        'wicketThreat': 97,
      },
    'fielding': {'catching': 70, 'ground': 72, 'keeping': 0},
    'composure': 80,
    'leadership': 60,
    'plays': 'Lower order',
    'phase': 'Powerplay',
    'form': 5,
    'shirt': 25,
    'conditions': {'indianConditionsAdaptability': 6.6},
    'career': {
      'matches': 60,
      'batting': {'innings': 20, 'runs': 210, 'average': 11.5, 'strikeRate': 121.0, 'best': 44, 'fifties': 0, 'hundreds': 0},
      'bowling': {'overs': 230, 'wickets': 84, 'economy': 8.1, 'average': 22.0, 'strikeRate': 16.4, 'best': '4/21'},
      'form': ['2/31', '0/40'],
    },
  },
};

Json team(int id, String name, {String? manager, List<Json> squad = const [], int left = 10000, bool ready = true}) => {
  'id': id,
  'name': name,
  'manager': manager,
  'left': left,
  'players': squad.length,
  'doneBuying': false,
  'squadIsFull': false,
  'mostToBid': left - 280,
  'pitch': 'flat',
  'ground': 'M. Chinnaswamy Stadium',
  'jersey': id.isOdd ? 'yetis' : 'rhinos',
  'backupJersey': null,
  'emblem': 'Rhino',
  'climate': 1,
  'ready': ready,
  'squad': [...squad],
};

Json lot({
  String phase = 'bidding',
  String? player = 'p1',
  int round = 0,
  int? price,
  int? leader,
  int? next = 200,
  DateTime? endsAt,
  bool paused = false,
  bool accelerated = false,
  String? problem,
}) => {
  'phase': phase,
  'round': round,
  'accelerated': accelerated,
  'set': {'number': 1, 'of': 2, 'name': 'Marquee 1'},
  'player': player,
  'price': price,
  'leader': leader,
  'nextBid': next,
  'endsAt': paused ? null : (endsAt ?? DateTime.now().add(const Duration(seconds: 10))).toUtc().toIso8601String(),
  'pausedLeftMs': paused ? 7000 : null,
  'paused': paused,
  'problem': problem,
  'bids': [
    if (leader != null) {'team': leader, 'price': price},
    {'team': 2, 'price': null},
  ],
  'passed': [3],
  'waitingFor': phase == 'nominating' ? [2] : <int>[],
  'bidMs': 10000,
  'breakMs': 60000,
  'coming': ['p2', 'p3'],
  'unsold': phase == 'nominating' ? ['p2', 'p3', 'p4'] : <String>[],
};

Json you({List<String> can = const [], Map<String, String> why = const {}, int? limit, List<String>? nominated, bool auction = true}) => {
  'team': 1,
  'organiser': true,
  'code': 'ABC123',
  'invited': ['someone'],
  'actions': {
    for (final a in can) a: {'allowed': true},
    for (final MapEntry(:key, :value) in why.entries) key: {'allowed': false, 'code': 'no', 'reason': value},
  },
  'auction': auction ? {'autoBidLimit': limit, 'extraTimesLeft': 3, 'nominated': nominated, 'nominateLeast': 1, 'nominateMost': 4} : null,
};

Json cupMessage({
  int version = 5,
  String status = 'auction',
  Json? auction,
  Json? me,
  List<Json>? teams,
  List<Json> results = const [],
  String name = 'Granite Cup 1',
}) => {
  'type': 'cup',
  'cup': 1,
  'version': version,
  'now': DateTime.now().toUtc().toIso8601String(),
  'state': {
    'id': 1,
    'name': name,
    'status': status,
    'organiser': {'id': 1, 'name': 'me'},
    'size': 8,
    'private': true,
    'fillComputers': true,
    'minPlayers': 16,
    'maxPlayers': 22,
    'maxOverseas': 8,
    'teams':
        teams ??
        [
          team(1, 'Bremen Badgers', manager: 'me', squad: [bought('p4', 550)], left: 9450),
          team(2, 'The Extraordinarily Long Wanderers', manager: 'rival', ready: false),
          team(3, 'Hampi Chariots'),
        ],
    'auction': auction,
    'results': [...results],
  },
  'you': me ?? you(),
};

Json bought(String id, int price) => {'player': id, 'price': price, 'assigned': false};

final pool = {
  'p1': Player(player('p1')),
  'p2': Player(player('p2', name: 'Ferdinandello Quatterbrook-Hollingsworthy', role: 'Keeper', overseas: false)),
  'p3': Player(player('p3', name: 'Arlo Fenwick', role: 'Batter', set: 1)),
  'p4': Player(player('p4', name: 'Milo Thornbury', role: 'All-rounder', price: 150)),
};

/// Answers from [answers] by "METHOD path", or refuses to answer.
class FakeApi extends Api {
  FakeApi([this.answers = const {}]) : super(Uri.parse('http://test'));
  final Map<String, dynamic Function(Json? body)> answers;
  final asked = <(String, Json?)>[];

  @override
  Future<dynamic> call(String method, String path, {Json? body, Duration within = const Duration(seconds: 10), Kept? kept}) async {
    asked.add(('$method $path', body));
    final answer = answers['$method $path'];
    try {
      return answer == null ? throw const NoAnswer() : answer(body);
    } finally {
      if (method != 'GET') held.forgetAfter(path);
    }
  }
}

/// A link that never gets through; [watcher] is the last one who asked for a cup.
class DeadLink extends Link {
  DeadLink({super.device}) : super(dial: () => Completer<WebSocket>().future, onEnded: () {});
  late Watcher watcher;

  @override
  void watch(Watcher watcher) => super.watch(this.watcher = watcher);
}

/// The sign-in service, which lets everybody in unless [answer] says otherwise.
class FakeAccounts extends Accounts {
  FakeAccounts([this.answer]) : super(Uri.parse('http://accounts'));
  final FutureOr<(int, dynamic)?> Function(String path, Map<String, String> form)? answer;
  final asked = <(String, Map<String, String>)>[];
  int _given = 0;

  @override
  Future<(int, dynamic)> send(String path, Map<String, String> form) async {
    asked.add((path, form));
    if (await answer?.call(path, form) case final own?) return own;
    return switch (path) {
      '/oauth/authorize-challenge' => (200, {'authorization_code': 'code', 'device_token': 'device ${++_given}'}),
      '/oauth/token' => (200, {'access_token': 'access ${++_given}', 'refresh_token': 'refresh $_given', 'expires_in': 600}),
      _ => (204, null),
    };
  }
}

Session session(Api api, [Accounts? accounts]) => Session(api, accounts ?? FakeAccounts(), link: DeadLink())
  ..user = User({'id': 1, 'name': 'me'})
  ..players = pool
  ..pool = [...pool.values]
  ..sets = ['Marquee 1', 'Batters'];
