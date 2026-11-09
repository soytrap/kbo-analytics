# KBO Analytics

Question-driven KBO analysis in R, in the spirit of
[Wilytics](https://www.youtube.com/@Wilytics): one sharp question per
analysis, answered with data, ending in charts ready for video.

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

## Layout

| Path | What's there |
|---|---|
| `R/` | Shared functions: team lookup, Pythagorean math, CSV checks, DuckDB, chart theme |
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
