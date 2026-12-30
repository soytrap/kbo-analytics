# KBO Analytics

Question-driven KBO analysis in R, in the spirit of
[Wilytics](https://www.youtube.com/@Wilytics): one sharp question per
analysis, answered with data, ending in charts ready for video.

**Read the reports:** https://soytrap.github.io/kbo-analytics/

The site is rebuilt with `bash scripts/07_publish_reports.sh`. Its public
scouting board shows the model's predictions but not each pitcher's Triple-A
and MLB numbers, which MLB's terms don't allow republishing.

## First-time setup

1. Open `kbo-analytics.Rproj` in RStudio. renv starts automatically and
   uses this project's own package library.
2. On a new machine, run `renv::restore()` once to install the exact
   package versions in `renv.lock`.

## Workflow

```
data-raw/*.csv  ──(scripts/01_load_team_seasons.R)──►  data/kbo.duckdb  ──►  analysis/*.qmd  ──►  figures/*.png
 numbers you         checks for typos, then loads          local database          reports              1920x1080
 fill in by hand
```

### First analysis: which team was unluckiest in 2025?

1. Fill in the `r` and `ra` columns of `data-raw/team_season/2025.csv`.
   `data-raw/README.md` has the exact KBO pages and columns to copy from.
2. Run `scripts/01_load_team_seasons.R` (open it, then click **Source**).
   If a number is mistyped, it stops and names the check that failed.
3. Open `analysis/2025-pythag-luck.qmd` and click **Render**. Charts are
   saved to `figures/`.

### Main project: foreign pitchers in the KBO

What in an MLB and Triple-A record predicts a pitcher's first KBO season,
and who in this offseason's pool fits the profile? The design, data rules
and milestones are in [`docs/foreign-pitcher-study.md`](docs/foreign-pitcher-study.md).

**What it has found so far:** Triple-A strikeout and walk rates both carry over
in part. The model hasn't been shown to forecast strikeouts better than the
Triple-A strikeout rate alone, and it failed its test on the 2026 debuts
([`docs/2026-forward-test.md`](docs/2026-forward-test.md)).

1. `scripts/02_seed_foreign_roster.R` builds the 2010–2024 roster from
   Korean Wikipedia's team and season pages, and links players to MLB IDs
   through Wikidata (already run).
2. Fill in `data-raw/foreign_players/kbo_pitching.csv`: add the 2025
   pitchers and the debut-season stat lines. See `data-raw/README.md`.
3. `scripts/03_fetch_mlb_history.R` fetches each pitcher's MLB and
   minor-league history into DuckDB. Rerun it after adding pitchers; only
   new players are fetched.

### KBO catchers, 2026

How many runs did each catcher save or cost by throwing out runners? The
estimate comes from box scores and was tested first on MLB, where Statcast
gives a number to compare with. The rules, the test and the results are in
[`docs/kbo-fielding-runs.md`](docs/kbo-fielding-runs.md).

- `Rscript scripts/11_kbo_catchers.R` calculates the runs from the two
  tables in `data-raw/fielding/`.
- `Rscript scripts/10_test_fielding_runs.R` repeats the MLB test, which
  `analysis/kbo-catchers-2026.qmd` needs. Its Baseball Savant file isn't in
  git; the document above says how to download it.

## Layout

| Path | What's there |
|---|---|
| `R/` | Shared functions: team lookup, Pythagorean math, CSV checks, DuckDB, chart theme, Wikipedia/Wikidata/MLB API clients, roster parser, pre-KBO features |
| `docs/` | Study designs |
| `data-raw/` | Hand-entered source data and the data-sourcing rules (read its README) |
| `data/` | `kbo.duckdb`, rebuilt from `data-raw/`, not in git |
| `scripts/` | Numbered steps that build the database |
| `analysis/` | One Quarto report per question |
| `figures/` | Exported charts, not in git |
| `tests/` | `testthat::test_dir("tests/testthat")` |

New package? Run `renv::install("pkg")`, add it to `DESCRIPTION`, then
run `renv::snapshot()`.

## Roadmap

1. **Season totals** (now): Pythagorean luck. Next questions that need
   only season totals: luck across several seasons (does it carry over?),
   and a KBO-specific Pythagorean exponent.
2. **Game scores**: one-run and extra-inning records, and the luck behind
   the luck.
3. **Play-by-play**: run expectancy (RE24), KBO linear weights, wOBA, the
   RBI argument, and plate appearances by lineup spot.
4. **Pitch level**: pitch movement and velocity, and the ABS (robot umpire,
   2024–) strike-zone study.

Phases 2–4 need more data than can sensibly be typed by hand. KBO and
Naver both forbid automated collection without approval (see
`data-raw/README.md`). Settle how to get that data, through approval, a
licensed source, or open data, before building a collector.
