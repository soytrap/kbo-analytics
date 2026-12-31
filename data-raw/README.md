# data-raw — where the numbers come from

Everything in `data/kbo.duckdb` is rebuilt from the files in this folder.
Fix a number here, rerun the load script, and the database follows.

## The rule: no automated scraping of sites that forbid it

Checked 2026-11-09:

| Source | Automated access | Notes |
|---|---|---|
| koreabaseball.com | **Forbidden.** robots.txt is `User-agent: * / Disallow: /` and states: "본 사이트의 데이터를 사전 승인 없이 자동 수집·크롤링·복제하는 행위를 금지합니다." | Read it in your browser and copy numbers by hand. For bulk data, ask KBO for approval first. |
| m.sports.naver.com (live text relay) | **Forbidden.** robots.txt disallows everything except the home page. | Same as above. |
| mykbostats.com, fangraphs.com | Bot check blocks scripts | Don't try to get around it. |
| baseball-reference.com | Blocks scripts (HTTP 403) | Use it in a browser to cross-check numbers. |
| Wikipedia | Allowed (MediaWiki API) | Content is CC BY-SA 4.0. Credit it. |
| Wikidata | Allowed (API) | CC0. |
| statsapi.mlb.com (MLB Stats API) | No robots.txt. Terms: "individual, non-commercial, non-bulk use" only | Fetch only the players you need, cache, never commit or republish the raw data. Monetized use needs MLBAM's permission. |
| baseballsavant.mlb.com | robots.txt allows everything | Same MLBAM terms as above. The fielding file is downloaded by hand to `data/savant/`, which isn't in git, and its numbers are neither listed nor plotted here. |
| Lahman database (R package `Lahman`) | Allowed: installed from CRAN | MLB season totals through 2025, used only to test the fielding estimate. The package is GPL; the data are copyright SABR under CC BY-SA 3.0, so anything published from them needs credit, the licence and a note that the numbers were changed. |

Reading a page yourself and typing numbers into a CSV is ordinary use.
Writing a program that pulls the same pages is exactly what these sites
prohibit. Once a later phase needs data at scale (play-by-play, pitch
tracking), the options are: get approval from KBO, use a licensed or openly
published dataset, or use a source whose terms allow it.

## team_season/<year>.csv

One row per team per season. Columns:

| Column | Meaning |
|---|---|
| `season` | Year |
| `team_code` | Franchise code: LG HH SK SS NC KT LT HT OB WO (see `R/teams.R`) |
| `team_ko`, `team` | Names, only to make filling in easier |
| `g`, `w`, `l`, `d` | Games, wins, losses, draws (무) |
| `r` | Runs scored (타자 기록의 R / 득점) |
| `ra` | Runs allowed (투수 기록의 R / 실점, all runs, not just earned) |

### 2025: complete

