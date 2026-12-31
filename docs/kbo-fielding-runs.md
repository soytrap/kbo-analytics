# Estimated fielding runs for KBO players: plan and MLB test

Written December 29, 2026, and tested on MLB the same day ([result](#result-of-the-mlb-test-december-29-2026)): outfield
range, double plays and catchers passed, infield range failed. For the KBO, only the catchers of 2026 have been calculated
([result](#result-kbo-catchers-2026-december-30-2026), [article](https://soytrap.github.io/kbo-analytics/kbo-catchers-2026.html)).

## The question

How many runs did each KBO fielder save or cost the team? In MLB, Statcast answers that with
[Fielding Run Value](https://baseballsavant.mlb.com/leaderboard/fielding-run-value) (FRV). Can the same thing be
calculated for the KBO?

## Not exactly, because the tracking data isn't public

FRV adds up what a player did in each part of fielding, in runs:

| Part | Runs | Needs | KBO |
|---|---|---|---|
| Range, infield | 0.75 per out above average | where each ball went and where the fielder stood | estimate from assists |
| Range, outfield | 0.9 per out above average | the same | rough estimate from putouts |
| Double plays | 0.4 each | tracking | rough estimate from double plays |
| Catcher throwing | 0.65 per steal prevented | tracking | estimate from steals and caught stealing |
| Catcher blocking | 0.25 per block | pitch tracking | rough estimate from passed balls |
| Catcher framing | 0.125 per strike | pitch tracking | leave out: the KBO's strike zone has been automated since 2024 |
| Outfield arm | 1 per run | tracking | leave out: assists miss the runners who don't try |
| Infield arm | 1 per run | tracking | leave out: tiny, at most 1.3 runs a season for any regular |
| First-base receiving | 0.75 per out | throw tracking | leave out |

No public tracking of throws, batted balls or fielders was found for the KBO; pitch tracking is public in practice (found
December 30, 2026). The league has its own zone rating, KUZR, made with Sports2i for the KBO fielding awards, but only award
points are published, not the ratings.

So the result will be an estimate from box scores. It should be called **estimated fielding runs**, not FRV or OAA.

## How good could it be?

The most useful test found is
[one fan site's comparison](https://npbstats.com/%E5%AE%88%E5%82%99%E6%8C%87%E6%A8%99%E3%81%AE%E4%BF%A1%E9%A0%BC%E5%BA%A6/)
of box-score measures with Statcast's Outs Above Average, for MLB teams by position, 2016–2022. Its best box-score
measure correlated at about 0.6 for shortstop, third base and center field, 0.5 for second base, right field and first
base, and 0.4 for left field. Single players will do worse than whole teams. No test on KBO data was found.

Expect "probably above or below average" for a full season at shortstop and third base, less elsewhere, and nothing useful
for left field or first-base range.

*(That was the expectation before the test. It was wrong about left field, which passed, and about shortstop and third base,
which didn't.)*

## Method to test

1. **Range.** Give each position its usual share of the hits a team allowed, adjusted for how many ground balls and fly
   balls its pitchers gave up. Compare the plays a fielder made with the plays an average fielder would have made on the
   same number of chances. Plays are assists at shortstop and third base, assists minus double plays at second base, and
   putouts in the outfield. Plain range factor (plays per inning) isn't good enough: it tested worst or nearly worst.
2. **Double plays, catcher throwing, catcher blocking.** Compare with the league rate, times the run values above.
3. **Shrink toward average.** The fewer innings, and the weaker the position's test result, the harder the pull. Hide
   players with too few innings to say anything.

## The MLB test: rules set before looking (December 29, 2026)

These were written before any real FRV was loaded.

- **Real numbers:** Savant's FRV table, 2018-2025, one row per player, season and position. Range runs are compared with
  estimated range runs, double-play runs with estimated double-play runs, and catcher throwing and blocking with theirs.
  Framing, outfield arm and first-base receiving are left out.
- **Inputs allowed:** only what the KBO also publishes. For each fielder: innings, putouts, assists, errors, double plays,
  passed balls, steals and caught stealing. For each team: batters faced, hits, home runs, walks, hit batters, strikeouts,
  and its pitchers' ground outs and air outs.
- **Who counts:** players with 500 or more innings at the position that season. Fewer innings are reported but not judged.
- **Four ways to estimate range**, all measured in plays above an average fielder:
  1. *balls in play*: the position's usual share of the balls put in play against the team;
  2. *hits shared*: the plays a fielder made, against those plays plus the position's usual share of the hits the team allowed;
  3. *hits shared, adjusted*: the same, with that share moved halfway toward the team's own mix of ground outs and air outs;
  4. *regression*: the plays a team's position usually makes, given its balls in play and its mix of ground and air outs.
- **Choosing and testing:** 2018-2021 choose the best way for each position. 2022-2025 test it, once.
- **Pass mark, for each position:** on the test seasons, a correlation with the real number of at least **0.40**, and higher
  than both simple rivals (fielding percentage, and range factor). A position that misses either is dropped from any KBO
  ranking, or shown only as unreliable.

Details added the same day, still before any real FRV was loaded, after an independent review of the code:

- **First base** is tested too, counting assists as its plays.
- **The regression's ground-ball effect** is fitted on 2018-2021 team totals only.
- **The rivals:** each is tried as printed and as plays above average over the player's innings, and the better version
  counts. The same pass mark, rivals included, applies to double plays and to catcher throwing and blocking.
- **Players under 500 innings:** those with 100 to 499 are shown beside the result, not judged.
- **Intervals** redraw players, not seasons, because one player's seasons aren't separate evidence.
- **The test stops** if the file's innings aren't innings at that position, if a player is split by team, or if more than 2%
  of the regulars find no match or have no run value.

These rules entered git's history together with the results, so nothing outside this document shows they came first.

## Known limits, listed before the test

The method isn't adjusted for these, because the rules were already set. They belong beside any result.

- **A pass is weak evidence.** Each position has about 100 to 130 test seasons from about 60 players (catchers 158, from 73). A method whose true
  correlation is 0.35 would still reach 0.40 more than a quarter of the time. In the outfield, the estimate is also a close
  relative of range factor, so beating it by a little means little.
- **Ballparks.** Nothing adjusts for the park. Colorado's right field comes out last of 30 teams by every method, and its
  shortstops 27th and 29th in the two methods built on hits allowed. The KBO's parks differ too.
- **Left-handed pitching.** A staff with more left-handers sends more chances to some positions and fewer to others.
- **A good infielder's work is partly hidden.** The extra ground outs make the pitching staff look more ground-ball heavy,
  which raises what's expected of that infielder in the two methods that use that mix.
- **The choosing seasons are really three.** Almost nobody reached 500 innings in the short 2020 season. They also come
  before MLB limited infield shifts in 2023.
- **Balls two fielders could reach** count for whoever takes them, so a busy neighbor lowers a player's number.
- **Catcher blocking** sees passed balls only. Most missed blocks are scored as wild pitches.
- **First base** counts assists only, so ground balls the first baseman takes to the bag unassisted are missed.
- **Left, center and right field** are tested separately. If the KBO's pages don't separate them, this test doesn't cover a
  combined outfield.

## Result of the MLB test (December 29, 2026)

All 1,711 regular player-seasons of 2018-2025 were matched to real FRV. The test ran once by the rules above. Two independent
recalculations gave the same numbers, passes and fails.

r is the correlation with real FRV on 2022-2025, with a 90% interval.

| Part | r | Fielding percentage | Range factor | Result |
|---|---|---|---|---|
| First base range | 0.14 (-0.04 to 0.33) | 0.30 | 0.11 | Fail |
| Second base range | 0.39 (0.22 to 0.53) | 0.45 | 0.34 | Fail |
| Third base range | 0.45 (0.26 to 0.61) | 0.55 | 0.60 | Fail |
| Shortstop range | 0.24 (0.11 to 0.37) | 0.49 | 0.11 | Fail |
| Left field range | 0.51 (0.37 to 0.62) | 0.23 | 0.45 | **Pass** |
| Center field range | 0.43 (0.32 to 0.53) | 0.12 | 0.36 | **Pass** |
| Right field range | 0.54 (0.38 to 0.66) | 0.02 | 0.50 | **Pass** |
| Second base double plays | 0.50 (0.41 to 0.58) | 0.04 | 0.10 | **Pass** |
| Third base double plays | 0.60 (0.52 to 0.68) | 0.11 | 0.21 | **Pass** |
| Shortstop double plays | 0.49 (0.36 to 0.59) | 0.24 | 0.17 | **Pass** |
| Catcher throwing | 0.81 (0.75 to 0.86) | 0.13 | 0.09 | **Pass** |
| Catcher blocking | 0.50 (0.35 to 0.62) | 0.06 | 0.18 | **Pass** |

Each rival is the better of its two versions. At all four infield positions the better "fielding percentage" was the count of
errors avoided.

**What the passes are worth:**

- **Catcher throwing** is the strong one. It clearly beats even plain caught-stealing percentage (0.81 against 0.73).
- **Outfield range** passed, but its lead over range factor could be chance at each position (0.04 to 0.06). About 8 in 10 of
  the top quarter by the estimate were really above the middle regular at their position. That supports "probably above
  average", not a fine ranking.
- **Double plays** do about as well as counting double plays per inning, and they're worth little: the real numbers mostly
  sit within 1.5 runs of average.
- **Catcher blocking** is a weak pass. It does no better than passed balls per inning, and without its three most helpful
  player-seasons r is 0.38.

**How far off it is, in runs.** Once scaled, the range estimate typically misses by 4 to 5 runs in the outfield. Calling
every fielder average for the position misses by only 0.4 to 0.7 more. So a KBO number needs a wide range beside it.

**Why the infield failed.** The method counts assists and ignores errors, and real infield range goes with errors avoided at
every position. That's the clearest cause found, but it was found after seeing the result. Adding errors avoided would have
given 0.31, 0.56, 0.60 and 0.46 from first base to shortstop. The 2022-2025 seasons can't fairly test that version, because
they suggested it. The regression method would also have passed at second base (0.47), but the rule had chosen another one.

**One thing was changed after the first run.** The size of a typical miss was measured against zero, but Savant compares
center fielders with all outfielders, so an average one gets about +5 runs a season. Misses are now measured from the
average at the position. No correlation, pass or fail depends on it.

**For the KBO this means:**

- **Can be shown,** with wide ranges and marked as tested on MLB only: outfield range for regulars, if the KBO separates the
  three positions; catcher throwing; and double plays and blocking as small columns.
- **Can't be shown:** an infield range number, an infield total or an infield ranking.
- **Don't call it FRV or OAA,** and don't compare runs across left, center and right field.

## Rules for the KBO's catchers: set before looking (December 30, 2026)

These were written before any KBO fielding number was entered.

**Why catchers first.** On the MLB test seasons, one season was enough for a clear verdict (an 80% range entirely above or
below average) this often:

| Part | Clear verdicts | Of those, on the right side |
|---|---|---|
| Catcher throwing | 31% of regulars | 96% |
| Catcher blocking | 5% | 75% |
| Outfield range | 0% in left, 6% in center, 2% in right | all |
| Double plays | 3% at second, 9% at third, 0% at shortstop | nearly all |

So one KBO season says something about catchers and almost nothing about single outfielders. Catchers also need only the
catchers' rows and one team table, while outfield range needs every fielder and every pitcher of all ten teams.

- **Season:** 2026, every catcher on the KBO's fielding page.
- **Throwing:** runs = 0.65 x (runners caught - the league's caught-stealing rate x runners who tried), then times the factor
  from the MLB test: 0.67 for regulars, 0.64 for part-time catchers. The league rate counts every catcher
  who recorded an out.
- **One catcher, one line.** A catcher who changed teams is added together first, as in the MLB test. If one name is on two
  teams, the file has to say whether that's one player.
- **Regulars** caught 500 or more innings and are ranked. **Part-time catchers**, 100 to 499 innings, are listed apart and not
  ranked. Below 100 innings, nobody is listed.
- **Range:** 80%, wider for a catcher who faced more steal attempts: 0.23 x the square root of the attempts, either way. That's
  1.5 runs at 45 attempts, 2.3 at 100 and 2.6 at 130.
- **Verdict:** "above average in 2026" when the whole range is above zero, "below average in 2026" when it's all below,
  otherwise "can't tell". It describes that season's steals, the pitchers' part included, not the catcher's ability: 19 MLB
  regulars called above average were 3.9 runs better than average that year and 1.1 the next.
- **Ranking:** neighbors are hard to tell apart, and the text beside the ranking has to say so. In 13-catcher leagues drawn from
  the MLB test, the higher of two neighbors was really better about 6 times in 10.
- **Blocking:** for regulars only, a small column of its own, runs = 0.25 x (passed balls at the league rate - passed balls),
  times 1.69, 2.2 runs either way. It gets no verdict and no rank, because it only just passed.
- **No total,** no framing, and never called FRV.
- **Checks before calculating:** each line's fielding percentage and caught-stealing percentage must follow from its own
  numbers. The catchers' innings, steals, caught stealing and passed balls must add up to the ten teams' totals. The league's
  steals and caught stealing are also compared with the runners' totals: in the MLB data the two are equal, so if the KBO
  leaves runners caught by the pitcher's throw out of the catchers' numbers, it will show, and will be written here.
- **After looking:** if a rule has to change, the change and its reason are written here.

**One rule was changed the same day, before any KBO number was entered.** The range was first a fixed 2.0 runs for regulars
and 1.2 for part-time catchers. An independent review found that the miss grows with steal attempts, and a second calculation
agreed. On the 2022-2025 test seasons the 80% ranges held this often:

| | Fixed range | Range by attempts |
|---|---|---|
| All regulars | 82% | 81% |
| The busiest third (82 or more attempts) | 69% | 77% |
| Part-time catchers | 80% | 86% |
| Set on 2018-2021 instead, regulars | 72% | 79% |

The first three rows aren't a separate test, because the widths were set on those same seasons. The last row is one. It matters
because MLB runners tried far more often in 2023-2025 than before, and the KBO's rate may differ again.

**What the check of the totals found (December 30, 2026, written before any catcher's runs were calculated).** The 44
catchers' innings, passed balls and steals add up exactly for all ten teams. Caught stealing doesn't: the catchers have 259,
the teams 309. The runners' own page also says 309. Every catcher's caught-stealing percentage follows from the catcher's own two
numbers, so it isn't a typing error. The other 50 are most likely runners caught by the pitcher's throw, which the KBO leaves out of
the catcher's line; no statement of the KBO's rule was found. The runners also have 26 more steals (904) than the
fielders are charged with (878).

In the MLB data all of these are counted for the catcher. So, decided before calculating:

- The main result uses the catchers' own numbers, as the KBO gives them, for both the catcher and the league rate (259 of 1,137).
  They leave out plays the catcher had little part in. The factor and the range stay as they were, measured on MLB's wider count.
- A second version copies MLB's count as well as it can: each team's missing runners are shared among its catchers by innings.
  If a verdict differs between the two, that is said beside the result.
- The totals check now asks that innings, passed balls and steals agree, and that a team's catchers have no more caught
  stealing than the team.

What the ranges can't cover: the factors and misses come from MLB, where runners, pitchers and the running game differ. A
pitcher who is slow to the plate costs the catcher steals here, as in MLB.

## Result: KBO catchers, 2026 (December 30, 2026)

Calculated once, by the rules above. The entry was typed a second time from the screenshots without a difference in 44 rows, and a
second calculation written from the rules alone gave the same numbers.

The league caught 259 of 1,137 runners (22.8%), and 0.80 tried per nine innings, inside the range of the MLB test seasons.

| Rank | Catcher | Team | Innings | Caught | Tried per 9 | Throwing runs (80% range) | In 2026 |
|---|---|---|---|---|---|---|---|
| 1 | 허인서 | 한화 | 926 | 23 of 70 | 0.68 | +3.1 (1.2 to 5.0) | above average |
| 2 | 김형준 | NC | 892 | 22 of 69 | 0.70 | +2.7 (0.8 to 4.6) | above average |
| 3 | 김건희 | 키움 | 831 | 23 of 74 | 0.80 | +2.7 (0.7 to 4.7) | above average |
| 4 | 조형우 | SSG | 836 | 18 of 63 | 0.68 | +1.6 (-0.2 to 3.4) | can't tell |
| 5 | 손성빈 | 롯데 | 917 | 14 of 49 | 0.48 | +1.2 (-0.4 to 2.8) | can't tell* |
| 6 | 한승택 | KT | 843 | 18 of 70 | 0.75 | +0.9 (-1.0 to 2.8) | can't tell |
| 7 | 윤준호 | 두산 | 530 | 6 of 34 | 0.58 | -0.8 (-2.1 to 0.6) | can't tell |
| 8 | 김태군 | KIA | 555 | 8 of 44 | 0.71 | -0.9 (-2.4 to 0.6) | can't tell |
| 9 | 양의지 | 두산 | 593 | 13 of 67 | 1.02 | -1.0 (-2.9 to 0.9) | can't tell |
| 10 | 강민호 | 삼성 | 656 | 12 of 70 | 0.96 | -1.7 (-3.6 to 0.2) | can't tell |
| 11 | 한준수 | KIA | 659 | 13 of 82 | 1.12 | -2.5 (-4.6 to -0.4) | below average |
| 12 | 박동원 | LG | 916 | 16 of 107 | 1.05 | -3.7 (-6.0 to -1.3) | below average |

\* Above average in the second version (+1.7, 0.04 to 3.4). No other regular's verdict differs. The first three change order there.
Among part-time catchers, 최재훈 (above average) becomes "can't tell" and 김도환 the reverse; 장성우 and 박세혁 are below
average in both.

**How firm each verdict is.** Runners who would have to be scored the other way to lose it: 박동원 4, 허인서 and 김형준 3,
김건희 2, 한준수 1. In the second version: 박동원 and 한준수 4, 김형준 and 김건희 2, 허인서 1.

**Blocking.** From +1.4 (김건희; 한준수 +1.3) to -1.1 (조형우), each 2.2 either way. Every range includes zero.

**What the ranking leaves out: runners who don't try.** 손성빈 and 조형우 caught the same share (28.6%), but 손성빈 faced
fewer tries, the fewest per nine innings of the twelve, and so gets a smaller number. In MLB, catchers whom fewer runners test
are better throwers, and the estimate already reflects that for the tries they faced. Between tries per nine innings and real
throwing runs per try, r = -0.33 over all 269 regular seasons of 2018-2025, with tries measured against each season's average,
and -0.36 in the 158 test seasons without that step. With caught share in place of runs per try, it is -0.49. The steals that
never happened are in neither number. For 손성빈 they might be worth another run or two, by a rough calculation.

**Outside check: the KBO fielding award (수비상).** 허인서 won it at catcher with 17.24 points, ahead of 손성빈 (16.37) and 조형우
(14.61) ([MK Sports](https://www.mksports.co.kr/news/sports/12212215)). First place agrees; 김형준 and 김건희 aren't in the
reported top three. Votes by managers, coaches and general managers are 75% of the points, so this isn't a clean check on
throwing. No outside check was found for 한준수.

## Rules for past seasons: set before looking (December 31, 2026)

These were written before any catcher's 2024 or 2025 numbers were entered. The 2026 results were already published.

**The question.** One season left seven of the twelve regulars undecided. Do three seasons say more, and do the clear verdicts of
2026 repeat?

- **Seasons:** 2024, 2025 and 2026, all three or none. 2024 is the first season with the automated strike zone, larger bases and the
  limit on shifts ([The Korea Times](https://www.koreatimes.co.kr/sports/20240322/return-of-ace-introduction-of-new-rules-to-define-2024-kbo-season)).
  The rules weren't the same throughout: the pitch clock was a trial without penalties in 2024, official in 2025
  ([Korea JoongAng Daily](https://www.koreajoongangdaily.com/sports/pitch-clock-and-abs-system-among-key-changes-for-kbo-in-2025/12384674))
  and two seconds shorter in 2026 ([OSEN](https://osen.co.kr/article/G1112767654)). MLB's limit on pickoffs was never adopted (reports from
  [2024](https://osen.co.kr/article/G1112262507), [2025](https://www.koreajoongangdaily.com/sports/pitch-clock-and-abs-system-among-key-changes-for-kbo-in-2025/12384674) and
  [2026](https://www.sportsworldi.com/newsView/20260525504038)). The changes are one reason each season is measured against its own league rate.
- **Each season alone** follows the rules for 2026 above, unchanged. The exact factors are 0.6716 for regulars and 0.6435 for everyone
  else.
- **Total:** the throwing runs of the three seasons added up. A season under 100 innings counts too, with the part-time factor. The
  total is shown for catchers with 1,000 or more innings in the three seasons together and at least two seasons of 100 or more.
  They're listed in order, but not ranked.
- **Range of a total,** 80%, either way: 0.2295 x the square root of (all attempts + 0.36 x the sum over every ordered pair of
  different seasons of the square root of the product of their attempts). 0.2295 is the single-season figure (0.1791 x 1.2816). The rest makes
  it wider, because part of a catcher's miss comes back every year, the same pitchers for one. For three seasons of 80 attempts that's
  4.7 runs, where the single-season rule would give 3.6.
- **Verdict of a total:** "above average over 2024-2026" when the whole range is above zero, "below average" when it's all below,
  otherwise "can't tell". **A catcher with under 500 innings in 2024 and 2025 together gets no verdict,** only "mostly 2026",
  because the total would be the published result again.
- **What's new and what isn't.** Every total stands beside the runs of 2024 and 2025 alone, with their own range. For the catchers
  with a clear verdict in 2026, a clear total is partly the same verdict again. The 2024-2025 column is the new evidence, and
  the text has to say so.
- **The clear verdicts of 2026.** Among the regulars: 허인서, 김형준 and 김건희 above, 한준수 and 박동원 below. Among the part-time
  catchers, kept apart: 최재훈 above, 장성우 and 박세혁 below. The names are fixed by the main count. Each is set beside its total of 2024 and
  2025: "same side" of zero, "other side", or "too little to compare" under 500 innings. The runs and range are shown too, because
  +0.1 and +4.0 are both the same side.
- **Does it repeat?** One correlation: runs per attempt in one season against the next, for catchers with 500 or more innings in
  both, with a 90% interval by Fisher's formula. A catcher in two pairs makes that interval slightly too narrow. It's reported whatever it is.
- **Second count:** the seasons, totals, comparison and correlation are all calculated again with each team's uncredited caught
  runners shared by innings. If a verdict differs, that is said beside the result.
- **Who is who:** the page has no player numbers. A name that shows up with another team is looked up and written down in
  `data-raw/fielding/movers.csv` with the source. A name with 100 or more innings in one season and no line in another is listed and read
  before any result is shown, because a misspelt name would quietly lose a season.
- **Checks before calculating:** 2024 and 2025 are entered twice from the screenshots and compared (the script won't run otherwise), because two catchers' numbers
  swapped within a team would pass every sum. Then the same checks as for 2026. The teams' putouts stand in for their innings, because
  every out is one putout (in 2026 the two agree for all ten teams), and must add up to the league's innings, entered earlier from the
  pitching page. A team's caught stealing must fit the percentage beside it.
- **After looking:** if a rule has to change, the change and its reason are written here.

**What MLB says to expect.** Calculated on December 31, before any of the KBO's numbers:

| MLB | Seasons | |
|---|---|---|
| Three-season totals with a verdict (from 61 catchers) | 2022-2024 and 2023-2025 | 104 |
| Clear verdicts | the same | 23 (22%), 22 of them on the right side |
| Regulars' clear verdicts with 500 or more innings in the two seasons before | 2020-2025 | 41 |
| Of those, on the same side in the two seasons before | the same | 28 (68%) |
| Runs per attempt, one season against the next | 2018-2025, 132 pairs | r = 0.25 (0.11 to 0.38) |
| The same, test seasons only | 2022-2025, 82 pairs | r = 0.18 (0.00 to 0.35) |

- **The 0.36 is uncertain.** It was set on the 112 totals of 2022-2024 and 2023-2025, before the "mostly" rule took out eight, so ranges that hold
  80% of the time there are no surprise. With the single-season width they held 71%. On 2018-2020 and 2019-2021 the new width held 89% and
  the single-season width 75%, so the right one probably lies between. The wider one was kept, because these are verdicts about named players.
- **A third season doesn't settle most catchers.** Clear verdicts are no more common over three MLB seasons (22%) than over one
  (31%), because the range grows and good seasons are followed by ordinary ones. "Can't tell" will stay the usual answer.
- **The KBO can't show by itself whether results repeat.** There will be about 12 to 20 pairs of seasons. If the true correlation is
  MLB's 0.25, the 90% interval from 16 pairs runs from -0.20 to 0.61.
- **Some 2026 regulars have no past to add.** 허인서 played no first-team game
  [in 2024](https://osen.co.kr/article/G1112559060) and [20 in 2025](https://www.xportsnews.com/article/2123455), so at most four of the five regulars' verdicts can be compared. By chance
  alone, three or more of four would land on the same side 31% of the time. 윤준호 was in military service from [June 2024 to December 2025](https://osen.co.kr/article/G1112711665).
- **Catchers who reach 1,000 innings are a slightly better group than all catchers,** so somewhat more totals above zero than below are expected.

**What an independent review changed the same day, before any number was entered:** the range formula had been written without
its 1.2816; "mostly 2026", the 2024-2025 column and the part-time catchers' verdicts were added; the code now lists missing names, runs the second
count on everything, and checks each team's caught stealing. The numbers above were recalculated from the text alone and agreed.

## Steps

1. **Test on MLB first (done).** The KBO has nothing public to check the answer against, but MLB has both the box scores and the
   real FRV.
   - Box scores: the Lahman database (R package `Lahman` 14.0-0, seasons through 2025), installed December 29. Its
     `FieldingOFsplit` table keeps left, center and right field apart. The package is GPL. The data are
     copyright SABR under CC BY-SA 3.0 (readme linked from sabr.org/lahman-database, read December 30, 2026): credit them, name
     the licence and say they were changed.
   - Real FRV: one CSV file from
     [this Savant page](https://baseballsavant.mlb.com/leaderboard/fielding-run-value?gameType=Regular&groupBy=year%7Cposition&seasonStart=2018&seasonEnd=2025&type=fielder&position=0&minInnings=1&minResults=1),
     downloaded by hand in a browser and saved as `data/savant/frv-2018-2025.csv`. That folder isn't in git.
     Then run `Rscript scripts/10_test_fielding_runs.R`.
   - Ground outs and air outs for MLB teams aren't in Lahman. They come from the MLB Stats API's team totals.
2. **Compare with the pass mark above (done).**
3. **Infield, second try.** A version that adds errors avoided needs its rules written first and seasons not used here, such as
   2026 once its box scores are released.
4. **Enter one KBO season by hand** (done for the 2026 catchers) from the KBO's own pages (no scraping: the site forbids it):
   [player fielding](https://www.koreabaseball.com/Record/Player/Defense/Basic.aspx), by team so that part-time
   players are included; team pitching totals; and each pitcher's ground outs and air outs.
   Search results show that page listing 좌익수, 중견수 and 우익수 separately, with innings (checked December 30, 2026;
   the page itself wasn't opened by a program). **Catchers come first**, by the rules above.
5. **Calculate**, for the parts that passed, with a range for every player (done for the 2026 catchers).
6. **Rough check against the KBO awards** (done for the 2026 catchers). Compare with the award points in press reports. This can expose a bad estimate
   but can't prove a good one, because those points also use fielding percentage and range factor.

## What was read, and what wasn't

Run values were read on Savant's page. The accuracy table was read from an image on the fan site, whose exact
formula wasn't available, so the method above is a reconstruction. Statiz publishes its own fielding
runs, but its terms reportedly forbid automated collection and reuse, so they aren't used here.
