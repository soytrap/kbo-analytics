# Forecasts for a season's KBO debuts, saved before their results are entered
# (scripts/08_forecast_debuts.R). Same models as the scouting board and its
# backtest: fit_final() on every debut before the target season.

# Debuts of `season` whose results are already in kbo_pitching.csv. A 0-game
# row (signed, never pitched) isn't a result.
entered_results <- function(kbo, season) {
  stats <- c("outs", "bf", "so", "bb", "hbp", "hr", "er", "era_listed")
  rows <- kbo[kbo$season == season & !kbo$g %in% 0L, ]
  rows[rowSums(!is.na(rows[stats])) > 0, ]
}

# Predicted K%, BB% and K-BB% (relative to the KBO league, as fractions) for
# each debut of `target` with enough Triple-A, plus three simple reference
# forecasts to beat:
#   base:  the average of every earlier debut
#   base5: the average of the last `recent_seasons` debut seasons
#   line:  a one-variable line on the matching Triple-A rate
#
# No look-ahead: KBO rows from later seasons are dropped, the target season's
# stat lines are blanked, and MLB/minor-league seasons from `target` on are
# removed before anything is computed.
forecast_debuts <- function(kbo, kbo_pro, kbo_people, league, env, target, study_first = 2012L,
                            min_aaa_bf = 100, bf_assumed = 600, recent_seasons = 5) {
  blank <- kbo$season == target & !kbo$g %in% 0L
  for (col in c("g", "gs", "outs", "bf", "so", "bb", "hbp", "hr", "er")) kbo[[col]][blank] <- NA
  for (col in c("era_listed", "released")) kbo[[col]][blank] <- NA
  kbo <- dplyr::filter(kbo, season <= target)
  kbo_pro <- dplyr::filter(kbo_pro, season < target)
  league <- dplyr::filter(league, season < target)

  debuts <- kbo_debuts(kbo)
  study <- dplyr::filter(debuts, debut_season >= study_first, debut_season < target) |>
    pre_kbo_features(kbo_pro, kbo_people, env = env) |>
    kbo_outcomes(league) |>
    dplyr::filter(dplyr::coalesce(aaa_bf, 0) >= min_aaa_bf, !is.na(bf), bf > 0) |>
    model_frame() |>
    dplyr::mutate(aaa_kbb_pct = aaa_k_pct - aaa_bb_pct)
  seasons <- sort(unique(study$debut_season))
  k_model  <- fit_final(study, "kbo_k_rel", seasons)
  bb_model <- fit_final(study, "kbo_bb_rel", seasons)
  both <- dplyr::inner_join(
    dplyr::select(k_model$loso, player_key, bf, k_act = actual, k_pred = pred),
    dplyr::select(bb_model$loso, player_key, bb_act = actual, bb_pred = pred), by = "player_key")
  kbb_noise <- noise_model((both$k_act - both$bb_act) - (both$k_pred - both$bb_pred), both$bf)

  new <- dplyr::filter(debuts, debut_season == target) |>
    pre_kbo_features(kbo_pro, kbo_people, env = env) |>
    model_frame() |>
    dplyr::mutate(aaa_kbb_pct = aaa_k_pct - aaa_bb_pct)
  scored <- dplyr::filter(new, dplyr::coalesce(aaa_bf, 0) >= min_aaa_bf)
  scored <- dplyr::left_join(scored, window_workload(scored, kbo_pro), by = "player_key")

  fc_k   <- predict_final(k_model, scored, bf = bf_assumed)
  fc_bb  <- predict_final(bb_model, scored, bf = bf_assumed)
  fc_kbb <- prediction_interval(fc_k$pred - fc_bb$pred, bf_assumed, kbb_noise)
  line <- function(outcome, x) {
    unname(stats::predict(stats::lm(stats::reformulate(x, outcome), data = study, weights = bf), newdata = scored))
  }
  recent <- dplyr::filter(study, debut_season > max(seasons) - recent_seasons)

  forecasts <- scored |>
    dplyr::transmute(
      target_season = target, team_code, mlbam_id, name_en, name_ko, age, throws, role,
      pred_k = fc_k$pred, k_lo = fc_k$lo, k_hi = fc_k$hi,
      pred_bb = fc_bb$pred, bb_lo = fc_bb$lo, bb_hi = fc_bb$hi,
      pred_kbb = fc_kbb$pred, kbb_lo = fc_kbb$lo, kbb_hi = fc_kbb$hi,
      line_k = line("kbo_k_rel", "aaa_k_pct"), line_bb = line("kbo_bb_rel", "aaa_bb_pct"),
      line_kbb = line("kbo_kbb_rel", "aaa_kbb_pct")
    ) |>
    dplyr::arrange(dplyr::desc(pred_kbb))

  # Everything else needed to score the forecasts later without refitting. An
  # interval for the batters a pitcher really faced is
  # pred +/- 1.2816 * sqrt(tau2 + sigma2 / bf).
  model <- tibble::tibble(
    target_season = target, n_forecasts = nrow(forecasts), n_not_scored = nrow(new) - nrow(scored),
    n_train = nrow(study), train_first = min(seasons), train_last = max(seasons), bf_assumed = bf_assumed,
    k_set = k_model$set, k_lambda = k_model$lambda, k_tau2 = k_model$noise$tau2, k_sigma2 = k_model$noise$sigma2,
    bb_set = bb_model$set, bb_lambda = bb_model$lambda, bb_tau2 = bb_model$noise$tau2, bb_sigma2 = bb_model$noise$sigma2,
    kbb_tau2 = kbb_noise$tau2, kbb_sigma2 = kbb_noise$sigma2,
    base_k = k_model$fit$intercept, base_bb = bb_model$fit$intercept,
    base5_k = stats::weighted.mean(recent$kbo_k_rel, recent$bf),
    base5_bb = stats::weighted.mean(recent$kbo_bb_rel, recent$bf)
  )
  list(forecasts = forecasts, model = model)
}

