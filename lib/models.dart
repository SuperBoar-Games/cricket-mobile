/// Names for the fields of the server's JSON. Extension types cost nothing at run time and copy nothing.
library;

import 'dart:convert';

typedef Json = Map<String, dynamic>;

List<T> _list<T>(Object? value) => (value as List? ?? const []).cast<T>();
DateTime? _time(Object? value) => value == null ? null : DateTime.parse(value as String).toLocal();

/// What the server lets the person do to one thing, and why not.
bool _can(Json j, String action) => j['actions']?[action]?['allowed'] ?? false;
String? _why(Json j, String action) => j['actions']?[action]?['reason'];

extension type const User(Json j) implements Object {
  int get id => j['id'];
  String get name => j['name'];
  bool get administrator => j['administrator'] == true;
}

extension type const Player(Json j) implements Object {
  String get id => j['id'];
  String get name => j['name'];
  String get nation => j['nation'];
  String get role => j['role'];
  bool get overseas => j['overseas'];
  bool suitsPitch(String? pitch) => pitch != null && _list<String>(j['suitablePitches']).contains(pitch);
  bool get capped => j['capped'];
  int get age => j['age'];
  int get basePrice => j['basePrice'];
  int get set => j['set'];
  Json get details => j['details'];
  Json get bat => details['bat'];
  Json? get bowl => details['bowl'];
  Json? get career => details['career'];
  String get plays => details['plays'] ?? '';
  String get phase => details['phase'] ?? '';
  bool get leftHanded => details['leftHanded'] ?? false;
  int? get shirt => details['shirt'];
  bool get spins => bowl?['style'] == 'spin';

  static const kinds = ['Batters', 'Wicketkeepers', 'All-rounders', 'Fast bowlers', 'Spin bowlers'];
  int get kind => switch (role) {
    'Keeper' => 1,
    'All-rounder' => 2,
    'Bowler' => spins ? 4 : 3,
    _ => 0,
  };
}

extension type const Purchase(Json j) implements Object {
  String get player => j['player'];
  int get price => j['price'];
}

extension type const Team(Json j) implements Object {
  int get id => j['id'];
  String get name => j['name'];
  String? get manager => j['manager'];
  bool get computer => j['computer'] ?? (manager == null);

  /// Who runs it: a person, or the computer under the name of a manager of its own.
  String get runner => manager ?? (j['character'] == null ? 'Computer' : '${j['character']['manager']}, computer');

  /// How a computer team plays, where it has a character.
  Json? get character => j['character'];
  bool get legend => character?['legend'] ?? false;
  int get left => j['left'];
  int get players => j['players'];
  bool get doneBuying => j['doneBuying'];
  bool get squadIsFull => j['squadIsFull'];
  String get pitch => j['pitch'];
  String get ground => j['ground'];
  String get jersey => j['jersey'];
  String? get backupJersey => j['backupJersey'];
  String get emblem => j['emblem'];
  bool get ready => j['ready'];
  List<Purchase> get squad => _list(j['squad']);
  Json? get needs => j['needs'];
  int get climate => j['climate'];
  bool get auctionOk => j['auctionOk'] ?? false;
  String? get slogan => j['slogan'];
  String? get statement => j['statement'];
  bool get signed => j['signed'] ?? false;
  DateTime? get signedAt => _time(j['signedAt']);

  /// The highest bid that still lets it complete its squad, 0 when it can buy nobody.
  int? get mostToBid => j['mostToBid'];
  bool get removed => j['removed'] ?? false;
}

extension type const Result(Json j) implements Object {
  String get player => j['player'];
  int? get team => j['team'];
  int? get price => j['price'];
}

extension type const Bid(Json j) implements Object {
  int get team => j['team'];
  int? get price => j['price'];
}

extension type const Lot(Json j) implements Object {
  String get phase => j['phase'];
  int get round => j['round'];
  bool get accelerated => j['accelerated'];
  Json? get set => j['set'];
  String? get player => j['player'];
  int? get price => j['price'];
  int? get leader => j['leader'];
  int? get nextBid => j['nextBid'];
  DateTime? get endsAt => _time(j['endsAt']);
  int? get pausedLeftMs => j['pausedLeftMs'];
  bool get paused => j['paused'];
  String? get problem => j['problem'];
  List<Bid> get bids => _list(j['bids']);
  List<int> get passed => _list(j['passed']);
  List<int> get waitingFor => _list(j['waitingFor']);
  int get bidMs => j['bidMs'];
  int get breakMs => j['breakMs'];
  List<String> get coming => _list(j['coming']);
  List<String> get unsold => _list(j['unsold']);

