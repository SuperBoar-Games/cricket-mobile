/// Glory transfer offers, staff, development and club history.
library;

import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'scene.dart';
import 'sections.dart';
import 'session.dart';
import 'theme.dart';
import 'verse.dart';
import 'widgets.dart';

enum GlorySection { overview, players, market, club, finances, history }

class GloryNavigation extends StatelessWidget {
  const GloryNavigation(this.section, this.select, {super.key});

  final GlorySection section;
  final ValueChanged<GlorySection> select;

  static const names = ['Home', 'Squad', 'Market', 'Club', 'Finances', 'History'];
  static const symbols = [
    Icons.home_outlined,
    Icons.groups_outlined,
    Icons.gavel,
    Icons.stadium_outlined,
    Icons.account_balance_wallet_outlined,
    Icons.history,
  ];

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Glory sections',
    child: LayoutBuilder(
      builder: (context, bounds) {
        Widget row(int start, int end) => Segments(
          names.sublist(start, end),
          {if (section.index >= start && section.index < end) section.index - start},
          (index) => select(GlorySection.values[start + index]),
          signs: [for (final icon in symbols.sublist(start, end)) Icon(icon, size: 15)],
        );
        if (bounds.maxWidth >= 620 && !largeText(context)) return row(0, 6);
        return Column(
          crossAxisAlignment: .stretch,
          spacing: 6,
          children: largeText(context) ? [row(0, 2), row(2, 4), row(4, 6)] : [row(0, 3), row(3, 6)],
        );
      },
    ),
  );
}

typedef ClubCommand = Future<void> Function(Json);

List<Json> rows(Json data, String key) => (data[key] as List? ?? const []).cast<Json>();

class GloryOperationsCards extends StatelessWidget {
  const GloryOperationsCards(this.franchise, this.verse, {this.loadRoster, this.section, super.key});
  final Franchise franchise;
  final GlorySection? section;
  final Verse verse;
  final Future<List<Json>> Function(int club)? loadRoster;

  @override
  Widget build(BuildContext context) {
    final exchange = franchise.j['exchange'] as Json?;
    final operations = franchise.j['operations'] as Json?;
    final museum = franchise.j['museum'] as Json?;
    final idle = exchange?['open'] == true;
    Future<void> send(Json input) async => verse.act('PUT', 'club', input);
    final readRoster =
        loadRoster ?? (club) async => ((await context.session.api.get('/v1/gullyverse/club/$club/recruitment')) as List).cast<Json>();
    return Column(
      crossAxisAlignment: .stretch,
      spacing: 12,
      children: [
        if (exchange != null && (section == null || section == GlorySection.market)) _Exchange(franchise, exchange, send, readRoster),
        if (operations != null && (section == null || section == GlorySection.club))
          _Operations(operations, franchise.club?.available ?? 0, idle, send),
        if (museum != null && (section == null || section == GlorySection.history)) _Museum(franchise, museum),
      ],
    );
  }
}

class _Operations extends StatelessWidget {
  const _Operations(this.data, this.available, this.idle, this.send);
  final Json data;
  final int available;
  final bool idle;
  final ClubCommand send;