# Score a saved forecast (docs/2026-forward-test.md sets the rules). Works only
# from the saved files and the KBO results: nothing is refitted.
#   forecasts, model: the two files scripts/08_forecast_debuts.R wrote
#   kbo, league: kbo_foreign_pitching and league_pitching, with the season's results
# Every forecast pitcher counts, weighted by batters faced. Errors are in
# the same units as the forecasts (fractions relative to the KBO league).
score_forecasts <- function(forecasts, model, kbo, league, reps = 10000, seed = 2026) {
  target <- model$target_season
  actual <- kbo |>
    dplyr::filter(season == target) |>
    dplyr::group_by(mlbam_id) |>                    # one line per pitcher, both clubs after a move
    dplyr::summarise(dplyr::across(c(bf, so, bb), ~ sum(.x)), .groups = "drop")
  lg <- league_rates(league) |> dplyr::filter(season == target)
  if (nrow(lg) != 1) cli::cli_abort("No league totals for {target}.")

  p <- dplyr::left_join(forecasts, actual, by = "mlbam_id") |>
    dplyr::mutate(
      act_k = so / bf - lg$lg_k_pct, act_bb = bb / bf - lg$lg_bb_pct, act_kbb = act_k - act_bb,
      base5_k = model$base5_k, base5_bb = model$base5_bb, base5_kbb = base5_k - base5_bb,
      half = stats::qnorm(0.9) * sqrt(model$kbb_tau2 + model$kbb_sigma2 / bf),
      kbb_lo_bf = pred_kbb - half, kbb_hi_bf = pred_kbb + half,
      inside = act_kbb >= kbb_lo_bf & act_kbb <= kbb_hi_bf
    ) |>
    dplyr::select(-half)
  gone <- p$name_en[is.na(p$act_kbb)]
  if (length(gone)) cli::cli_abort("No {target} result for {.val {gone}}: every forecast has to be scored.")

  methods <- c(model = "pred", recent_average = "base5", one_line = "line")
  score_rows <- function(d) {
    tidyr::expand_grid(outcome = c("k", "bb", "kbb"), method = names(methods)) |>
      purrr::pmap(function(outcome, method) {
        err <- d[[paste0(methods[[method]], "_", outcome)]] - d[[paste0("act_", outcome)]]
        tibble::tibble(outcome = outcome, method = method, n = nrow(d), bf = sum(d$bf),
                       rmse = sqrt(sum(d$bf * err^2) / sum(d$bf)),
                       bias = sum(d$bf * err) / sum(d$bf))
      }) |>
      purrr::list_rbind()
  }
  # How often the model still comes out ahead when the pitchers are redrawn at
  # random. Describes how firm the ranking is; not part of the test.
  set.seed(seed)
  draws <- replicate(reps, sample.int(nrow(p), replace = TRUE))
  ahead <- tidyr::expand_grid(outcome = c("k", "bb", "kbb"), against = c("recent_average", "one_line")) |>
    purrr::pmap(function(outcome, against) {
      act <- p[[paste0("act_", outcome)]]
      gain <- p$bf * ((p[[paste0(methods[[against]], "_", outcome)]] - act)^2 - (p[[paste0("pred_", outcome)]] - act)^2)
      tibble::tibble(outcome = outcome, against = against, model_ahead = mean(colSums(matrix(gain[draws], nrow(p))) > 0))
    }) |>
    purrr::list_rbind()

  list(pitchers = p, scores = score_rows(p), ahead = ahead, inside = sum(p$inside), n = nrow(p),
       score_rows = score_rows)
}