  /// Nobody can change how long the breaks are.
  bool get fixedBreak => j['fixedBreak'] ?? false;
}

extension type const Cup(Json j) implements Object {
  int get id => j['id'];
  String get name => j['name'];
  String get status => j['status'];
  User? get organiser => j['organiser'];
  int get size => j['size'];
  bool get private => j['private'];
  bool get fillComputers => j['fillComputers'];
  int get minPlayers => j['minPlayers'];
  int get maxPlayers => j['maxPlayers'];
  int get maxOverseas => j['maxOverseas'];
  List<Team> get teams => _list(j['teams']);
  Lot? get auction => j['auction'];
  List<Result> get results => _list(j['results']);
  User? get coOrganiser => j['coOrganiser'];
  bool get impactPlayer => j['impactPlayer'] ?? false;
  bool get powerSurge => j['powerSurge'] ?? false;
  DateTime? get auctionAt => _time(j['auctionAt']);
  DateTime? get tradingEndsAt => _time(j['tradingEndsAt']);
  List<Exchange> get trades => _list(j['trades']);
  List<Round> get rounds => _list(j['rounds']);
  List<Fixture> get fixtures => _list(j['fixtures']);
  List<Standing> get table => _list(j['table']);

  /// How many teams go on from the [table].
  int get through => j['season']?['qualify'] ?? 4;
  int? get champion => j['champion'];

  /// Which season of the cup this is. An older server has no seasons, and then [seasons] is empty.
  int get number => j['number'] ?? 1;
  bool get lastSeason => j['lastSeason'] ?? true;
  List<CupSeason> get seasons => _list(j['seasons'] ?? const []);

  /// Players that are not in the common pool.
  bool get ownPlayers => j['ownPlayers'] ?? false;

  /// Training improves one skill at a time.
  bool get skillTraining => j['skillTraining'] ?? false;

  /// Part of the Gullyverse.
  bool get gullyverse => glory || immortal;
  bool get friendly => j['competition'] == null || j['competition'] == '';
  bool get glory => j['competition'] == 'glory';
  bool get immortal => j['competition'] == 'immortal';

  /// Nobody but its owner sees it.
  bool get ownerOnly => j['ownerOnly'] ?? false;

  /// How the squads of a regional contest are found. Null in every other cup.
  Recruitment? get recruitment => j['recruitment'];

  /// The auction starts when its owner wants, and can be played out at once.
  bool get onDemand => j['onDemandAuction'] ?? false;

  Team? team(int? id) {
    for (final t in teams) {
      if (t.id == id) return t;
    }
    return null;
  }
}

/// An auction or a draft of a regional contest, or the choice between them.
extension type const Recruitment(Json j) implements Object {
  String get method => j['method'];
  bool get draft => method == 'draft';

  /// What the campaign was begun with, where the other is not possible any more.
  String? get selected => j['selected'];

  /// Whose foundation picks come first, where one manager drafts against computer teams.
  int? get challenger => j['challenger'];

  /// Whose turn it is in a draft that several managers share.
  int? get nextTeam => j['nextTeam'];
  bool get shared => nextTeam != null;
  List<int> get order => _list(j['order']);
  List<String> get shortlist => _list(j['shortlist']);
  DateTime? get deadline => _time(j['deadline']);

  /// The first one first.
  List<({int team, String player})> get picks => [for (final p in _list<Json>(j['picks'])) (team: p['team'], player: p['player'])];
}

/// What the server says about the person looking at a cup, and what they may do in it.
extension type const You(Json j) implements Object {
  int? get team => j['team'];
  bool get organiser => j['organiser'];
  String? get code => j['code'];
  String? get watchCode => j['watchCode'];
  List<String> get invited => _list(j['invited']);
  bool can(String action) => _can(j, action);
  String? why(String action) => _why(j, action);

  /// The short name of the reason why not.
  String? codeOf(String action) => j['actions'][action]?['code'];
  List<Offer> get trades => _list(j['trades']);

  /// What an organiser may do about a team.
  Managed managed(int team) => Managed(j['teams']?['$team'] ?? const <String, dynamic>{});

  /// Who the draft takes for them when their time is up, the first one first. Null where the cup itself has the list.
  List<String>? get draftShortlist => (j['draftShortlist'] as List?)?.cast();

  /// The server buys for them.
  bool get autoRecruit => j['auction']?['autoRecruit'] ?? false;
  int? get autoBidLimit => j['auction']?['autoBidLimit'];
  int get extraTimesLeft => j['auction']?['extraTimesLeft'] ?? 0;
  List<String>? get nominated => (j['auction']?['nominated'] as List?)?.cast();
  int get nominateLeast => j['auction']?['nominateLeast'] ?? 0;
  int get nominateMost => j['auction']?['nominateMost'] ?? 0;
}

