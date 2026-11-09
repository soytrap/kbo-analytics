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
