# Checks shared by the reports: the fix for MLB's 2019 ground-out fault,
# season-by-season forecasts, and errors with their intervals. They reuse the
# study's own models (fit_final) and change no saved forecast.

# MLB's records undercount Triple-A ground outs for 2019: ground outs, air outs
# and strikeouts cover 79% of outs that season, against 96-97% in every other.
# The pitchers' rows and the league totals share the fault. This returns the
# study's features with that season left out of the raw ground-ball rate, so a
# pitcher whose window has no other Triple-A season gets NA (the model then uses
# the average). The league-relative rate is kept: the shortfall is on both
# sides of the subtraction.
faulty_go_season <- 2019L

correct_ground_balls <- function(study, pro, people) {
  pro_ok <- dplyr::mutate(pro, dplyr::across(
    c(go, ao), ~ dplyr::if_else(level == "AAA" & season == faulty_go_season, NA, .x)
  ))
  fixed <- study |>
    dplyr::select(player_key, mlbam_id, debut_season) |>
    pre_kbo_features(pro_ok, people)
  gb <- fixed$aaa_gb_rate[match(study$player_key, fixed$player_key)]
  study$aaa_gb_rate <- dplyr::if_else(is.nan(gb), NA, gb)
  study
}

# Forecast each target season from the debuts before it, with the model and the
# three simple forecasts it has to beat. Same procedure as the backtest and the
# saved 2026 forecasts.
#   study:   one row per debut, model_frame() columns plus the outcome
#   outcome: "kbo_k_rel" or "kbo_bb_rel"; x: the matching Triple-A rate
#   sets:    the input sets the model may choose from each season
rolling_forecasts <- function(study, outcome, x, targets, recent_seasons = 5, sets = feature_sets) {
  purrr::map(targets, function(target) {
    past <- dplyr::filter(study, debut_season < target)
    new  <- dplyr::filter(study, debut_season == target)
    fit  <- fit_final(past, outcome, sort(unique(past$debut_season)), sets)
    line <- stats::lm(stats::reformulate(x, outcome), data = past, weights = bf)
    recent <- dplyr::filter(past, debut_season > max(past$debut_season) - recent_seasons)
    tibble::tibble(
      season = target, mlbam_id = new$mlbam_id, name_en = new$name_en, bf = new$bf, actual = new[[outcome]],
      model  = predict_ridge(fit$fit, as.data.frame(new[fit$predictors])),
      line   = unname(stats::predict(line, newdata = new)),
      recent = stats::weighted.mean(recent[[outcome]], recent$bf),
      all    = stats::weighted.mean(past[[outcome]], past$bf),
      set = fit$set, n_inputs = length(fit$predictors), lambda = fit$lambda
    )
  }) |> purrr::list_rbind()
}

# The one-variable forecast on its own, for a predictor the model runs don't
# report (such as walks relative to the pitcher's Triple-A league).
rolling_line <- function(study, outcome, x, targets) {
  purrr::map(targets, function(target) {
    past <- dplyr::filter(study, debut_season < target)
    new  <- dplyr::filter(study, debut_season == target)
    line <- stats::lm(stats::reformulate(x, outcome), data = past, weights = bf)
    tibble::tibble(season = target, bf = new$bf, actual = new[[outcome]],
                   line = unname(stats::predict(line, newdata = new)))
  }) |> purrr::list_rbind()
}

# Weighted root-mean-square error in percentage points.
rmse_pts <- function(actual, forecast, w) 100 * sqrt(wmse(actual, forecast, w))

# Difference in error between two forecasts of the same pitchers (negative: `a`
# is closer), with a percentile bootstrap interval. Each redraw takes the same
# pitchers for both.
rmse_difference <- function(d, a, b, reps = 10000, seed = 2026, level = 0.95) {
  diff_for <- function(i) rmse_pts(d$actual[i], d[[a]][i], d$bf[i]) - rmse_pts(d$actual[i], d[[b]][i], d$bf[i])
  set.seed(seed)
  draws <- replicate(reps, diff_for(sample.int(nrow(d), replace = TRUE)))
  q <- stats::quantile(draws, c((1 - level) / 2, 1 - (1 - level) / 2), names = FALSE)
  tibble::tibble(diff = diff_for(seq_len(nrow(d))), lo = q[1], hi = q[2])
}

# x minus its group's weighted mean.
remove_group_mean <- function(x, group, w) {
  x - stats::ave(seq_along(x), group, FUN = function(i) stats::weighted.mean(x[i], w[i]))
}

# Correlation among pitchers of the same debut season: each season's average is
# removed first, so a trend shared by both columns counts for nothing. The
# interval redraws pitchers inside each season, keeping every season its size.
boot_wcor_within <- function(x, y, w, group, reps = 2000, seed = 2026, level = 0.90) {
  ok <- !is.na(x) & !is.na(y) & !is.na(w)
  x <- x[ok]; y <- y[ok]; w <- w[ok]; group <- group[ok]
  within <- function(i) {
    wcor(remove_group_mean(x[i], group[i], w[i]), remove_group_mean(y[i], group[i], w[i]), w[i])
  }
  rows <- split(seq_along(x), group)
  set.seed(seed)
  draws <- replicate(reps, within(unlist(lapply(rows, function(k) k[sample.int(length(k), replace = TRUE)]))))
  q <- stats::quantile(draws, c((1 - level) / 2, 1 - (1 - level) / 2), na.rm = TRUE, names = FALSE)
  tibble::tibble(n = length(x), r = within(seq_along(x)), lo = q[1], hi = q[2])
}