extension type const Managed(Json j) implements Object {
  String? get handoverCode => j['handoverCode'];
  bool can(String action) => _can(j, action);
  String? why(String action) => j['actions'] == null ? null : _why(j, action);
  String? codeOf(String action) => j['actions']?[action]?['code'];
}

// ---------- Trades ----------

/// A trade that was made.
extension type const Exchange(Json j) implements Object {
  int get from => j['from'];
  int get to => j['to'];
  List<String> get gave => _list(j['gave']);
  List<String> get got => _list(j['got']);
}

extension type const Terms(Json j) implements Object {
  int get by => j['by'];

  /// Players of the team that made the offer, and of the other.
  List<String> get from => _list(j['from']);
  List<String> get to => _list(j['to']);
  String get message => j['message'];
}

extension type const Offer(Json j) implements Object {
  int get id => j['id'];
  int get from => j['from'];
  int get to => j['to'];
  String get status => j['status'];
  int get version => j['version'];
  List<Terms> get terms => _list(j['terms']);
  bool can(String action) => _can(j, action);
  String? why(String action) => _why(j, action);
}

// ---------- The league ----------

extension type const Round(Json j) implements Object {
  int get round => j['round'];
  String get stage => j['stage'];
  DateTime? get startsAt => _time(j['startsAt']);
  bool get open => j['open'];
}

extension type const Fixture(Json j) implements Object {
  int get id => j['id'];
  String get stage => j['stage'];
  int get round => j['round'];
  bool get day => j['slot'] == 'day';

  /// The hour of the first ball at the ground, which the time the managers agree on does not change.
  double get start => day ? 15.5 : 19.5;
  int get home => j['home'];
  int get away => j['away'];
  int get host => j['host'];
  String get ground => j['ground'];
  String get pitch => j['pitch'];
  int? get strip => j['strip'];
  DateTime? get startsAt => _time(j['startsAt']);
  DateTime? get startedAt => _time(j['startedAt']);

  /// When the server plays it if nobody starts it.
  DateTime? get playsAt => _time(j['playsAt']);

  /// The latest time it can be moved to, or null.
  DateTime? get movesUntil => _time(j['movesUntil']);

  /// The number of the match played for it, once both managers were in.
  int? get match => j['match'];
  int? get invitedBy => j['invitedBy'];
  int? get askedBy => j['proposal']?['team'];
  DateTime? get askedFor => _time(j['proposal']?['at']);
  Score? get result => j['result'];
  bool has(int? team) => team != null && (home == team || away == team);

  /// Its place in the seven days of a regional contest.
  Calendar? get calendar => j['calendar'];

  /// Whether the team has to be signed off before [label], what [playLabel] says, can be done.
  bool waitsForTeam(String? label, Preparation p) =>
      !p.signedOff && (label == 'Send invitation' || label == 'Play this match' && calendar != null && !calendar!.signed);

  /// The manager whose yes is enough to play your match before its hour, if it can be.
  String? earlyWith(Cup cup, int? team) {
    final rival = cup.team(team == home ? away : home);
    if (!has(team) || rival?.manager == null || match != null || startedAt != null || result != null || invitedBy != null) return null;
    if ((startsAt?.isBefore(DateTime.now()) ?? false) || (calendar?.locked ?? false) || cup.j['status'] == 'signing') return null;
    return rival?.name;
  }

  /// That your match need not wait for its hour: another manager only has to accept.
  String? early(Cup cup, int? team) => switch (earlyWith(cup, team)) {
    null => null,
    final rival => 'No need to wait: invite $rival, and it starts as soon as they accept.',
  };

  String? playLabel(Cup cup, int? team) {
    if ((calendar?.locked ?? false) || cup.j['status'] == 'signing') return null;
    if (invitedBy case final sender?) return sender == team ? 'Invitation sent' : 'Play this match';
    if (cup.team(team == home ? away : home)?.manager != null) return 'Send invitation';
    return 'Play this match';
  }
}

/// When and on what a match of a regional contest is played.
extension type const Calendar(Json j) implements Object {
  String get region => j['region'];
  int get day => j['day'];

  /// The one in which the windows are fixed.
  String get timezone => j['timezone'];
  String get venueTimezone => j['venueTimezone'] ?? '';
  DateTime? get from => _time(j['windowFrom']);
  DateTime? get to => _time(j['windowTo']);

