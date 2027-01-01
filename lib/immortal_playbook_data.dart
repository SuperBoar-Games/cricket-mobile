/// The regional match plans also shown in cricket-web.
library;

class ImmortalPlaybook {
  const ImmortalPlaybook({
    required this.plan,
    required this.squad,
    required this.toss,
    required this.phases,
    required this.adjust,
    required this.champion,
    this.conquest,
    this.dominion,
  });
  final String plan, squad, toss, adjust, champion;
  final List<({String bat, String bowl})> phases;
  final String? conquest, dominion;
}

const immortalPlaybooks = <String, ImmortalPlaybook>{
  'suryagarh': ImmortalPlaybook(
    plan: "Use Attack with wickets in hand. Save two seamers for the finish.",
    squad: "Pick a fast-scoring opener, a spin hitter and two reliable death bowlers.",
    toss: "Bat first if the pitch is dry and likely to slow. Chase if heavy dew is forecast.",
    adjust: "At 45/3 after six, rebuild on Balanced before attacking again.",
    champion: "Use Protect boundaries against a set Royals batter. Switch to Attack when you need a wicket.",
    phases: [
      (
        bat: "Start Balanced. Switch to Attack if both openers are still in and scoring freely.",
        bowl: "Start with Hard length. Try Powerplay defensive if boundaries are coming too easily.",
      ),
      (
        bat: "Use Attack against a bowler with lower Control while an established batter is in.",
        bowl: "Pace off on a dry pitch. Use Middle overs spread if boundaries are the main threat.",
      ),
      (
        bat: "Use Next batter to bring in a finisher if a wicket falls and the rate is climbing.",
        bowl: "Save two trusted seamers. Pick Attack with Yorker field if you need wickets.",
      ),
    ],
  ),
  'haritpur': ImmortalPlaybook(
    plan: "Win the new-ball spell.",
    squad: "Pick two swing bowlers and an opener with strong defence.",
    toss: "Bowl first if the pitch is green and damp. Give your swing bowlers first use of it.",
    adjust: "If edges stop coming in the powerplay, switch from New ball attack to Powerplay defensive.",
    champion: "Use Balanced against the Hunters’ opening pair. Save Attack for their change bowlers.",
    phases: [
      (
        bat: "Start Balanced against the Hunters’ swing bowlers.",
        bowl: "Open with your best Swing bowler and New ball attack while the ball moves.",
      ),
      (
        bat: "Switch to Attack against a bowler with lower Control once the swing fades.",
        bowl: "Switch to Hard length when swing fades. Mix your pace if batters settle.",
      ),
      (
        bat: "Use Attack before their best quicks return if the rate is climbing and wickets remain.",
        bowl: "Save your best Control seamer. Use Wide line with Wide line field when defending a lead.",
      ),
    ],
  ),
  'rudrakot': ImmortalPlaybook(
    plan: "Ride the bounce. Attack the change bowlers.",
    squad: "Pick a top order comfortable against pace, plus a hard-length seamer and a death specialist.",
    toss: "Bowl first on a damp pitch. If it is firm, bat first if your openers handle bounce well.",
    adjust: "If you lose wickets to high pace, go back to Balanced until the quicks finish their spell.",
    champion: "Pick openers with high v pace. Use Attack against the Warriors’ change bowlers.",
    phases: [
      (
        bat: "Start Balanced on the bouncy strip. Switch to Rotate if two wickets fall early and the rate is manageable.",
        bowl: "Use Hard length with Powerplay balanced.",
      ),
      (
        bat: "Switch to Attack while their quickest bowlers are out of the attack.",
        bowl: "Mix your pace if their batters settle and the surface still grips.",
      ),
      (
        bat: "Use Next batter to bring in a finisher at the next wicket if the rate climbs.",
        bowl: "Pick Attack with Yorker field when you need wickets. Use Hard length if the yorkers are getting hit.",
      ),
    ],
  ),
  'mayavan': ImmortalPlaybook(
    plan: "Score before the spinners settle.",
    squad: "Pick two different spin styles, two good players of spin and a seamer for dew.",
    toss: "Bat first if the pitch is likely to turn more later. Bowl first if heavy dew is forecast, while your spinners can still grip the ball.",
    adjust: "At the next wicket, use Next batter to bring in your best v spin player if the Mystics are still bowling spin.",
    champion: "Use Balanced against their best spinner. Switch to Attack against a weaker bowler when wickets remain.",
    phases: [
      (
        bat: "Use Attack with wickets in hand while the field is up.",
        bowl: "Use Next bowler to bring on a spinner if the ball grips and the opener struggles against spin.",
      ),
      (
        bat: "Use Rotate if spin is stalling the chase and the rate is manageable. Use Next batter to bring in a high v spin batter.",
        bowl: "Use Choke with Squeeze if you want to cut off singles.",
      ),
      (
        bat: "If Power Surge is available, take it with a set pair against a bowler with lower Control.",
        bowl: "Pace off if the pitch grips. If dew sets in, use Next bowler to bring back a high Control seamer.",
      ),
    ],
  ),
  'neelapur': ImmortalPlaybook(
    plan: "Keep the chase in reach. Plan for a wet ball.",
    squad: "Pick an innings builder, a finisher and a seamer who can control a damp ball.",
    toss: "Bowl first if heavy dew is forecast. Their bowlers will have a harder time gripping the ball when you chase.",
    adjust: "Save an over from your best Control seamer. If Impact Player is available and dew sets in, bring on an accurate seamer.",
    champion: "Use New ball attack if the ball moves. Take wickets before dew helps the Mariners chase.",
    conquest: "In the draft, get a finisher and a death bowler before a second similar opener.",
    phases: [
      (
        bat: "Set Balanced if the ball is moving. Switch to Attack once both openers are scoring freely.",
        bowl: "Open with your best Swing bowler when the ball is moving.",
      ),
      (
        bat: "At halfway, use Attack against a weaker bowler if the required rate is rising and wickets remain.",
        bowl: "Use spin while it grips. Use Next bowler to bring on a seamer if dew sets in.",
      ),
      (
        bat: "Need 14 an over with seven wickets left? Use Attack. Need eight with two left? Use Balanced.",
        bowl: "Save your most accurate seamer. Mix your pace only while the ball is dry enough to grip.",
      ),
    ],
  ),
  'veerabad': ImmortalPlaybook(
    plan: "Cover every phase. Save your best closing overs.",
    squad: "Pick a steady top order, a finisher and bowlers for all three phases.",
    toss: "If the pitch looks good for batting and little dew is expected, bat first. If heavy dew is forecast, bowl first while the ball is dry.",
    adjust: "At the bowling timeout, edit Bowling order if your best seamer has unused overs.",
    champion: "Use Attack against a lower Control bowler. Keep your best death bowler for the Titans’ finishers.",
    conquest: "Balanced early. Attack in the middle once set, then attack at the death.",
    dominion: "Attack early with wickets in hand. Balanced in the middle. Attack again at the death.",
    phases: [
      (
        bat: "Follow the mode plan. If two wickets fall early, use Balanced until the new batter settles.",
        bowl: "Pick your new-ball pair for the strip. Hold back two closing overs.",
      ),
      (
        bat: "If enabled and batting first, consider Power Surge in overs 13–14 with a set pair.",
        bowl: "Use a spinner if the pitch grips. Mix your pace if batters settle.",
      ),
      (
        bat: "Use Attack if wickets remain and you need quick runs.",
        bowl: "Use Next bowler to bring back a specialist. Pick Protect boundaries if defending a lead.",
      ),
    ],
  ),
  'himadri': ImmortalPlaybook(
    plan: "Pick for seam. Make the top order earn its runs.",
    squad: "Pick two seam specialists, a batter with strong defence and a reliable death bowler.",
    toss: "Bowl first if the pitch is cool, green and damp. If it has dried, judge the bounce and how well your openers handle seam.",
    adjust: "As seam movement fades, switch to Middle overs spread. Mix your pace against a set batter.",
    champion: "Stay Balanced against the Guardians’ best seamers. Use Attack when a lower Control bowler comes on.",
    conquest: "Draft your new-ball and death bowlers before adding another batter for the same slot.",
    phases: [
      (
        bat: "Open with high Defence and v pace. Start Balanced.",
        bowl: "Open with your best Seam bowler and New ball attack while edges are coming.",
      ),
      (
        bat: "Use Rotate if seam is still beating the bat and the required rate is manageable.",
        bowl: "Use Next bowler to bring a high Threat seamer back against a new batter, if you have overs saved for the finish.",
      ),
      (
        bat: "Use Next batter to bring in a finisher if the rate climbs and a wicket falls.",
        bowl: "Use your highest Control seamer. Choose Wide line with Wide line field to contain runs.",
      ),
    ],
  ),
  'agnipath': ImmortalPlaybook(
    plan: "Use spin and Pace off while the surface grips.",
    squad: "Pick a wicket-taking spinner and two seamers. Look for high Variations for slower balls and cutters that grip on dry pitches. Look for high Control for accuracy in the final overs, especially with a wet ball.",
    toss: "Bat first on a dry pitch that may get slower. Chase if heavy dew is likely to make the ball skid on.",
    adjust: "Mix your pace if batters start waiting for the slower ball.",
    champion: "Use Rotate against slower balls while the required rate is manageable. Switch to Attack against a weaker bowler before the rate gets away.",
    phases: [
      (
        bat: "Start Balanced if the ball is holding up. Use Attack once the openers are scoring freely.",
        bowl: "Open with a seamer. Use Next bowler to try spin if the ball is already gripping.",
      ),
      (
        bat: "Stay Balanced against their best spinner. Switch to Attack when a bowler with lower Control comes on and a batter is already scoring freely.",
        bowl: "Use Pace-off with a high Variations seamer. Use Squeeze with spin if you want to stop singles.",
      ),
      (
        bat: "Use Power Surge if it is available and an established batter is in.",
        bowl: "Pace off if the ball holds up. Switch to Their own with a high Control seamer if the ball skids on.",
      ),
    ],
  ),
};
