# KBO outcomes for the foreign-pitcher study, each measured against that
# season's league so the 2014 hitters' league, the 2019 ball change and
# ABS (2024) don't masquerade as pitcher skill.

# League rates per season from kbo_league_pitching.csv (read with
# read_league_pitching_csv(), which adds outs). FIP's constant makes league
# FIP equal league ERA, the usual convention.
league_rates <- function(league) {
  league |>
    dplyr::transmute(
      season,
      lg_k_pct   = so / bf,
      lg_bb_pct  = bb / bf,
      lg_kbb_pct = (so - bb) / bf,
      lg_hr_pct  = hr / bf,
      lg_era     = er * 27 / outs,
      fip_const  = lg_era - (13 * hr + 3 * (bb + hbp) - 2 * so) / (outs / 3)
    )
}

# debuts: kbo_debuts() output (one row per pitcher's debut season).
# Adds raw KBO rates and the same rates minus the league average, in
# percentage-point terms (0.03 = 3 points above league). fip_minus is 100 at
# league average; lower is better.
kbo_outcomes <- function(debuts, league) {
  debuts |>
    dplyr::left_join(league_rates(league), by = c(debut_season = "season")) |>
    dplyr::mutate(
      kbo_k_pct      = so / bf,
      kbo_bb_pct     = bb / bf,
      kbo_kbb_pct    = (so - bb) / bf,
      kbo_hr_pct     = hr / bf,
      kbo_fip        = (13 * hr + 3 * (bb + hbp) - 2 * so) / (outs / 3) + fip_const,
      kbo_k_rel      = kbo_k_pct - lg_k_pct,
      kbo_bb_rel     = kbo_bb_pct - lg_bb_pct,
      kbo_kbb_rel    = kbo_kbb_pct - lg_kbb_pct,
      kbo_hr_rel     = kbo_hr_pct - lg_hr_pct,
      kbo_fip_minus  = 100 * kbo_fip / lg_era
    )
}

# Weighted Pearson correlation (weights: batters faced, so a 40-batter
# cameo counts less than a 700-batter season).
wcor <- function(x, y, w) {
  ok <- !is.na(x) & !is.na(y) & !is.na(w)
  x <- x[ok]; y <- y[ok]; w <- w[ok] / sum(w[ok])
  mx <- sum(w * x); my <- sum(w * y)
  sum(w * (x - mx) * (y - my)) / sqrt(sum(w * (x - mx)^2) * sum(w * (y - my)^2))
}

# wcor() with a percentile bootstrap interval over pitchers.
boot_wcor <- function(x, y, w, reps = 2000, seed = 2026, level = 0.90) {
  ok <- !is.na(x) & !is.na(y) & !is.na(w)
  x <- x[ok]; y <- y[ok]; w <- w[ok]
  set.seed(seed)
  draws <- replicate(reps, {
    i <- sample.int(length(x), replace = TRUE)
    wcor(x[i], y[i], w[i])
  })
  a <- (1 - level) / 2
  tibble::tibble(
    n = length(x),
    r = wcor(x, y, w),
    lo = unname(stats::quantile(draws, a, na.rm = TRUE)),
    hi = unname(stats::quantile(draws, 1 - a, na.rm = TRUE))
  )
}

# Weighted least-squares slope of y on x: how many points of KBO rate come
# with one point of Triple-A rate. Below 1 means the gap shrinks in Korea.
wslope <- function(x, y, w) {
  ok <- !is.na(x) & !is.na(y) & !is.na(w)
  unname(stats::coef(stats::lm(y[ok] ~ x[ok], weights = w[ok]))[2])
}