  /// It waits for the match before it.
  bool get locked => j['locked'] ?? false;
  bool get signed => j['signed'] ?? false;
  String? get soil => j['soil'];
  bool get reassigned => j['reassigned'] ?? false;
  bool get neutral => j['neutralVenue'] ?? false;
}

/// "163/7 (20)", and "163 (18.3)" for a side that is all out.
String total(int runs, int wickets, int balls, bool allOut) =>
    '$runs${allOut ? '' : '/$wickets'} (${balls ~/ 6}${balls % 6 == 0 ? '' : '.${balls % 6}'})';

extension type const Score(Json j) implements Object {
  int? get winner => j['winner'];
  String get text => j['text'];
  bool get played => !(j['abandoned'] ?? false) && !(j['awarded'] ?? false);

  /// Of the home side at 0 and the away side at 1.
  String side(int i) => total(j['runs'][i], j['wickets'][i], j['balls'][i], j['allOut']?[i] ?? false);
}

extension type const Standing(Json j) implements Object {
  int get team => j['team'];
  int get played => j['played'];
  int get won => j['won'];
  int get lost => j['lost'];
  int get tied => j['tied'] ?? 0;
  int get noResult => j['noResult'];
  int get points => j['points'];
  double get netRunRate => (j['netRunRate'] as num).toDouble();
  List<String> get form => _list(j['form']);
  String get place => j['place'];
}

/// Everything a manager needs before a match.
extension type const Preparation(Json j) implements Object {
  Fixture get fixture => Fixture(j['fixture']);
  Ground get ground => Ground(j['ground']);
  Json get forecast => j['forecast'];
  Json? get report => j['report'];
  List<Condition> get teams => _list(j['teams']);
  Json get _you => j['you'];
  int? get team => _you['team'];

  /// Who can play.
  List<String> get players => _list(_you['players']);
  Json? get draft => _you['draft'];
  Json? get saved => _you['saved'];
  bool get signedOff => saved != null && (draft == null || jsonEncode(saved) == jsonEncode(draft));
  Json? get previous => _you['previous'];
  List<String> get keepers => _list(_you['keepers']);
  List<Json> get swaps => _list(_you['swaps']);
  bool can(String action) => _can(_you, action);
  String? why(String action) => _why(_you, action);

  /// The moment that the reason names in UTC.
  DateTime? whyAt(String action) => _time(_you['actions']?[action]?['at']);
}

extension type const Condition(Json j) implements Object {
  int get team => j['team'];
  num get morale => j['morale']['rating'];
  List<String> get lifts => _list(j['lifts']);
  List<Fitness> get players => _list(j['players']);
}

extension type const Fitness(Json j) implements Object {
  String get player => j['player'];
  num get fitness => j['fitness'];
  String get band => j['band']['name'];
  String get form => j['form'];
  String? get injury => j['injury']?['text'];

  /// Can be picked.
  bool get plays => j['plays'] ?? injury == null;
  num get batting => j['batting'];
  num get bowling => j['bowling'];

  /// Where training improves one skill at a time: those this player can train now, how far each is, and what each load brings.
  List<Json> get training => _list(j['training']);
}

/// The words for them.
const skillNames = {
  'timing': 'Timing',
  'power': 'Power',
  'control': 'Control',
  'variations': 'Variations',
  'catching': 'Catching',
  'ground': 'Ground fielding',
  'defence': 'Defence',
  'pace': 'Facing pace',
  'spin': 'Facing spin',
  'rotation': 'Strike rotation',
  'keeping': 'Wicketkeeping',
  'composure': 'Composure',
  'bowlingPace': 'Bowling pace',
  'swing': 'Swing',
  'seam': 'Seam movement',
  'turn': 'Turn',
  'flight': 'Flight',
  'drift': 'Drift',
  'leadership': 'Leadership',
  'threat': 'Wicket threat',
};

extension type const Ground(Json j) implements Object {
  int get team => j['team'];
  String get name => j['name'];
  int get climate => j['climate'];

  /// The rope in metres from the middle, at equal angles.
  List<num> get edge => _list(j['shape']['edge']);
  num get altitude => j['shape']['altitude'];
  num get outfield => j['shape']['outfield'];
  List<Strip> get strips => _list(j['strips']);
  List<String> get attributeNames => _list(j['attributeNames']);
  bool get curatorChooses => j['curatorChooses'];
  Json? get record => j['record'];

  /// A stadium with a past, in a regional contest.
  Json? get historic => j['historic'];
}

extension type const Strip(Json j) implements Object {
  int get id => j['id'];
  String get type => j['type'];
  String get soil => j['soil'];
  bool get soilFixed => j['soilFixed'];
  num get condition => j['condition'];
  bool get reserved => j['reserved'];
  bool get usable => j['usable'];
  bool get warning => j['warning'];
  List<num> get attributes => _list(j['attributes']);
}

