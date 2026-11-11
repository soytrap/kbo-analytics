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
| baseballsavant.mlb.com | robots.txt allows everything | Same MLBAM terms as above. |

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
3. Set `released` to TRUE if the club let him go during the season.

The checks catch typos: the ERA must match ER and IP, SO + BB + HBP can't
exceed batters faced, and GS can't exceed G.

### 2025 rows

Entered from the user's screenshot of a 2025 foreign-pitcher table
(2026-11-11): G, SO and ERA only. IP, BF, BB, HBP, HR and ER still need
the player's KBO record page. `released` is blank for 2025; fill it in for
pitchers let go mid-season. "데이비슨(1991)" on NC is Matt Davidson, a first
baseman who pitched once, so he's left out. Rows marked `English name by
Claude, verify` had their English name supplied from Claude's knowledge.
감보아 and 가라비토 need an English name.

## league_season/kbo_league_pitching.csv

One row per season: the league total (합계) row of KBO's team pitching
table (기록실 → 팀기록 → 투수). Columns: `season, bf, ip, h, hr, bb, hbp,
so, r, er, era_listed`.

`bf` (batters faced) isn't on the pitching table. Take the league **PA**
from the team batting table (기록실 → 팀기록 → 타자, 합계 row); every
plate appearance is a batter faced. The two tables' H, HR and R totals
should also agree, which is a free typo check.

The load script checks that ERA matches ER and IP, SO + BB + HBP ≤ BF, and
ER ≤ R. 2025 is entered; 2012–2024 are still to do.
