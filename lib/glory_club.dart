/// Finances, sponsorship and ground operations for a Glory franchise.
library;

import 'package:material_ui/material_ui.dart';

import 'glory_operations.dart' show GlorySection;
import 'models.dart';
import 'players.dart';
import 'scene.dart';
import 'theme.dart';
import 'verse.dart';
import 'widgets.dart';

class GloryClubManagement extends StatelessWidget {
  const GloryClubManagement(this.club, this.finances, this.verse, {super.key, this.section});
  final GloryClub club;
  final Finances finances;
  final Verse verse;
  final GlorySection? section;

  @override
  Widget build(BuildContext context) {
    Future<void> manage(String action, [String? value]) async {
      await verse.act('PUT', 'club', {'action': action, 'value': ?value});
    }

    final figures = {
      'Club cash': shortMoney(finances.balance),
      'Committed to bids': shortMoney(finances.reserved),
      'Operating reserve': shortMoney(club.operatingReserve),
      'Weekly player and staff wages': shortMoney(club.weeklyWages),
      if (club.weeklyOperatingCosts case final costs?) 'Estimated weekly running costs': shortMoney(costs),
      '7-day income': shortMoney(club.weeklyRevenue),
      '7-day expenses': shortMoney(club.weeklyExpenses),
      if (club.weeklyCashFlow case final flow?) '7-day cash flow': shortMoney(flow),
    };
    final franchise = verse.career.franchise;
    final offers = franchise?.contractOffers ?? const <String, int>{};
    final expiring = verse.career.glory == null ? <Signed>[] : (franchise?.squad ?? []).where((p) => p.contractLeft == 1).toList();
    final active = club.sponsors.where((s) => s.seasonsLeft > 0).length;
    final showFinances = section == null || section == GlorySection.finances;
    final showGround = section == null || section == GlorySection.club;
    final showContracts = section == null || section == GlorySection.players;
    return SandPart(
      switch (section) {
        GlorySection.club => 'Stadium and supporters',
        GlorySection.players => 'Contracts',
        _ => 'Club finances',
      },
      [
        if (showFinances) ...[
          Text('Available to spend', style: sandText),
          Text(shortMoney(club.available), style: big(30)),
          Text(club.health, style: bold),
          Text('The operating reserve keeps cash set aside for wages and running costs.', style: sandText),
          for (final entry in figures.entries) SandRow(entry.key, about: entry.value, arrow: false),
          if (club.weeklyBreakdown.isNotEmpty)
            SandMore('7-day income and costs', [
              for (final line in club.weeklyBreakdown)
                SandRow(line['reason'] as String, about: shortMoney(line['amount'] as int), arrow: false),
            ]),
          if (club.seasonStatements.isNotEmpty)
            SandMore('Season statements', [
              Text(
                'Completed division seasons. Includes division entries and club transactions recorded during each season’s accounting period.',
                style: sandText,
              ),
              for (final line in club.seasonStatements) ...[
                Text('Season ${line['season']} · Division ${line['division']}', style: bold),
                SandRow('Income', about: shortMoney(line['income']), arrow: false),
                SandRow('Expenses', about: shortMoney(line['expenses']), arrow: false),
                SandRow((line['net'] as int) < 0 ? 'Deficit' : 'Surplus', about: shortMoney((line['net'] as int).abs()), arrow: false),
              ],
            ]),
        ],
        if (showGround) ...[
          Wrap(
            spacing: 24,
            runSpacing: 8,
            children: [
              Text('Capacity · ${club.capacity}', style: bold),
              Text('Supporters · ${club.supporters}', style: sandText),
              if (club.lastAttendance case final last?) Text('Last home gate · $last', style: sandText),
            ],
          ),
          SandMore('Ticket prices and expansion', [
            Text('Ticket price', style: bold),
            for (final (id, label) in [
              ('affordable', 'Affordable · ₹100'),
              ('standard', 'Standard · ₹160'),
              ('premium', 'Premium · ₹240'),
              ('event', 'Rivalry · ₹200'),
            ])
              Go(club.ticket == id ? '$label · current' : label, club.ticket == id ? null : () => manage('ticket', id), primary: false),
            if (club.ticket == 'event')
              Text('₹200 at established rivalries after three prior meetings. Other matches use standard pricing.', style: sandText),
            if (club.j['capacityLimit'] case final int limit when club.upgradeCost == 0 && club.upgradeAt == null && club.capacity < 80000)
              Text(
                'Current division limit: $limit seats. Promotion opens further expansions. Your existing seats stay with the club.',
                style: sandText,
              ),
            if (club.upgradeAt case final ends?)
              Text('Expansion scheduled to finish ${whenMid(context, ends)}.', style: sandText)
            else if (club.upgradeCost > 0)
              Go(
                'Expand stadium · ${shortMoney(club.upgradeCost)}',
                club.available < club.upgradeCost ? null : () => manage('stadium'),
                primary: false,
              ),
          ]),
          if (club.fanClub case final fan?)
            SandMore('Fan membership', [
              SandRow('Supporter mood', about: fan['sentiment'] as String, arrow: false),
              SandRow('Members', about: '${fan['members']}', arrow: false),
              if (fan['ambassadorMembers'] case final int members when members > 0)
                SandRow('Members from ambassador', about: '$members', arrow: false),
              SandRow('Estimated income per season', about: shortMoney(fan['weeklyIncome'] as int), arrow: false),
              Text(
                'Membership grows with your supporter base and recent results. Income is paid as you complete league matches.',
                style: sandText,
              ),
            ]),
        ],
        if (showFinances) ...[
          if (club.divisionPrizes.isNotEmpty)
            SandMore('Division prize money', [
              for (final (index, amount) in club.divisionPrizes.indexed)
                SandRow('${const ['1st', '2nd', '3rd', '4th'][index]} place', about: shortMoney(amount), arrow: false),
              Text('Placement prizes are paid into the club treasury when the season ends.', style: sandText),
            ]),
          SandMore('Sponsorships', [
            for (final sponsor in club.sponsors) ...[
              SandRow(
                sponsor.name,
                about:
                    '${shortMoney(sponsor.seasonsLeft > 0 ? sponsor.weekly : (sponsor.renewalWeekly ?? sponsor.weekly))} per season · ${sponsor.terms}',
                arrow: false,
                last: true,
              ),
              if (sponsor.satisfaction case final rating?)
                Text('Sponsor satisfaction · $rating. ${sponsor.renewalBasis ?? ''}', style: sandText),
              if (sponsor.seasonsLeft > 0) ...[
                Text(sponsor.seasonsLeft == 1 ? 'Final season' : '${count(sponsor.seasonsLeft, 'season')} left', style: sandText),
                if (sponsor.renewalWeekly case final amount?)
                  if (sponsor.renewalAgreed)
                    Text('Renewal agreed · ${shortMoney(amount)} per season from next season.', style: sandText)
                  else
                    Go('Renew at ${shortMoney(amount)} per season', () => manage('renew-sponsor', sponsor.id), primary: false),
              ] else
                Go('Sign for ${sponsor.seasons} seasons', active >= 3 ? null : () => manage('sponsor', sponsor.id), primary: false),
              const SizedBox(height: 8),
            ],
          ]),
        ],
        if (showContracts)
          SandMore('Renewals', [
            if (expiring.isEmpty) Text('No contracts expiring this season.', style: sandText),
            for (final player in expiring) ...[
              SandRow(
                player.name,
                about: offers.containsKey(player.id)
                    ? 'Renewal agreed for ${offers[player.id]} seasons.'
                    : 'Expires at the end of this season.',
                arrow: false,
                last: true,
              ),
              for (final term in [4, 8, 12])
                Go(
                  'Renew for $term seasons',
                  offers[player.id] == term
                      ? null
                      : () async {
                          await verse.act('PUT', 'club', {'action': 'contract', 'value': player.id, 'seasons': term});
                        },
                  primary: false,
                ),
            ],
          ]),
        if (showFinances)
          SandMore('Recent transactions', [
            for (final entry in club.ledger)
              SandRow(
                entry.reason,
                about: '${entry.amount < 0 ? '−' : '+'}${shortMoney(entry.amount.abs())} · ${whenMid(context, entry.at)}',
                arrow: false,
              ),
          ], last: true),
      ],
    );
  }
}