// ---------- The Gullyverse ----------

/// What does not change: the regions, the divisions and the rules that are numbers.
extension type const World(Json j) implements Object {
  List<Region> get regions => _list(j['regions']);

  /// Their names, the first division first.
  List<String> get divisions => _list(j['divisions']);
  List<String> get philosophies => _list(j['philosophies']);
  List<String> get difficulties => _list(j['difficulties']);
  int get groupSize => j['groupSize'];
  int get up => j['up'];
  int get down => j['down'];
  int get championsLeast => j['championsLeast'];
  int get contract => j['contract'];
  int get retiresAt => j['retiresAt'];
  int get sloganLeast => j['sloganLeast'] ?? 3;
  int get sloganMost => j['sloganMost'];
  int get purse => j['purse'];
  int get squadLeast => j['squadLeast'];
  int get squadMost => j['squadMost'];
  int get divisionMatches => j['divisionMatches'];
  int get regionMatches => j['regionMatches'];
  int get lastMatches => j['lastMatches'];

  Region? region(String? id) => regions.where((r) => r.id == id).firstOrNull;
}

/// Which tournament a cup is.
extension type const Competition(Json j) implements Object {
  String get kind => j['kind'];
  int? get division => j['division'];
  String? get divisionName => j['divisionName'];
  int? get cycle => j['cycle'];
  String? get region => j['region'];
  String? get regionName => j['regionName'];
  String? get level => j['difficulty'];
  int? get attempt => j['attempt'];
  String? get name => j['name'];

  /// What each place of the table leads to, the first one first.
  List<String> get places => _list(j['places']);
}

/// How well the computer teams of a campaign play.
const levels = {'contender': 'Contender', 'elite': 'Elite', 'legendary': 'Legendary', 'immortal': 'Immortal'};

extension type const Region(Json j) implements Object {
  String get id => j['id'];
  String get name => j['name'];
  String get tournament => j['tournament'];
  String get champion => j['champion'];
  String get manager => j['manager'];
  String get personality => j['personality'];
  String get philosophy => j['philosophy'];
  String get slogan => j['slogan'];
  String get crown => j['crown'];
  String get pitch => j['pitch'];
  int get climate => j['climate'];
  String get culture => j['culture'];
  String get history => j['history'];
  List<String> get contenders => _list(j['contenders']);

  /// The champion's best players first, and all the clubs of the region. An older server sends neither.
  List<({String name, String role})> get legends => [for (final p in _list<Json>(j['legendSquad'])) (name: p['name'], role: p['role'])];
  List<({String name, String manager, String ground})> get clubs => [
    for (final c in _list<Json>(j['clubs'])) (name: c['name'], manager: c['manager'], ground: c['ground']),
  ];
}

/// Somebody's franchise with everything it has done.
extension type const Career(Json j) implements Object {
  Franchise? get franchise => j['franchise'];

  /// The latest first.
  List<Tournament> get tournaments => _list(j['tournaments']);
  Tournament? get glory => _now('glory');
  Tournament? get immortal => _now('immortal');
  List<String> get crowns => _list(j['crowns']);

  /// Those of the weekly championships, which count apart from those of campaigns.
  List<String> crownsOf(Contest mode) => mode == .dominion ? _list(j['dominionCrowns']) : crowns;

  /// Those of the franchise that are under way: the one of Glory, and all contests of Immortal.
  List<Tournament> get running => [?glory, ...tournaments.where((t) => t.immortal && !t.practice && !t.over)];

  /// The latest first.
  List<Tournament> of(Contest mode) => [...tournaments.where((t) => t.immortal && t.contest == mode)];

  /// Whether the last tournament, against all legendary franchises, was won.
  bool wonLast(Contest mode) => of(mode).any((t) => t.kind == 'immortality' && t.champion);
  List<({String name, String earnedFor})> get honours => [
    for (final h in _list<Json>(j['honours'])) (name: h['name'], earnedFor: h['earnedFor']),
  ];

  /// What was done in the campaigns against a region, or in the last tournament without one.
  Json? record(String? region) => j['campaignRecords']?[region ?? 'immortality'];

  /// The next shared last tournament.
  Finale? get finale => j['waiting']['immortality'];

  /// Franchises waiting for a group of the same division, and since when this one does.
  int get waiting => j['waiting']['division'];
  DateTime? get since => _time(j['waiting']['since']);
  int get champions => j['waiting']['champions'];
  DateTime? get championsDrawAt => _time(j['waiting']['championsDrawAt']);
  DateTime? get championsSince => _time(j['waiting']['championsSince']);
  bool can(String action) => j['you'][action]?['allowed'] ?? false;
  String why(String action) => j['you'][action]?['reason'] ?? '';