  @override
  Widget build(BuildContext context) => SandPart('Staff and facilities', [
    if (!idle) Text('Hire staff between seasons. Facility construction can start during the season.', style: sandText),
    if (data['training'] case final Json training?)
      SandMore('Training programmes', [
        Text('Practice nets · Level ${training['practice']}', style: bold),
        Text(
          'Choose a drill for up to four players in your XI. Technical coaching helps them gain skill and better nets reduce fatigue.',
          style: sandText,
        ),
        Text('Level 2 nets unlock pace, swing and seam for seamers, and turn, flight and drift for spinners.', style: sandText),
        Text('Leadership and composure develop more slowly. Training support is set when your Glory season starts.', style: sandText),
      ]),
    if (data['alumni'] is List)
      SandMore('Retired players', [
        if (rows(data, 'alumni').isEmpty) Text('Players who retire at this club can return as coaches or ambassadors.', style: sandText),
        if (rows(data, 'alumni').isNotEmpty)
          Text(
            'An ambassador brings supporters into the fan membership programme. Clubs can appoint one between seasons.',
            style: sandText,
          ),
        for (final coach in rows(data, 'alumni')) ...[
          SandRow(
            coach['name'],
            about:
                '${coach['ambassador'] == true ? 'Club ambassador' : coach['role']} · ${shortMoney(coach['ambassador'] == true ? (coach['ambassadorWage'] ?? coach['wage']) : coach['wage'])} per season',
            arrow: false,
          ),
          if (coach['ambassador'] == true)
            Text('Appointed', style: sandText)
          else if (coach['active'] == true)
            Text('On staff', style: sandText)
          else if (coach['available'] == true)
            Go('Hire ${coach['name']}', idle ? () => send({'action': 'hire-alumnus', 'value': coach['player']}) : null, primary: false)
          else
            Text('Coaching position filled', style: sandText),
          if (coach['ambassadorAvailable'] == true)
            Go(
              'Appoint as ambassador · ${shortMoney(coach['ambassadorWage'] ?? coach['wage'])} per season',
              idle ? () => send({'action': 'appoint-ambassador', 'value': coach['player']}) : null,
              primary: false,
            ),
        ],
      ]),
    SandMore('Club staff', [
      for (final role in rows(data, 'staff')) ...[
        SandRow(role['name'], about: role['expertise'], arrow: false, last: true),
        if (role['term'] > 0)
          Text(
            '${role['alumnus'] != null ? "${role['alumnus']} · " : ''}Ability ${role['ability']} · ${role['experience']} years’ experience · ${role['term']} seasons left',
            style: sandText,
          )
        else
          for (final (grade, name, wage) in [(1, 'standard', role['wage']), (2, 'expert', role['expertWage'])])
            Go(
              'Hire $name · ${shortMoney(wage)} per season',
              idle ? () => send({'action': 'hire', 'value': role['id'], 'seasons': grade}) : null,
              primary: false,
            ),
        const SizedBox(height: 10),
      ],
    ]),
    SandMore('Club facilities', [
      for (final facility in rows(data, 'facilities')) ...[
        SandRow(facility['name'], about: facility['effect'], arrow: false, last: true),
        Text(facility['level'] > 0 ? 'Level ${facility['level']}' : 'Available to build', style: sandText),
        if (facility['readyAt'] case final String at)
          Text('Under construction · Ready ${whenMid(context, DateTime.parse(at).toLocal())}', style: sandText)
        else if (facility['cost'] > 0)
          Go(
            '${facility['level'] > 0 ? 'Upgrade' : 'Build'} · ${shortMoney(facility['cost'])}',
            available >= facility['cost'] ? () => send({'action': 'develop', 'value': facility['id']}) : null,
            primary: false,
          )
        else
          Text(
            facility['maxLevel'] != null && facility['level'] < facility['maxLevel']
                ? 'Further upgrades unlock in a higher division.'
                : 'Fully developed',
            style: sandText,
          ),
        const SizedBox(height: 10),
      ],
    ], last: true),
  ]);
}

class _Museum extends StatelessWidget {
  const _Museum(this.club, this.museum);
  final Franchise club;
  final Json museum;

  @override
  Widget build(BuildContext context) => SandPart('Club museum', [
    if (rows(museum, 'achievements').isNotEmpty)
      SandMore('Manager achievements', [
        for (final award in rows(museum, 'achievements')) SandRow(award['name'], about: award['description'], arrow: false),
      ]),
    if (club.j['foundedAt'] case final String date) Text('Founded ${whenMid(context, DateTime.parse(date).toLocal())}', style: sandText),
    SandRow('Division titles', about: '${museum['divisionTitles']}', arrow: false),
    SandRow('Champions League titles', about: '${museum['championsTitles']}', arrow: false),
    if (museum['recordFee'] > 0) SandRow('Record transfer fee', about: shortMoney(museum['recordFee']), arrow: false),
    SandMore('Founding squad and colours', [
      for (final name in (museum['founders'] as List? ?? const [])) Text('$name', style: sandText),
      if ((museum['founders'] as List? ?? const []).isEmpty) Text('The founding squad is unavailable for this club.', style: sandText),
      for (final kit in rows(museum, 'kits'))
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Shirt(kit['home'], kit['emblem'], size: 40),
            Shirt(kit['away'], kit['emblem'], size: 40),
            Text(whenMid(context, DateTime.parse(kit['at']).toLocal()), style: sandText),
          ],
        ),
    ]),
    SandMore('Records and milestones', [
      if ((museum['winningStreak'] ?? 0) > 0) SandRow('Longest winning streak', about: '${museum['winningStreak']}', arrow: false),
      if ((museum['bestWinRuns'] ?? 0) > 0) SandRow('Biggest batting-first win', about: '${museum['bestWinRuns']} runs', arrow: false),
      if ((museum['bestWinWickets'] ?? 0) > 0) SandRow('Biggest chase win', about: '${museum['bestWinWickets']} wickets', arrow: false),
      if (museum['captains'] case final List names when names.isNotEmpty) SandRow('Club captains', about: names.join(', '), arrow: false),
      if (museum['bestRuns'] > 0) SandRow('Highest score', about: '${museum['bestBat']}, ${museum['bestRuns']} runs', arrow: false),
      if (museum['bestWickets'] > 0)
        SandRow('Most wickets in a match', about: '${museum['bestBowl']}, ${museum['bestWickets']} wickets', arrow: false),
      for (final event in rows(museum, 'events'))
        SandRow(event['text'], about: whenMid(context, DateTime.parse(event['at']).toLocal()), arrow: false),
    ]),
    SandMore('Rivalries', [
      if (rows(club.j, 'rivalries').isEmpty) Text('Rivalries appear after repeat Glory fixtures.', style: sandText),
      for (final rival in rows(club.j, 'rivalries'))
        SandRow(
          rival['name'],
          about: '${rival['played']} played · ${rival['won']} won · ${rival['lost']} lost · ${rival['close']} close results',
          arrow: false,
        ),
    ], last: true),
  ]);
}

