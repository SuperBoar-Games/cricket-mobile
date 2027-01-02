/// The regional match plans also shown in cricket-web.
library;

class ImmortalPlaybook {
  const ImmortalPlaybook({
    required this.plan,
    required this.squad,
    required this.toss,
    required this.surge,
    required this.impact,
    this.dominionImpact,
    required this.phases,
    required this.adjust,
    required this.champion,
    this.conquest,
    this.dominion,
  });
  final String plan, toss, surge, impact, adjust, champion;
  final List<String> squad;
  final List<({String bat, String bowl})> phases;
  final String? conquest, dominion, dominionImpact;

  String impactFor({required bool dominion}) => dominion ? (dominionImpact ?? impact) : impact;
}

const immortalPlaybooks = <String, ImmortalPlaybook>{
  'suryagarh': ImmortalPlaybook(
    plan: "Build an opening stand and keep wickets for the finish.",
    squad: [
      "Opener with high Timing and Power.",
      "Middle-order batter with high v spin.",
      "Two high-Control pace bowlers for the final overs.",
    ],
    toss: "Consider batting first on a dry strip. If heavy dew is forecast for the chase, consider bowling first.",
    surge: "Try 11–12 batting first if a batter is set. Use 5–6 when chasing.",
    impact: "Keep the swap in reserve. Plan your finishers and high-Control death overs in the XI.",
    dominionImpact: "If the chase needs ten an over or more late on and you still have wickets in hand, bring in a high-Power hitter for a dismissed batter.",
    adjust: "At 45/3 after six, give the new pair time on Balanced.",
    champion: "Against the Royals, use Control to choose who bowls the last overs.",
    conquest: "If the openers are still together and scoring freely at a break, switch to Attack. Keep Balanced if wickets go early.",
    dominion: "If a wicket falls late and you need quick runs, use Next batter for your best available finisher.",
    phases: [
      (bat: "Start Balanced while your openers get in.", bowl: "Let your new-ball pair use Their own. Start with the default field."),
      (bat: "Keep Balanced against their most accurate bowler.", bowl: "Keep Their own as your starting plan."),
      (bat: "Keep your best finisher ready if the required rate climbs.", bowl: "Keep overs from two high Control seamers for the finish."),
    ],
  ),
  'haritpur': ImmortalPlaybook(
    plan: "Make the most of the new ball and leave overs for the finish.",
    squad: [
      "Opener with high Defence and v pace.",
      "Two new-ball seamers with high Swing.",
      "High-Control pace bowler for the final overs.",
    ],
    toss: "Consider bowling first if the strip is damp and you have a strong Swing pair.",
    surge: "Use 5–6. Stay Balanced if the new ball is still swinging.",
    impact: "Start your best Swing bowlers on a damp pitch. Keep the swap in reserve if your XI already covers the new ball.",
    adjust: "If the ball stops moving, look at the next bowler and the match situation before changing the field.",
    champion: "Keep wickets through the Hunters’ opening spell so you have options against their change bowlers.",
    conquest: "Set Bowling order before the toss. Give your swing bowlers the new ball and reserve your best Control overs for the end.",
    dominion: "Keep the default Bowling order and start Balanced. Watch the new-ball spell before making changes.",
    phases: [
      (bat: "Start Balanced against the Hunters’ swing pair.", bowl: "Start with a high Swing seamer on Their own."),
      (
        bat: "Use a break to review the rate and wickets in hand.",
        bowl: "Give the change bowlers a spell before using up your closing overs.",
      ),
      (bat: "Keep a finisher ready if the chase is getting away.", bowl: "Leave overs for your high Control seamer."),
    ],
  ),
  'rudrakot': ImmortalPlaybook(
    plan: "Get through the quickest spell with wickets in hand.",
    squad: [
      "Top-order batters with high v pace.",
      "Fast bowler with high Pace and Threat.",
      "Pace bowler with high Control and Variations for the final overs.",
    ],
    toss: "On a damp strip, consider bowling first with your quicks. On firm ground, back openers with high v pace.",
    surge: "Use 5–6. Stay Balanced if the quicks are getting steep bounce.",
    impact: "If the quicks take two early wickets, consider bringing in a batter with high v pace and Defence for someone already out.",
    dominionImpact: "Start batters with high v pace and Defence. After early wickets, look to the batters still available in your XI.",
    adjust: "If high pace costs early wickets, use Balanced while the new pair settles.",
    champion: "Put your strongest v pace batters near the top against the Warriors.",
    phases: [
      (bat: "Start Balanced while you judge the bounce.", bowl: "Start with Their own and the default field."),
      (
        bat: "Check whether the best quicks still have overs left before raising intent.",
        bowl: "Watch how much carry your seamers are getting before changing length.",
      ),
      (bat: "Use the required rate and wickets left to decide whether to Attack.", bowl: "Keep a reliable seamer available to close."),
    ],
  ),
  'mayavan': ImmortalPlaybook(
    plan: "Keep your best players of spin available through the middle.",
    squad: [
      "Top-order batters with high v spin and v pace.",
      "Off spin with high Control and leg spin with high Turn and Threat.",
      "High-Control pace bowler for the final overs.",
    ],
    toss: "Consider batting first if the pitch is dry and likely to break up. With heavy dew forecast, consider bowling before the ball gets wet.",
    surge: "Use 5–6 to score before the main spin spell.",
    impact: "Against spin in the middle overs of a chase, swap out a dismissed batter if your reserve has clearly higher v spin than the next batter due in.",
    adjust: "After a wicket, check who is bowling before changing the batting order.",
    champion: "Against the Mystics, put a high v spin batter in the top order.",
    conquest: "Save overs from a high Control seamer for the finish if dew makes the ball hard to grip.",
    dominion: "Set your batting order before the match. Keep it through the middle overs when the opposition brings on spin.",
    phases: [
      (bat: "Start Balanced and use the field restrictions to build a stand.", bowl: "Let your opening bowlers use Their own."),
      (
        bat: "Stay Balanced against their best spinner. At a break, consider Attack if a lower-Control bowler is on and you have wickets left.",
        bowl: "Start with the default field and Their own. Judge turn before making a change.",
      ),
      (
        bat: "If the required rate climbs and you have wickets left, use Attack.",
        bowl: "Use an accurate seamer if the ball is too wet for spin.",
      ),
    ],
  ),
  'neelapur': ImmortalPlaybook(
    plan: "Save an accurate seamer for the wet ball.",
    squad: ["Chase anchor with high Timing and Rotation.", "Finisher with high Power.", "Seamer with high Control for the wet ball."],
    toss: "Consider chasing if heavy dew is forecast for the second innings. Give your spinners first use of a dry ball.",
    surge: "Use 5–6 batting first. In a chase, consider 11–12 if a batter is set and the rate is rising.",
    impact: "If dew is forecast, save overs from a high-Control seamer already in your XI. Keep the swap in reserve.",
    adjust: "If dew sets in, check which of your Control seamers still has overs left.",
    champion: "Against the Mariners, keep your best new-ball bowler available and save another for the finish.",
    conquest: "Set Bowling order so your best Control seamer still has overs at the death.",
    dominion: "Keep the default Bowling order. At a batting timeout, check the required rate and wickets left before changing intent.",
    phases: [
      (bat: "Keep Balanced while the ball moves.", bowl: "Start with your best Swing bowler when the ball is moving."),
      (
        bat: "Keep your batting order and reassess the chase at a break.",
        bowl: "Use spin while it grips. Keep a seamer available if dew builds.",
      ),
      (
        bat: "At eight an over with two wickets left, Balanced is a sensible starting point.",
        bowl: "Give your most accurate seamer the closing overs.",
      ),
    ],
  ),
  'veerabad': ImmortalPlaybook(
    plan: "Give your bowlers a clear job in each phase.",
    squad: [
      "Top-order batter with high Defence and a finisher with high Power.",
      "All-rounder with high Rotation and Control.",
      "New-ball seamer with high Swing and a spinner with high Turn.",
    ],
    toss: "On an even strip, choose the innings that suits your XI. Consider chasing if heavy dew is forecast.",
    surge: "Use 5–6, especially when chasing. Take the extra scoring chance early.",
    impact: "If the chase slows, use the options already in your XI. Save the swap when you can still reach the target by rotating strike.",
    dominionImpact: "Late in a steep chase, consider a reserve with clearly higher Power than the next batter due in. Swap them in for someone already out.",
    adjust: "At a bowling timeout, check which of your closing bowlers still has overs.",
    champion: "Keep a high Control seamer available for the Titans’ finishers.",
    conquest: "Set Bowling order before the match. Assign the closing overs first, then fill the new-ball and middle spells.",
    dominion: "Start Balanced. Review your batting intent at a break if the required rate starts to climb.",
    phases: [
      (bat: "Start Balanced and give the new pair a chance if two wickets fall.", bowl: "Pick your new-ball pair for the strip."),
      (
        bat: "Keep Balanced against their best bowler and reassess the rate at a break.",
        bowl: "Use Their own and the default field while judging grip and matchups.",
      ),
      (bat: "Make the rate and wickets in hand your cue for using Attack.", bowl: "Keep your best closing bowler available."),
    ],
  ),
  'himadri': ImmortalPlaybook(
    plan: "Protect the opening stand and pick bowlers for seam.",
    squad: [
      "Opener with high Defence and v pace.",
      "Two new-ball seamers with high Seam and Threat.",
      "High-Control pace bowler for the final overs.",
    ],
    toss: "Consider bowling first if the green strip is damp and you can open with two strong Seam bowlers.",
    surge: "Use 5–6. If seam has cost early wickets, let the new pair settle on Balanced.",
    impact: "If seam takes two early wickets in a chase, consider replacing a dismissed batter with someone high in Defence and v pace.",
    dominionImpact: "After two early wickets to seam in a chase, use the swap only if your reserve has clearly better Defence and v pace than the next batter due in.",
    adjust: "If the first spell is doing a lot, let the new pair settle before taking more risks.",
    champion: "Stay patient against the Guardians’ best seamers. Watch for the change bowler’s first over.",
    conquest:
        "Start Balanced. If you set Bowling order, open with your best seamers and keep your most accurate pair for the last four overs.",
    dominion: "Use Bowling order to give your best Seam bowlers the new ball and an accurate seamer the final overs. Start on Their own.",
    phases: [
      (bat: "Open with high Defence and v pace. Start Balanced.", bowl: "Open with your best Seam bowler on Their own."),
      (
        bat: "Stay Balanced while the ball is moving; reassess when the change bowlers come on.",
        bowl: "Keep the default field as your starting point.",
      ),
      (bat: "If the required rate rises, check wickets in hand before using Attack.", bowl: "Keep a high Control seamer for the finish."),
    ],
  ),
  'agnipath': ImmortalPlaybook(
    plan: "Check the grip before changing your bowling plan.",
    squad: [
      "Spinner with high Turn and Threat.",
      "Seamer with high Variations for cutters and slower balls.",
      "Second seamer with high Control for the finish.",
    ],
    toss: "Consider batting first if the pitch is dry and slow. Heavy dew can make chasing easier.",
    surge: "Use 5–6 in a chase. Batting first, consider 14–15 if a batter is set.",
    impact: "Use a high-Variations seamer already in your XI. Try Pace-off if slower balls are gripping on the dry pitch.",
    adjust: "If dew makes the ball skid, use a high Control seamer and Their own.",
    champion: "Against the champion’s slower balls, keep your strongest player of spin available for the middle overs.",
    conquest: "If the dry strip still grips, try Pace-off with a high Variations seamer. Review it if the ball starts to skid on.",
    dominion: "Start with Their own and the default field. Watch how the ball comes on before you change either.",
    phases: [
      (bat: "Start Balanced while your openers judge the pace.", bowl: "Open with a seamer on Their own and the default field."),
      (bat: "Keep wickets in hand against their best spinner.", bowl: "Keep the default field as your starting point."),
      (bat: "Use Attack if a batter is set and you need to lift the rate.", bowl: "Use a high Control seamer if the ball is skidding on."),
    ],
  ),
};