  Tournament? _now(String mode) => tournaments.where((t) => t.cup == j['current'][mode]).firstOrNull;
}

extension type const Franchise(Json j) implements Object {
  String get name => j['name'];
  String get region => j['region'];
  String get slogan => j['slogan'];
  String get philosophy => j['philosophy'];
  String get pitch => j['pitch'];
  String get ground => j['ground'];
  int? get climate => j['climate'];
  String get jersey => j['jersey'];
  String get backupJersey => j['backupJersey'];
  String get emblem => j['emblem'];
  int get division => j['division'];
  int get bestDivision => j['bestDivision'];
  int get season => j['season'];
  String get title => j['title'];
  List<Signed> get squad => _list(j['squad']);

  /// The money of a franchise that keeps its players for good and buys more during the season. Null from an older server.
  Finances? get finances => j['finances'];
  GloryClub? get club => j['club'];
  ClubAcademy? get academy => j['academy'];
  Map<String, int> get contractOffers => (j['contractOffers'] as Json?)?.cast<String, int>() ?? const {};
}

extension type const ClubAcademy(Json j) implements Object {
  String get focus => j['focus'];
  int get nextIntake => j['nextIntake'];
  bool get canPromote => j['canPromote'];
  List<AcademyProspect> get prospects => _list(j['prospects']);
}

extension type const AcademyProspect(Json j) implements Object {
  Player get player => j['player'];
  int get wage => j['wage'];
  int get intake => j['intake'];
}

extension type const GloryClub(Json j) implements Object {
  int get available => j['available'];
  int get operatingReserve => j['operatingReserve'];
  int get weeklyWages => j['weeklyWages'];
  int get weeklyRevenue => j['weeklyRevenue'];
  int get weeklyExpenses => j['weeklyExpenses'];
  int? get weeklyOperatingCosts => j['weeklyOperatingCosts'];
  int? get weeklyCashFlow => j['weeklyCashFlow'];
  List<Json> get seasonStatements => (j['seasonStatements'] as List? ?? const []).cast<Json>();
  List<Json> get weeklyBreakdown => (j['weeklyBreakdown'] as List? ?? const []).cast<Json>();
  String get health => j['health'];
  bool get played => j['played'];
  int get capacity => j['capacity'];
  int get supporters => j['supporters'];
  Json? get fanClub => j['fanClub'] as Json?;
  List<int> get divisionPrizes => (j['divisionPrizes'] as List? ?? const []).cast<int>();
  int? get lastAttendance => j['lastAttendance'];
  String get ticket => j['ticket'];
  DateTime? get upgradeAt => _time(j['upgradeAt']);
  int get upgradeCost => j['upgradeCost'];
  List<GlorySponsor> get sponsors => _list(j['sponsors']);
  List<GloryTransaction> get ledger => _list(j['ledger']);
}

extension type const GlorySponsor(Json j) implements Object {
  String get id => j['id'];
  String get name => j['name'];
  String get terms => j['terms'];
  int get weekly => j['weekly'];
  int get seasons => j['seasons'];
  int get seasonsLeft => j['seasonsLeft'];
  String? get satisfaction => j['satisfaction'];
  String? get renewalBasis => j['renewalBasis'];
  int? get renewalWeekly => j['renewalWeekly'];
  bool get renewalAgreed => j['renewalAgreed'] == true;
}

extension type const GloryTransaction(Json j) implements Object {
  String get reason => j['reason'];
  int get amount => j['amount'];
  DateTime get at => _time(j['at'])!;
}

extension type const Finances(Json j) implements Object {
  int get balance => j['balance'];
  int get reserved => j['reserved'];
  int get free => (j['balance'] as int) - reserved;
  List<OnSale> get market => _list(j['market']);
}

extension type const OnSale(Json j) implements Object {
  Player get player => j['player'];
  int get price => j['price'];

  /// What the next bid costs.
  int get next => j['next'];
  int? get wage => j['wage'];
  int? get maximum => j['maximum'];
  bool? get watching => j['watching'];
  bool get closingSoon => j['closingSoon'] == true;
  bool get leading => j['leading'];
  DateTime get closes => _time(j['closes'])!;
}

/// A player of a franchise between two seasons.
extension type const Signed(Json j) implements Player {
  int get price => j['price'];
  int get contractLeft => j['contractLeft'];
  bool get kept => j['kept'];
  Json get gains => j['gains'];
  int? get misses => j['injury']?['misses'];
}

