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

### 2025: what still needs filling in

- **W/L/D:** done. Taken from Wikipedia's
  [2025 KBO League season](https://en.wikipedia.org/wiki/2025_KBO_League_season)
  final standings (CC BY-SA 4.0), which cite KBO's TeamRankDaily page.
- **R and RA:** blank. Copy them from KBO's team record pages in your browser:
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
| `kbo_pitching.csv` | Seeded once by the same script, then **yours** | Yes. This is the study's KBO data |
| `kbo_pitching_new_from_wikipedia.csv` | The script, when Wikipedia has rows your file lacks | Copy the rows you want, then delete it |

### Filling in kbo_pitching.csv

One row per foreign pitcher per KBO team-season. Wikipedia covers
2010–2019 well and recent seasons poorly, so:

1. **Add the missing 2020–2025 pitchers.** Fill `season`, `team_code`,
   `name_ko` and `name_en` (spelled as on MLB.com). Leave `mlbam_id` blank;
   `scripts/03_fetch_mlb_history.R` looks it up, and tells you which names
   it couldn't match. For those, take the number from the player's MLB.com
   URL (mlb.com/player/merrill-kelly-**518876**).
2. **Fill the stat line for each pitcher's debut season first.** That's
   what the study needs. From the player's KBO record page (기록실 → 선수
   검색 → 연도별 기록), copy G, GS, IP, TBF (`bf`), SO, BB, HBP, HR and ER.
   Put the ERA KBO shows in `era_listed`. IP can be written `153 1/3` or
   `153.1`.
3. Set `released` to TRUE if the club let him go during the season.

The checks catch typos: the ERA must match ER and IP, SO + BB + HBP can't
exceed batters faced, and GS can't exceed G.
