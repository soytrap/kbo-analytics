# The 2026 test: forecasts saved before the results

The model was built on KBO debuts from 2012 to 2025. The 2026 season is the
first one it has never seen. This page fixes how its 2026 forecasts will be
judged, written on 2026-12-29, before any 2026 stat line was entered.

## What was saved

`scripts/08_forecast_debuts.R` wrote two files to `boards/2026/`:

- `forecast-2026-12-29.csv`: predicted strikeout, walk and K-BB rates, relative
  to the KBO league, for the 16 pitchers who debuted in 2026 with at least 100
  Triple-A batters faced in 2024–2025. It also has a simple one-line forecast from
  each pitcher's matching Triple-A rate (`line_*`).
- `forecast-2026-12-29-model.csv`: what the models were trained on, their error
  estimates, and the averages to beat (`base5_*`, the last five debut seasons).

The other 18 debuts have too little recent Triple-A to score. Most of them came
from Japan.

## How it will be judged

All 16 pitchers count, weighted by the batters they faced in the KBO. Nobody is
dropped for a short season, an injury or a bad result.

1. **Strikeout rate, the main test.** The model does well if its weighted error
   (RMSE) is lower than both the recent-seasons average and the one-line Triple-A
   K% forecast. The backtest gave it modest skill here, about level with the
   one-line forecast.
2. **Walk rate and K-BB%.** The same comparison. The backtest didn't show skill on
   either, so none is claimed in advance.
3. **The 80% intervals.** Rebuilt for the batters each pitcher really faced, they
   should contain the true K-BB% for about 13 of the 16. Fewer than 10 would mean
   the model is overconfident.

Splits by role, or by offseason and mid-season signing, will be shown but not
used to judge the model. The result is reported whichever way it comes out.

## What this test can and can't show

- **Sixteen pitchers is a small sample.** One season can't prove the model works or
  fails. It adds to the 2022–2025 backtest; it doesn't replace it.
- **The forecasts are close together**, from 2.7 to 4.3 points of K-BB% above the
  league, so the order of the 16 names means little.
- **The season was already over when these were saved.** The forecasts are
  protected by how they're made, not by the calendar: the models train on
  2012–2025 only, the 2026 lines were blank, and a test checks that 2026
  results can't change a forecast. The method was last changed on 2026-11-25, also
  after the season, without 2026 results in the data. News reports read while
  listing the debuts mentioned some pitchers' ERAs and records; none was used.
- **Mid-season signings** are forecast from 2024–2025 alone. What they did in
  Triple-A in 2026 before coming over is left out, as for every earlier season.

## Result (added 2026-12-29, after the forecasts were saved)

**The model failed its main test.** Its strikeout forecasts were no better than the
recent-seasons average, and worse than the one-line Triple-A forecast.

Weighted error (RMSE) in percentage points; lower is better:

| | Model | Recent-seasons average | One-line Triple-A | Beat both? |
|---|---|---|---|---|
| **Strikeout rate (main test)** | 4.90 | 4.86 | **4.45** | No |
| Walk rate | 2.24 | **2.21** | 2.33 | No |
| K-BB% | 4.95 | 5.35 | **4.60** | No |

**Intervals:** 11 of the 16 were inside, against about 13 expected. That's above the
overconfidence line of 10 set beforehand, but on the low side.

Everything below was worked out after seeing the results, so it describes them and
isn't part of the test.

- **Too high overall.** The 16 beat the league's strikeout rate by 0.8 points
  (weighted). The model said 2.0 and the recent average 2.8, because the 2024 and
  2025 debuts had run 4.5 and 3.3 points above the league.
- **No useful order.** Pitchers forecast for more strikeouts didn't get more
  (weighted correlation -0.17; 0.07 for the one-line forecast).
- **Biggest misses:** Elvin Rodríguez (forecast 0.7 points above the league, actual
  7.3) and Davis Daniel (2.6, actual 10.8) were far better than forecast. Matt Sauer
  (1.9, actual -3.9) and Wilkel Hernandez (2.0, actual -4.2) were far worse.
- **With 2022–2025 added** (61 pitchers), strikeout error is 3.92 for the model, 4.01
  for the recent average and 3.85 for the one-line forecast. The three are too close
  to separate, so the extra inputs haven't shown they add anything to Triple-A K%.
  Those model errors include a fault in MLB's 2019 Triple-A data, found later the same
  day. With it corrected the model's error over 2022–2026 is 4.12 instead of 3.92.

By role and by signing time, shown but not used to judge (strikeout RMSE):

| Group | Pitchers | Model | Recent-seasons average | One-line Triple-A |
|---|---|---|---|---|
| Starters | 9 | 4.44 | 4.90 | 3.96 |
| Swingmen | 3 | 4.57 | 5.22 | 4.30 |
| Relievers | 4 | 5.97 | 4.49 | 5.44 |
| Offseason signings | 9 | 5.01 | 4.93 | 4.34 |
| Mid-season signings | 7 | 4.50 | 4.65 | 4.81 |

`scripts/09_score_forecasts.R` reproduces the scores and writes each pitcher's
forecast and result to `boards/2026/results.csv`. The model hasn't been changed in
response.