class GloryAcademy extends StatelessWidget {
  const GloryAcademy(this.academy, this.verse, {super.key});
  final ClubAcademy academy;
  final Verse verse;

  @override
  Widget build(BuildContext context) {
    Future<void> send(String action, String value) async {
      await verse.act('PUT', 'club', {'action': action, 'value': value});
    }

    return SandPart('Academy and scouting', [
      Text('Next intake in season ${academy.nextIntake}.', style: sandText),
      SandMore('Scouting focus', [
        for (final (id, label) in [
          ('balanced', 'Balanced'),
          ('batter', 'Batters'),
          ('keeper', 'Wicketkeepers'),
          ('pace', 'Pace bowlers'),
          ('spin', 'Spin bowlers'),
          ('all-rounder', 'All-rounders'),
        ])
          Go(academy.focus == id ? '$label · current' : label, academy.focus == id ? null : () => send('scout', id), primary: false),
      ]),
      if (!academy.canPromote) Text('Promote prospects between seasons, before joining the queue.', style: sandText),
      if (academy.prospects.isEmpty) Text('No academy prospects are available.', style: sandText),
      for (final prospect in academy.prospects) ...[
        SandRow(
          prospect.player.name,
          about: '${roleText(prospect.player)} · Age ${prospect.player.age} · Season ${prospect.intake} intake',
          onTap: () => showPlayer(context, prospect.player),
          last: true,
        ),
        Text('${shortMoney(prospect.wage)} per season on a four-season contract', style: sandText),
        if (prospect.j['report'] case final Json report)
          SandMore('Scouting report', [
            Text(
              'Ability ${report['ability']} · Potential ${report['potentialLow']}–${report['potentialHigh']} · ${report['confidence']}',
              style: sandText,
            ),
            Text('Strength · ${report['strength']}. Develop · ${report['develop']}.', style: sandText),
          ], name: prospect.player.id),
        Go('Promote', academy.canPromote ? () => send('promote', prospect.player.id) : null, primary: false),
        Go('Release prospect', () async {
          if (await confirm(
            context,
            title: 'Release ${prospect.player.name}?',
            body: 'This removes the player from your academy.',
            yes: 'Release',
          )) {
            await send('release-prospect', prospect.player.id);
          }
        }, primary: false),
        const SizedBox(height: 10),
      ],
    ]);
  }
}
