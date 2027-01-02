/// Short match plans for each Immortal region, shared by scouting and match preparation.
library;

import 'package:material_ui/material_ui.dart';

import 'immortal_playbook_data.dart';
import 'scene.dart';
import 'theme.dart';
import 'widgets.dart';

const _title = 'Manager’s playbook';
const _icon = Icon(Icons.menu_book_outlined);
const _phases = ['Powerplay', 'Middle overs', 'Death overs'];

class RegionPlaybook extends StatelessWidget {
  const RegionPlaybook(this.region, {required this.dominion, this.featured = false, super.key});
  final String region;
  final bool dominion;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final guide = immortalPlaybooks[region];
    if (guide == null) return const SizedBox.shrink();
    final details = SandMore(
      featured ? 'Regional tactics' : _title,
      [_Tactics(guide, dominion: dominion, featured: featured)],
      name: 'playbook $region $dominion',
      about: guide.plan,
      lead: _icon,
      last: true,
    );
    if (!featured) return SandCard([details]);
    return SandPart(_title, [
      Text('Who to recruit', style: bold),
      const SizedBox(height: 4),
      _RecruitProfiles(guide.squad),
      const SizedBox(height: 8),
      details,
    ]);
  }
}

class _RecruitProfiles extends StatelessWidget {
  const _RecruitProfiles(this.profiles);
  final List<String> profiles;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 4,
    children: [
      for (final profile in profiles)
        Row(
          spacing: 8,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: Text('•', style: sandText)),
            Expanded(child: Text(profile, style: sandText)),
          ],
        ),
    ],
  );
}

/// A header action stays available while recruitment tabs or the team sheet change.
Widget? playbookAction({required bool immortal, required String? region, required bool dominion}) {
  final guide = immortal ? immortalPlaybooks[region] : null;
  if (guide == null) return null;
  return Builder(
    builder: (context) => IconButton(tooltip: _title, icon: _icon, onPressed: () => _open(context, guide, dominion)),
  );
}

class RegionalPlaybooks extends StatelessWidget {
  const RegionalPlaybooks(this.regions, {required this.dominion, super.key});
  final List<({String id, String name})> regions;
  final bool dominion;

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final region in regions)
        if (immortalPlaybooks.containsKey(region.id)) region,
    ];
    if (shown.isEmpty) return const SizedBox.shrink();
    return SandCard([
      SandMore(
        'Regional playbooks',
        [
          for (final region in shown)
            SandRow(
              region.name,
              last: region == shown.last,
              onTap: () => _open(context, immortalPlaybooks[region.id]!, dominion, region.name),
            ),
        ],
        lead: _icon,
        last: true,
      ),
    ]);
  }
}

void _open(BuildContext context, ImmortalPlaybook guide, bool dominion, [String? region]) => open<void>(
  context,
  ScenePage(
    title: _title,
    about: region,
    body: SandList('immortal playbook', [
      SandPart(guide.plan, [_Tactics(guide, dominion: dominion)]),
    ]),
  ),
).ignore();

class _Tactics extends StatelessWidget {
  const _Tactics(this.guide, {required this.dominion, this.featured = false});
  final ImmortalPlaybook guide;
  final bool dominion;
  final bool featured;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 12,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (!featured) ...[Text('Who to recruit', style: bold), _RecruitProfiles(guide.squad)],
      Text(
        'v pace and v spin show how a batter handles each bowling type. Control is bowling accuracy. Threat is wicket-taking ability.',
        style: sandText,
      ),
      _note('At the toss', guide.toss),
      _note('Power Surge', guide.surge),
      if ((dominion ? guide.dominion : guide.conquest) case final tip?) _note(dominion ? 'Dominion' : 'Conquest', tip),
      for (final (i, phase) in guide.phases.indexed)
        SandCard([
          Text(_phases[i], style: big(18)),
          const SizedBox(height: 6),
          _note('Bat', phase.bat),
          const SizedBox(height: 6),
          _note('Bowl', phase.bowl),
        ]),
      Text(
        'In Tactics, choose Pace-off to bowl slower. To mix your pace, switch between Their own and Pace-off when you can edit Tactics.',
        style: sandText,
      ),
      _note(
        'Impact Player',
        '${guide.impactFor(dominion: dominion)} Nominate reserves in Match preview. Use your one swap for someone who has finished batting and has no bowling left to offer.',
      ),
      _note('Change the plan', guide.adjust),
      if (featured)
        Text(
          'Use Next batter after a wicket and Next bowler between overs when available. Each bowler can bowl up to four overs in a full T20.',
          style: sandText,
        ),
      _note('Against the champion', guide.champion),
    ],
  );

  Widget _note(String label, String advice) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 2,
    children: [
      Text(label, style: bold),
      Text(advice, style: sandText),
    ],
  );
}