- **W/L/D:** from Wikipedia's
  [2025 KBO League season](https://en.wikipedia.org/wiki/2025_KBO_League_season)
  final standings (CC BY-SA 4.0), which cite KBO's TeamRankDaily page.
- **R and RA:** from the user's screenshots of KBO's team record pages
  (2026-11-11). Both sum to 6,813, matching the 합계 row. For another
  season, the same pages are:
  - Runs scored: 기록실 → 팀기록 → 타자 → the **R** column
    (https://www.koreabaseball.com/Record/Team/Hitter/Basic1.aspx, set the season to 2025)
  - Runs allowed: 기록실 → 팀기록 → 투수 → the **R** column, not ER
    (https://www.koreabaseball.com/Record/Team/Pitcher/Basic1.aspx)

Edit the CSV in RStudio (click it → *View File*). Excel can garble the
Korean text when it saves a CSV.

The load script checks your typing: league runs scored must equal league
runs allowed, wins must equal losses, and W + L + D must equal G. A typo
stops the load with a message that says which check failed.

## foreign_players/

The foreign-pitcher study (`docs/foreign-pitcher-study.md`).

| File | Made by | Edit it? |
|---|---|---|
| `roster_wikipedia.csv` | `scripts/02_seed_foreign_roster.R`, from Korean Wikipedia's ten "외국인 선수 목록" pages (CC BY-SA 4.0) plus Wikidata | No. It's rebuilt on every run |
| `moves_wikipedia.csv` | Same script, from the "<year>년 KBO 리그" season pages (2020–2024): new, re-signed and not-re-signed players, mid-season signings, and releases with reasons | No. It's rebuilt on every run |
| `kbo_pitching.csv` | Created by the same script, then **yours**. Reruns only append rows Wikipedia has that your file lacks. Existing rows are never changed | Yes. This is the study's KBO data |
| `no_mlb_record.csv` | By hand: pitchers checked and found to have no MLB or minor-league record, so `scripts/04_data_todo.R` stops asking for their ID | Yes. Add a row when a search comes up empty |

`source` says where a row came from: `wikipedia` (team pages),
`wikipedia-season-page`, or `...; role by Claude, verify` for the four
pitchers whose pitcher/hitter role came from Claude's knowledge rather than
a data source (Ronnie Williams, Dylan File, Ian McKinney, Jordan
Balazovic). A row you delete comes back on the next run if Wikipedia still
lists it, so to drop a pitcher from the study, filter it out in the
analysis instead.

### Filling in kbo_pitching.csv

One row per foreign pitcher per KBO team-season. 2010–2024 is filled in
from Wikipedia (20–31 pitchers a season). What's left:

1. **Add the 2025 pitchers**, the one season Wikipedia doesn't cover. Fill
   `season`, `team_code`, `name_ko` and `name_en` (spelled as on MLB.com).
   Leave `mlbam_id` blank; `scripts/03_fetch_mlb_history.R` looks it up and
   prints every name match for you to check. For names it can't match, take
   the number from the player's MLB.com URL
   (mlb.com/player/merrill-kelly-**518876**).
2. **Fill the stat line for each pitcher's debut season first.** That's
   what the study needs. From the player's KBO record page (기록실 → 선수
   검색 → 연도별 기록), copy G, GS, IP, TBF (`bf`), SO, BB, HBP, HR and ER.
   Put the ERA KBO shows in `era_listed`. IP can be written `153 1/3` or
   `153.1`.
3. Set `released` to TRUE if the club let the pitcher go during the season.

### What the KBO player pages taught us (2026-11-11)

- **Some players are registered by first name:** 라일리 (Thompson), 로건
  (Allen), 패트릭 (Murphy), 코너 (Seabold), 태너 (Tully), 딜런 (File), and
  헤이수스 for Enmanuel De Jesus.
- **A mid-season team change shows as one combined line** under the final
  team. Dykhoff's 2019 (SK, then 롯데) is one 29-game line listed under 롯데.
  The full season goes in the final team's row. The earlier team's row, if
  there is one, gets zeros (Widener's 2023 NC row), so the season isn't counted
  twice.
- **Wikipedia's team lists stop early for some clubs** (SK's at 2017, LG's
  and 두산's at 2018), so whole team-seasons were missing. Rows found on KBO
  pages are added with `source` starting `added`. `scripts/04_data_todo.R`
  lists team-seasons with fewer than two foreign pitchers.
- **Where Wikipedia and the KBO disagree, the KBO page wins** (Sulser 2023,
  Barnes 2022), and `source` records both.

### KBO Encyclopedia 2015 (기록대백과)

The 2012–2014 lines come from the KBO's own record book, *KBO ENCYCLOPEDIA
2015*: a PDF the user converted to Markdown, read locally. It isn't kept in
this repo. Its 2012 league totals match `kbo_league_pitching.csv` exactly. The
pitchers were matched by English name and exact birth date (Chris Seddon's
differs by two months between the KBO and MLB, and `source` notes it). Every
line passed the ERA and batters-faced checks.

Five pitchers aren't in it and got a zero line (`g` = 0):
- **Released before pitching a KBO game:** Graman (KIA 2012), Richmond
  (롯데 2013), Slaten (SK 2013).
- **KT's 2014 Futures League year:** Loree and Sisco.

`kbo_debuts()` ignores rows with 0 games, so these don't set a debut.

### When you can't find a pitcher's MLB ID

mlb.com's search box finds news and videos, and often misses players who
never reached the majors. MLB's player database, which the scripts use, does
cover minor leaguers. `mlb_find_pitcher()` searches it with the minor
leagues included. When it finds two pitchers with the same name (two Mitch
Whites, two Logan Allens), it returns nothing. In that case, pick the one
whose birth date matches and whose minor-league or MLB seasons stop when the
KBO career starts.

Try other names before giving up. Latin American players often appear
under a different surname. C.C. Mercedes is "Cristopher Crisostomo" in MLB's
database (ID 608571). The Baseball-Reference register ID, `crisos000chr`,
gave it away: those IDs start with the first letters of the surname. Reading
Baseball-Reference in a browser is fine for checking who someone is. Don't
script it, because it blocks automated requests.

A pitcher who truly has no record in MLB's database pitched only in Japan,
Taiwan, independent leagues or Australia, never in the US-affiliated minors.
There's no US record for the model to learn from, so add the
pitcher to `no_mlb_record.csv` and leave `mlbam_id` blank. The study plan already sets
these pitchers aside to analyze separately.

The checks catch typos: the ERA must match ER and IP, SO + BB + HBP can't
exceed batters faced, and GS can't exceed G.

### 2025 rows

Entered from the user's screenshot of a 2025 foreign-pitcher table
(2026-11-11): G, SO and ERA only. IP, BF, BB, HBP, HR and ER still need
the player's KBO record page. `released` is blank for 2025; fill it in for
pitchers let go mid-season. "데이비슨(1991)" on NC is Matt Davidson, a first
baseman who pitched once, so Davidson is left out. Rows marked `English name by
Claude, verify` had their English name supplied from Claude's knowledge.
Rows marked `English name and MLB ID checked against MLB Stats API` were
matched on 2026-11-11 by name, birth date and a US record that stops when
the KBO career starts. C.C. Mercedes (메르세데스) is listed there as
Cristopher Crisostomo.

### 2026 debuts (added 2026-12-29)

All 34 foreign pitchers who made their KBO debut in 2026. Sixteen have stat lines;
the other 18 are blank. Unlike earlier seasons, **returning pitchers aren't listed**: the
study only uses debuts.

- **Who:** English Wikipedia's
  [List of foreign KBO League players](https://en.wikipedia.org/wiki/List_of_foreign_KBO_League_players)
  (CC BY-SA 4.0), checked against Yonhap's preseason table of all 40 foreign
  players and season roundups in Sports Donga, Sports Kyunghyang, Star News and
  Money Today. Korean Wikipedia's 2026 season page has no foreign-player section.
- **`source`** has each pitcher's KBO page and the name registered
  with the KBO. `scripts/04_data_todo.R` turns them into links in `TODO.md`. They're for
  you to open; no script reads that site. Korean spellings are Wikipedia's, with
  Japanese names put family name first.
- **MLB IDs** were matched by name and birth date. Ten pitchers, nine from Japan
  and one from Taiwan, aren't in MLB's database and are in `no_mlb_record.csv`.
- **Matt Manning** (삼성) has a zero line: an elbow injury in spring training, and no
  KBO game pitched. **Drew VerHagen** is listed under NC only, because SSG
  cancelled the first contract before the season.
- `released` is blank for 2026.
- **The 16 lines the model uses were entered on 2026-12-29**, after the forecasts
  in `boards/2026/` were saved, from the user's screenshots of the KBO player
  pages (기본기록 tab). Each one agrees with the page's own ERA, WHIP and AVG.
- **That tab doesn't show HBP.** It was worked out as TBF − BB − SAC − SF − AB, with
  AB the only whole number that gives the page's AVG from H. (A batter who
  reached on catcher's interference would be counted in it.) For White, Taylor,
  Veneziano and Rodríguez two values fit, so `hbp` is blank; the 통산기록 tab has it.
- **League totals for 2026** came from the user's screenshots of the KBO team pages.
  The ten teams add up to the total row on both pages, and PA equals
  AB + BB + HBP + SAC + SF.

## league_season/kbo_league_pitching.csv

One row per season: the league total (합계) row of KBO's team pitching
table (기록실 → 팀기록 → 투수). Columns: `season, bf, ip, h, hr, bb, hbp,
so, r, er, era_listed`.

`bf` (batters faced) isn't on the pitching table. Take the league **PA**
from the team batting table (기록실 → 팀기록 → 타자, 합계 row); every
plate appearance is a batter faced. The two tables' H, HR and R totals
should also agree, which is a free typo check.

The load script checks that ERA matches ER and IP, SO + BB + HBP ≤ BF, and
ER ≤ R.

2012–2025 are entered from the user's screenshots of the team pitching
table (2026-11-11). For every season, the team rows add up to the 합계 row
in every column, and the ERA matches ER and IP. `bf` is the batting
table's 합계 PA. The team PAs add up to it, and the batting table's R, H and
HR totals equal the pitching table's.

## scouting/known_signings.csv

The scouting board (`scripts/05_scouting_board.R`) learns who is available
from MLB's transactions feed, which shows signings with MLB clubs only. A
free agent who signs in Korea, Japan or Taiwan goes here by hand, one row
each, and the next run marks the pitcher as signed.

| Column | Meaning |
|---|---|
| `mlbam_id` | The number at the end of the player's MLB.com URL (it's also in the board's CSV) |
| `name` | The pitcher's name, for reading |
| `league` | KBO, NPB, CPBL... |
| `team` | The club that signed the pitcher |
| `date` | When, as `2026-12-03` (may be blank) |
| `source` | Where you read it: the club's announcement, a news article |

The board itself is written to `boards/<season>/board-<date>.csv`: every
scored pitcher with the model's predictions and intervals, dated. That file
is the record of the forecast, so it's kept in git. It leaves out the
pitchers' MLB and Triple-A statistics on purpose; those stay in `data/`.

### Three 2024 KIA pitchers added on 2026-11-17

Building the board showed a gap: Korean Wikipedia's 2024 season page lists
none of KIA's three mid-season signings, so Eric Lauer looked like a
pitcher who had never been to Korea. Cam Alldred (캠 알드레드), Eric Lauer
(에릭 라우어) and Eric Stout (에릭 스타우트) are now in `kbo_pitching.csv`
without stat lines. English Wikipedia's articles on them give the signing
dates (CC BY-SA 4.0), and their MLB IDs match Wikidata. The Korean
spellings are Claude's; check them against the KBO site when you copy the
stat lines. Other mid-season signings may be missing for 2024 too: the
season page lists four or five new pitchers that summer, against eight or
nine in 2022 and 2023.

## foreign_players/signing_timing.csv

When each KBO debut of 2020–2026 was signed: `offseason` (before the
season) or `mid-season` (usually a replacement for an injured or released
pitcher). The scouting-board backtest uses it, because a November board can
only fairly be judged on the offseason signings.

| Column | Meaning |
|---|---|
| `season`, `team_code`, `name_ko`, `name_en`, `mlbam_id` | The debut |
| `signed` | `offseason` or `mid-season` |
| `date` | The signing date, where a source gives one |
| `source` | Where it comes from |

Sources: Korean Wikipedia's season pages (선수 이동: 시즌 전 / 시즌 중) for
2020–2024; English Wikipedia for the three 2024 KIA pickups missing from
them; English-language reports (MLB Trade Rumors, the Korea Times,
Wikipedia) for 2025, looked up on 2026-11-18; English Wikipedia and Korean
news reports for 2026, looked up on 2026-12-29. Add a row when a new season's
debuts are entered. Two 2026 cases sit near the line: Jack O'Loughlin signed on
March 16 to cover for the injured Manning, which counts as `offseason`, and
Drew VerHagen signed with NC on Opening Day (March 28), which counts as
`mid-season`.

### Fixes found by the backtest review (2026-11-24)

- **Two hitters were seeded as pitchers** and now have zero lines: Mac
  Williamson (삼성 2019, whose Wikipedia entry is a batting line) and DJ
  Peters (롯데 2022, an outfielder then; listed by MLB as a pitcher only
  since 2023). Zero lines keep them from coming back on a reseed.
- **Nick Kingham's 2022 season** was in the file twice under two spellings
  (닉 킹험, 닉 킹엄). It's one row now, and the load check also rejects the
  same MLB ID twice for one team and season.
- **Three 2025 MLB IDs** found by name search (Cody Ponce, Anders Tolhurst,
  Vince Velasquez) are written into the file; their records fit.

## fielding/

For the KBO catchers (`docs/kbo-fielding-runs.md`, `scripts/11_kbo_catchers.R` for one season, `scripts/12_kbo_catchers_seasons.R` for 2024-2026). Copied by hand from the KBO's
pages, like everything else here.

| File | What goes in it | Where it comes from |
|---|---|---|
| `players_<season>.csv` | One line per player, team and position: `season, team_code, player, pos, g, gs, ip, e, pko, po, a, dp, fpct, pb, sb, cs, cs_pct` | [Player fielding](https://www.koreabaseball.com/Record/Player/Defense/Basic.aspx) |
| `teams_<season>.csv` | One line per team. 2024 and 2025: `po, pb, sb, cs, cs_pct` from team fielding. 2026: `pb, sb, cs` from there and `ip, h, hr, bb, hbp, so` from team pitching | [Team pitching](https://www.koreabaseball.com/Record/Team/Pitcher/Basic1.aspx), [team fielding](https://www.koreabaseball.com/Record/Team/Defense/Basic.aspx) |
| `movers.csv` | Catchers whose name shows up with another team in another season: `player, same, source`. `same` is `TRUE` for one catcher, `FALSE` for two who both stayed with their own team (if one of them moved, give them different names in the files) | News reports, named in `source` |

The catchers must add up to the teams' totals, so every catcher is needed, not only the regulars. If one name is
on two teams, add a `traded` column: `TRUE` on both lines if it's one player, `FALSE` if it's two. The teams' `cs` is higher
than the catchers' sum: it includes runners no catcher is credited with.

2026 was entered from screenshots of those pages: pitching on 2026-12-28, team fielding and all 44 catchers on 2026-12-30. The
teams add up to the league row, and the catchers to every team's innings, passed balls and steals. Other positions
aren't entered.
