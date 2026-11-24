# Foreign pitchers in the KBO: study and scouting board

**Stage A, the study:** what in a pitcher's MLB and Triple-A record predicts
his first KBO season?

**Stage B, the scouting board:** apply that to this offseason's available
pitchers and rank them.

Every KBO club carries three foreign players and spends heavily on them.
Many are released mid-season. A model that does better than the clubs'
guesses, shown with honest validation, interests clubs, Sports2i and
professors alike.

---

## Stage A: the study

### Unit and population

One row per foreign pitcher's **KBO debut season**, 2012–2025.

Leave out pitchers whose recent history is only in NPB or the CPBL. They
have no MLB or minor-league data to learn from. Analyze them separately
later if the numbers allow.

### Outcomes (least noisy first)

| Outcome | Source | Status |
|---|---|---|
| K%, BB%, HR% per batter faced, and FIP | Hand-entered KBO lines (`kbo_pitching.csv`) | You fill in IP, BF, SO, BB, HBP, HR, ER |
| ERA | Wikipedia season summaries | Automated, mostly through 2019 |
| Released mid-season | Wikipedia notes (방출/퇴출/웨이버/교체) | Automated, mostly through 2019 |
| Re-signed for the next season | Derived from the roster | Automated once the roster is complete |

ERA is noisy over one season and depends on fielding, so treat K% and BB%
as the main targets. Express everything **relative to that season's KBO
league average**, because the run environment moves: the 2019 ball change,
ABS in 2024, the pitch clock in 2025. That needs one row of league pitching
totals per season (see Milestone 2).

### Predictors

- **Performance:** K%, BB%, K-BB%, HR%, ground-ball rate (GO/(GO+AO)) and
  ERA, at AAA and MLB separately, pooled over the two seasons before the
  debut (`pre_kbo_features()`). Also career MLB innings, age, and
  throwing hand.
- **Stuff (Milestone 5):** Statcast pitch metrics for pitchers who threw
  in MLB (2015 onward) or Triple-A (2023 onward): fastball velocity, induced
  vertical break, horizontal break, extension, spin, and whiff rate by pitch
  type.

### Method

1. **Baselines to beat:** (a) every debut gets the average foreign-pitcher
   result; (b) a one-variable line on AAA K-BB%.
2. **Main model:** a regularized regression (ridge), then a Bayesian
   hierarchical model (`brms`) that shrinks toward the foreign-pitcher mean.
   Weight rows by batters faced.
3. **Check:** gradient boosting (LightGBM) only as a comparison. About 200
   debuts is too few to trust it alone.

### Validation

- **Time split:** train on debuts from 2012–2019, test on 2021–2025. This
  is how a club would use it: learn from the past, predict the next signing.
- **Leave-one-season-out** cross-validation as a second check.
- **Metrics:** RMSE weighted by batters faced for K%, BB% and FIP; Brier
  score for release. Report prediction intervals, not just point estimates.

### Pitfalls to address in the write-up

- **Selection.** We only see pitchers KBO clubs chose to sign, using
  scouting, video and medicals we don't have. The model learns "among signed
  pitchers," which matters when Stage B scores pitchers nobody signed.
- **Released pitchers have few innings.** Their rate stats are noisy, so
  weight by batters faced and model release as its own outcome.
- **No 2020 minor-league season (COVID).** 2021 debuts have thinner
  pre-KBO data.
- **Small samples everywhere.** Wide intervals are an honest result, not a
  failure.

---

## Stage B: the scouting board

1. **Candidate pool.** Pitchers who became free agents during or after
   the season and are still unsigned, filtered to the profile of past KBO
   signings.
   - **Availability** comes from MLB's transactions feed, one request for
     the window from March 1 of last season to the board date
     (`mlb_transactions()`). It lists everyone who "elected free agency"
     (minor-league free agents included, which is where most KBO signings
     come from) or was released, and every signing with an MLB club since.
     `free_agent_pitchers()` keeps the pitchers whose last team was in MLB,
     Triple-A or Double-A. (The window first started at the end of the
     minor-league season, which missed in-season releases such as Tyler
     Eppler, released August 24, 2021 and signed by Kiwoom.)
   - **Signings the feed can't see** (KBO, NPB, CPBL) are entered by hand
     in `data-raw/scouting/known_signings.csv`.
   - **The profile is learned from past signings**, not chosen by hand:
     the middle 90% of their ages (26–32) and the workload all but the
     lowest 5% had (`signing_profile()`).
   - **Starters and swingmen are ranked on the board; relievers on a
     separate list.** KBO clubs sign foreign pitchers to start, and a
     reliever's Triple-A strikeout rate is inflated by short outings.
   - **Not covered:** pitchers still under contract, whom KBO clubs also
     buy out, and anyone without Triple-A time in the last two seasons.
2. **Features:** the same pre-KBO features as Stage A, for each candidate.
3. **What "above-average stuff for the KBO" means.** KBO pitch-tracking
   data isn't public (Sports2i owns it), so a KBO league-average stuff
   number can't be measured directly. Two substitutes:
   - Learn the threshold from Stage A: what stuff and performance profile
     did successful foreign pitchers have before they came?
   - For context, hand-collect the KBO league averages that Korean media
     publish from tracking data (for example, average fastball velocity
     by season).