extension type const Tournament(Json j) implements Object {
  int get cup => j['cup'];
  String get name => j['name'];
  String get status => j['status'];
  String get kind => j['kind'];
  int? get division => j['division'];
  int? get cycle => j['cycle'];
  String? get region => j['region'];
  String? get difficulty => j['difficulty'];
  DateTime? get finishedAt => _time(j['finishedAt']);
  int? get rank => j['rank'];
  int get played => j['played'];
  int get won => j['won'];
  bool get champion => j['champion'];
  int? get nextDivision => j['nextDivision'];
  String? get best => j['bestPlayer']?['name'];
  int get lost => j['lost'] ?? 0;
  int get points => j['points'] ?? 0;
  int get team => j['team'];
  int get legendsBeaten => j['legendsBeaten'] ?? 0;
  bool get immortal => j['mode'] == 'immortal';
  bool get glory => j['mode'] == 'glory';
  bool get over => status == 'finished' || status == 'closed';

  /// Which of the two sides of Immortal it belongs to, and how: a practice cup or a qualifier wins no crown.
  Contest get contest => const {'official', 'qualification', 'dominion_final'}.contains(_stage) ? .dominion : .conquest;
  String? get _stage => j['regionalStage'];
  bool get practice => _stage == 'practice';
  bool get crowning => !practice && _stage != 'qualification';

  /// The room of a finished campaign can still be visited.
  bool get visitable => status == 'finished' && j['canViewCampaign'] == true;

  /// 'auction' or 'draft', where the manager had the choice.
  String? get recruitment => j['recruitment'];
}

/// The two sides of Immortal: campaigns of one's own, and the weekly championships that managers share.
enum Contest {
  conquest('Conquest', 'Immortality'),
  dominion('Dominion', 'Grand Immortality');

  const Contest(this.label, this.last);
  final String label;

  /// Its tournament for those with every crown.
  final String last;
}

/// The name, the manager and the colours somebody enters one contest with.
extension type const Entrant(Json j) implements Object {
  String get team => j['teamName'];
  String get manager => j['managerName'];
  String get jersey => j['jersey'];
  String get emblem => j['emblem'];
  String get slogan => j['slogan'] ?? '';
}

/// The next shared last tournament, and whether this person is in it.
extension type const Finale(Json j) implements Object {
  DateTime get startsAt => _time(j['startsAt'])!;
  DateTime get deadline => _time(j['deadline'])!;
  Entrant? get identity => j['identity'];
  bool get registered => j['registered'];
  bool? get qualified => j['qualified'];
  int? get cup => j['cup'];
}

/// The next weekly championship of a region.
extension type const Weekly(Json j) implements Object {
  DateTime get defaultAt => _time(j['defaultAt'])!;
  DateTime get deadline => _time(j['deadline'])!;
  DateTime get startsAt => _time(j['auctionAt'])!;
  bool get agreed => startsAt != defaultAt;
  bool get draft => j['method'] == 'draft';
  Entrant? get identity => j['identity'];
  bool get registered => j['registered'];
  bool get open => j['open'];
  int get entries => j['entries'];
  int? get cup => j['cup'];
  int? get qualifier => j['qualifier'];
  bool? get qualified => j['qualified'];

  /// For the reigning champion, who may keep some of the players.
  bool get canDefend => j['canDefend'] ?? false;
  List<String> get retained => _list(j['retained']);
  List<({String id, String name})> get eligible => [for (final p in _list<Json>(j['eligibleRetentions'])) (id: p['id'], name: p['name'])];

  /// Other times to start, and how many more this person can suggest.
  List<({DateTime at, int approvals, bool accepted, bool mine})> get proposals => [
    if (j['proposals'] case final List all)
      for (final Json p in all) (at: _time(p['at'])!, approvals: p['approvals'], accepted: p['accepted'], mine: p['mine'])
    else if (_time(j['proposal']) case final at?)
      (at: at, approvals: j['approvals'], accepted: j['agreed'], mine: false),
  ];
  int get proposalsLeft => j['proposalsRemaining'] ?? 2;
  Json? get legacy => j['legacy'];
}

extension type const Message(Json j) implements Object {
  int get id => j['id'];
  String get title => j['title'];
  String get body => j['body'];
  String get kind => j['kind'] ?? '';
  int? get cup => _about('cup');
  int? get match => _about('match');
  int? get fixture => _about('fixture');

  /// A match without a cup comes with a 0 for it.
  int? _about(String what) => switch (j['data']?[what]) {
    final int id when id > 0 => id,
    _ => null,
  };