class _Exchange extends StatelessWidget {
  const _Exchange(this.club, this.exchange, this.send, this.readRoster);
  final Franchise club;
  final Json exchange;
  final ClubCommand send;
  final Future<List<Json>> Function(int) readRoster;

  @override
  Widget build(BuildContext context) {
    final idle = exchange['open'] == true;
    final names = exchange['names'] as Json? ?? {};
    String player(String id) => names[id] ?? id;
    final offers = rows(exchange, 'offers');
    final sales = rows(exchange, 'sales');
    return SandPart('Transfers and loans', [
      if (!idle) Text('Clubs can move players between Glory seasons.', style: sandText),
      if (idle) SandMore('Make a transfer or loan offer', [_DealInputs(club, exchange, send, readRoster)]),
      SandMore('Player sales', [
        if (idle) _SaleInputs(club, send),
        if (sales.isEmpty) Text('No open club sale listings.', style: sandText),
        for (final lot in sales) ...[
          SandRow(
            player(lot['player']),
            about: '${lot['club']} · ${shortMoney(lot['price'])} · Closes ${whenMid(context, DateTime.parse(lot['closes']).toLocal())}',
            arrow: false,
            last: true,
          ),
          Go(
            lot['seller'] == club.j['id']
                ? 'Cancel listing'
                : lot['leading'] == true
                ? 'Highest bidder'
                : 'Bid ${shortMoney(lot['next'])}',
            idle && lot['leading'] != true
                ? () => send({'action': lot['seller'] == club.j['id'] ? 'cancel-sale' : 'sale-bid', 'id': lot['id'], 'fee': lot['next']})
                : null,
            primary: false,
          ),
        ],
      ]),
      SandMore('Offers and active loans', [
        if (offers.isEmpty) Text('No offers yet.', style: sandText),
        for (final offer in offers) ...[
          SandRow(
            '${player(offer['player'])} · ${offer['seasons'] == 0 ? 'Transfer' : 'Loan'}',
            about:
                '${shortMoney(offer['fee'])} · ${offer['status']}${offer['exchange'] == '' ? '' : ' · Exchange ${player(offer['exchange'])}'}',
            arrow: false,
            last: true,
          ),
          if (offer['seasons'] > 0) Text('${offer['seasons']} seasons · Borrower pays ${offer['wageShare']}% of wages', style: sandText),
          if (offer['status'] == 'offered') ...[
            if (offer['proposer'] == club.j['id'])
              Go('Withdraw', () => send({'action': 'withdraw', 'id': offer['id']}), primary: false)
            else ...[
              Go('Accept', idle ? () => send({'action': 'accept', 'id': offer['id']}) : null, primary: false),
              Go('Decline', () => send({'action': 'decline', 'id': offer['id']}), primary: false),
              if (idle) SandMore('Counter', [_DealInputs(club, exchange, send, readRoster, counter: offer)], name: offer['id']),
            ],
          ],
          const SizedBox(height: 6),
        ],
        for (final loan in rows(exchange, 'loans')) ...[
          Text('${player(loan['player'])} · Active loan', style: sandText),
          if (loan['seller'] == club.j['id'] && loan['recall'] == true)
            Go('Recall player', idle ? () => send({'action': 'recall', 'id': loan['id']}) : null, primary: false),
        ],
      ], last: true),
    ]);
  }
}

class _SaleInputs extends StatefulWidget {
  const _SaleInputs(this.club, this.send);
  final Franchise club;
  final ClubCommand send;
  @override
  State<_SaleInputs> createState() => _SaleInputsState();
}

class _SaleInputsState extends State<_SaleInputs> {
  String player = '';
  final fee = TextEditingController();
  @override
  void dispose() {
    fee.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: .stretch,
    spacing: 8,
    children: [
      Named(
        'Player to list',
        Pick(player, {'': 'Choose a player', for (final p in widget.club.squad) p.id: p.name}, (value) => setState(() => player = value)),
      ),
      Named(
        'Reserve in lakh',
        TextField(
          key: const PageStorageKey('glory-fee'),
          controller: fee,
          keyboardType: TextInputType.number,
          onChanged: (_) => setState(() {}),
        ),
      ),
      Go(
        'List for 24 hours',
        player.isNotEmpty && (int.tryParse(fee.text) ?? 0) >= 5
            ? () => widget.send({'action': 'sell', 'value': player, 'fee': int.parse(fee.text)})
            : null,
        primary: false,
      ),
    ],
  );
}