4. **Score and rank.** The final K% and BB% models (trained on every past
   debut, `fit_final()`) give each candidate a predicted KBO K% and BB%
   relative to the league. The board ranks on predicted K-BB%. Intervals
   come from the models' errors on seasons they hadn't seen. FIP- isn't
   predicted: Milestone 4 found no way to forecast it.
5. **Forward test.** `scripts/05_scouting_board.R` writes a dated snapshot
   to `boards/<season>/`: every scored pitcher and his predictions. After
   the season, score it: predicted against actual K% and BB% for board
   pitchers who debut in the KBO, and whether clubs' signings came from
   the top of the board.
6. **Backtest, done** (`scripts/06_backtest_board.R`,
   `analysis/scouting-board-backtest.qmd`). The board rebuilt as of
   November 17 before each of the 2022–2025 seasons, each with models
   trained only on earlier debuts (a test checks that the target season
   can't leak in). Findings:
   - It could have shown 18 of the 38 offseason signings. The rest weren't
     free agents yet, had too little recent Triple-A, or fell outside the
     profile.
   - Those 18 sat at 0.64 on their lists (0.50 = random), but a plain sort
     on raw Triple-A K-BB% placed them at 0.62. The board agrees with clubs;
     it doesn't show it knows more than they do.
   - Out of sample, strikeout predictions correlated 0.36 with results, the
     same as a one-line Triple-A K% forecast. Walk and K-BB% predictions
     weren't shown to beat the recent-seasons average.
   - Next: whether pitch data (Milestone 5) adds information box scores
     don't.

### Data for the board

The board doesn't pull a table of every AAA and MLB pitcher. It asks only
for the free agents:

- **Performance:** one transactions request, three team lists, two
  Triple-A league-total requests per season, and one year-by-year record
  per free-agent pitcher (398 for the 2026–27 offseason), each cached and
  never repeated. The raw responses stay in `data/`, outside git. The
  committed snapshot holds the study's predictions, not MLB's statistics.
- **Stuff (Milestone 5):** Baseball Savant's own CSV downloads: pitch arsenal and
  movement leaderboards for MLB, and the minors Statcast search grouped by
  pitcher and pitch type for AAA. Downloading those yourself in the
  browser and saving them to `data-raw/` is the cleanest route.

MLBAM's terms allow "individual, non-commercial, non-bulk use". A
whole-league table is borderline "bulk", so keep requests minimal, never
republish the raw tables, and get permission before any monetized use.

---

## Data sources

| Source | Used for | Access rule |
|---|---|---|
| Korean Wikipedia team pages | Roster, ERA, release notes (≤2019) | API, CC BY-SA 4.0, credit it |
| Wikidata | English names, birth dates, MLB IDs | API, CC0 |
| MLB Stats API | MLB/MiLB history, bios, free agents | Individual, non-commercial, non-bulk |
| Baseball Savant | Statcast stuff metrics | robots.txt allows; same MLBAM terms |
| koreabaseball.com | KBO stat lines | **Read and copy by hand only.** It forbids automated collection |
| Statiz | KBO stat lines, as an alternative | Ask; this project is the specific request |

---

## Milestones

| # | Milestone | Who | Status |
|---|---|---|---|
| 1 | Roster 2010–2025 (Wikipedia team and season pages, plus a 2025 table from the user), MLB IDs, MLB/MiLB history in DuckDB, entry CSV with checks | Claude | **Done** (2026-11-11): 236 debuts since 2010, 180 with Triple-A history |
| 2 | Fill debut-season lines (IP, BF, SO, BB, HBP, HR, ER); league pitching totals for 2012–2025 | You and Claude | **Done** (2026-11-12): league totals 2012–2025; 160 debuts with a full KBO line and 100+ Triple-A batters faced. Sources: KBO player pages (screenshots) and the KBO Encyclopedia 2015 |
| 3 | First-look report: AAA K-BB% vs KBO K-BB%, and release rate by profile | Claude | **Done** (2026-11-12): `analysis/foreign-pitchers-first-look.qmd`, 158 debuts. K% (r 0.43) and BB% (0.41) carry over, HR% and AAA ERA don't; release follows KBO results. Mexican League seasons, which MLB files as "AAA", are now excluded |
| 4 | Model with time-split validation | Claude | **Done** (2026-11-12): `analysis/foreign-pitchers-model.qmd`. Weighted ridge; feature set chosen in training. Test 2020–25 vs "average": K% 36% better (raw AAA K%), BB% 10% (league-adjusted), FIP- and release about 0. Recent foreign pitchers out-strike the KBO more (−0.2 → +2.7 pts), tracking raw, not league-adjusted, Triple-A K% |
| 5 | Statcast stuff features: does stuff add predictive value? | | Not started. Milestone 6 was built first because KBO clubs sign in November and December |
| 6 | Scouting board for the 2026–27 offseason, plus a backtest | Claude | **Done** (2026-11-24): board `analysis/scouting-board-2027.qmd`, dated snapshots in `boards/2027/`; backtest `analysis/scouting-board-backtest.qmd`. The board agrees with clubs about as well as a raw Triple-A K-BB% sort; strikeout predictions carry modest signal, walk predictions unproven |
| 7 | Write-up (Quarto paper and a short video), then contact professors, Statiz, Sports2i | | |