  /// The team on the other side of the match, or who wrote or wants something.
  String? get rival => j['data']?['rival'];
  String? get who => j['data']?['who'];
  String? get jersey => j['data']?['jersey'];
  bool? get won => j['data']?['won'];

  /// The two teams of a trade, where the message names them.
  String? get team => j['data']?['team'];
  String? get otherTeam => j['data']?['otherTeam'];

  /// Opens a private cup.
  String? get code => j['data']?['code'];

  /// The moment that [body] names in UTC.
  DateTime? get named => _time(j['data']?['at']);
  DateTime get at => _time(j['createdAt'])!;
  bool get read => j['read'];
}

extension type const CupSummary(Json j) implements Object {
  int get id => j['id'];
  String get name => j['name'];
  String get status => j['status'];
  String? get organiser => j['organiser'];
  int get size => j['size'];
  int get managers => j['managers'];
  bool get private => j['private'];
  bool get organising => j['organising'];
  Json? get team => j['team'];
  bool get yours => organising || team != null;

  /// Which part of a season the cup is. An older server does not tell.
  Json? get season => j['season'];
  bool get group => season != null && !(season!['playoffs'] as bool);
  String get letter => groupLetter(season!['group']);

  /// A group of the tournament goes by that, and [part] says which season and which part of it it is.
  String get title => season == null ? name : 'Tournament';
  String? get part => season == null
      ? (number > 1 ? 'Season $number' : null)
      : 'Season ${season!['number']}, ${group ? 'stage ${season!['stage']}, group $letter' : 'playoffs'}';

  /// Which season of the cup is on. An older server has no seasons.
  int get number => j['number'] ?? 1;
}

/// One season of a cup, and who won it.
extension type const CupSeason(Json j) implements Object {
  int get id => j['id'];
  int get number => j['number'];
  String get status => j['status'];
  Json? get champion => j['champion'];
}

/// A to Z, then AA, AB and so on, as the server names them.
String groupLetter(int group) => '${group < 26 ? '' : groupLetter(group ~/ 26 - 1)}${String.fromCharCode(65 + group % 26)}';

/// A match of yours in any cup, still to play or over.
extension type const MyFixture(Json j) implements Object {
  int get id => j['id'];
  int get cup => j['cup']['id'];
  String get cupName => j['cup']['name'];
  String get stage => j['stage'];
  int get round => j['round'];
  DateTime? get startsAt => _time(j['startsAt']);
  String get jersey => j['team']['jersey'];
  String get emblem => j['team']['emblem'];
  String get against => j['against'];

  /// The jersey the other team wears in this match, and its emblem. An older server does not tell.
  (String, String)? get rival => switch (j['rival']) {
    {'jersey': final String jersey, 'emblem': final String emblem} => (jersey, emblem),
    _ => null,
  };

  /// The match itself, once both managers were in.
  int? get match => j['match'];

  /// Who has to come before it can start: you, them, or nobody any more.
  String? get waitingFor => j['waitingFor'];
  bool get over => j['result'] != null;

  /// It is being played.
  bool get live => match != null && !over;
  String? get competition => j['cup']['competition'];
  String? get text => j['result']?['text'];
  String? get outcome => j['result']?['outcome'];
  bool get scorecard => j['result']?['scorecard'] ?? false;

  /// Null without play, and from an older server.
  ({String you, String them})? get score {
    final Json? score = j['result']?['score'];
    String of(Json s) => total(s['runs'], s['wickets'], s['balls'], s['allOut']);
    return score == null ? null : (you: of(score['you']), them: of(score['them']));
  }

  /// The same without the overs.
  ({String you, String them})? get totals => switch (score) {
    null => null,
    (:final you, :final them) => (you: you.split(' ').first, them: them.split(' ').first),
  };

  bool get home => j['home'] ?? false;
}

/// How good a squad is next to the others of its cup, and to usual ones.
extension type const SquadGrade(Json j) implements Object {
  int get team => j['team'];
  String get grade => j['grade'];
  String get assessment => j['assessment'];

  /// Out of 100.
  num get rating => j['rating'];
  int get place => j['place'];
  List<({String name, int weight, int score})> get parts => [
    for (final p in j['parts'] as List) (name: p['name'], weight: p['weight'], score: p['score']),
  ];

  /// The rating as the auction left the squad, for a team that has traded.
  num? get beforeTrades => j['beforeTrades'];
}

extension type const ChatMessage(Json j) implements Object {
  int get id => j['id'];
  User get from => j['from'];
  String get body => j['body'];
  DateTime get sentAt => DateTime.parse(j['sentAt']).toLocal();
  bool get removed => j['removed'];
}