class _DealInputs extends StatefulWidget {
  const _DealInputs(this.club, this.exchange, this.send, this.readRoster, {this.counter});
  final Franchise club;
  final Json exchange;
  final ClubCommand send;
  final Future<List<Json>> Function(int) readRoster;
  final Json? counter;
  @override
  State<_DealInputs> createState() => _DealInputsState();
}

class _DealInputsState extends State<_DealInputs> {
  late final fee = TextEditingController(text: widget.counter?['fee']?.toString() ?? '');
  late int term = widget.counter?['seasons'] ?? 0, share = widget.counter?['wageShare'] ?? 100;
  late bool recall = widget.counter?['recall'] == true;
  late String exchange = widget.counter?['exchange'] ?? '';
  var club = 0;
  var player = '';
  List<Json> roster = [];
  String? error;
  bool waiting = false;
  Future<void> read(int id) async {
    setState(() {
      club = id;
      roster = [];
      player = '';
      error = null;
      waiting = id > 0;
    });
    if (id == 0) return;
    try {
      final result = await widget.readRoster(id);
      if (mounted && club == id) setState(() => roster = result);
    } on Exception catch (e) {
      if (mounted && club == id) setState(() => error = '$e');
    } finally {
      if (mounted && club == id) setState(() => waiting = false);
    }
  }

  @override
  void dispose() {
    fee.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final counter = widget.counter, selected = roster.where((p) => p['id'] == player).firstOrNull;
    final amount = int.tryParse(fee.text);
    return Column(
      crossAxisAlignment: .stretch,
      spacing: 8,
      children: [
        if (counter == null) ...[
          Named(
            'Glory club',
            Pick(club, {
              0: 'Choose a club',
              for (final item in rows(widget.exchange, 'clubs')) item['id'] as int: item['name'] as String,
            }, (id) => read(id)),
          ),
          if (waiting) const LinearProgressIndicator(semanticsLabel: 'Loading squad'),
          if (error != null) Text(error!, style: sandText),
          if (club > 0 && !waiting && error == null && roster.isEmpty)
            Text('This club has no players available for a deal.', style: sandText),
          if (roster.isNotEmpty)
            Named(
              'Player',
              Pick(
                player,
                {'': 'Choose a player', for (final p in roster) p['id'] as String: p['name'] as String},
                (value) => setState(() {
                  player = value;
                  fee.text = roster.firstWhere((p) => p['id'] == value, orElse: () => {})['value']?.toString() ?? '';
                }),
              ),
            ),
        ],
        if (selected != null)
          Text(
            'Valuation ${shortMoney(selected['value'])} · ${shortMoney(selected['wage'])} wages per season · ${selected['term']} seasons left',
            style: sandText,
          ),
        if (counter != null || selected != null) ...[
          Named(
            'Deal type',
            Pick(term, {0: 'Permanent transfer', 1: 'One-season loan', 2: 'Two-season loan'}, (value) => setState(() => term = value)),
          ),
          Named(
            'Fee in lakh',
            TextField(
              key: const PageStorageKey('glory-fee'),
              controller: fee,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
            ),
          ),
          if (term == 0 && (counter == null || widget.club.j['id'] == counter['buyer']))
            Named(
              'Player to exchange',
              Pick(exchange, {
                '': 'No exchange player',
                for (final p in widget.club.squad) p.id: p.name,
              }, (value) => setState(() => exchange = value)),
            ),
          if (term > 0) ...[
            Named(
              'Borrower’s wage share',
              Pick(share, {
                for (final n in [25, 50, 75, 100]) n: '$n%',
              }, (value) => setState(() => share = value)),
            ),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                title: const Text('Owner can recall between seasons'),
                value: recall,
                onChanged: (value) => setState(() => recall = value),
              ),
            ),
          ],
          Go(
            counter == null ? 'Send offer' : 'Send counteroffer',
            amount != null && amount >= 0 && amount <= 400
                ? () => widget.send({
                    'action': counter == null ? 'offer' : 'counter',
                    'id': counter?['id'] ?? 0,
                    'other': club,
                    'value': player,
                    'fee': amount,
                    'exchange': term > 0 ? '' : exchange,
                    'seasons': term,
                    'wageShare': term > 0 ? share : 100,
                    'recall': term > 0 && recall,
                  })
                : null,
            primary: false,
          ),
        ],
      ],
    );
  }
}
