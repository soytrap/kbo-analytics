# Backtest of the scouting board (Stage B, step 6): rebuild the board for a
# past offseason from what was known on its date, then see where the
# pitchers KBO clubs went on to sign would have stood on it, and how the
# predictions made for them turned out.

# Where a value would stand on a list of others; rank 1 is the highest.
# pctile is the share of the others beaten: 1 at the top, 0 at the bottom.
list_place <- function(value, others) {
  n <- length(others) + 1L
  rank <- sum(others > value) + 1L
  tibble::tibble(list_n = n, would_rank = rank,
                 pctile = if (n > 1L) 1 - (rank - 1) / (n - 1) else NA_real_)
}

# When each KBO debut was signed (offseason or mid-season), with sources:
# data-raw/foreign_players/signing_timing.csv.
read_signing_timing <- function(path = here::here("data-raw", "foreign_players", "signing_timing.csv")) {
  readr::read_csv(path, col_types = readr::cols(season = "i", mlbam_id = "i", .default = "c"), progress = FALSE)
}

# One past offseason.
#   inputs: board_inputs(target_season, as_of) for that offseason
#   kbo, kbo_pro, kbo_people, league, env: the study's data, all seasons
#   ...: passed to build_board() (study_first, min_aaa_bf, ...)
#
# No look-ahead: the models, the profile, the benchmarks and the "has
# pitched in the KBO" flag only see KBO seasons before target_season, and
# every feature is built from seasons before it. The target season's own
# results are used for one thing, scoring the predictions afterwards.
#
# The board is about who could be signed, so a pitcher counts as on the
# board only if unsigned on its date, and is ranked against the other unsigned
# pitchers on the same list.
backtest_board <- function(inputs, kbo, kbo_pro, kbo_people, league, env, min_aaa_bf = 100,
                           recent_seasons = 5, ...) {
  target <- inputs$target_season
  pool <- board_status(inputs$pool)
  b <- build_board(
    pool = pool, pro = inputs$pro, people = inputs$people, env = env,
    kbo = dplyr::filter(kbo, season < target), kbo_pro = kbo_pro, kbo_people = kbo_people,
    league = league, target_season = target, min_aaa_bf = min_aaa_bf, recent_seasons = recent_seasons, ...
  )
  board <- dplyr::mutate(b$board, aaa_kbb_pct = aaa_k_pct - aaa_bb_pct)
  lists <- dplyr::filter(board, in_profile, available)
  z <- stats::qnorm(0.9)

  # Reference forecasts a club could have made that November from the same
  # earlier debuts: the average of the last few debut seasons, and a straight
  # line on the matching Triple-A rate.
  past <- b$past
  recent <- dplyr::filter(past, debut_season > max(b$seasons) - recent_seasons)
  base5_k  <- stats::weighted.mean(recent$kbo_k_rel, recent$bf)
  base5_bb <- stats::weighted.mean(recent$kbo_bb_rel, recent$bf)
  line_k   <- stats::lm(kbo_k_rel ~ aaa_k_pct, data = past, weights = bf)
  line_bb  <- stats::lm(kbo_bb_rel ~ aaa_bb_pct, data = past, weights = bf)
  line_kbb <- stats::lm(kbo_kbb_rel ~ aaa_kbb_pct, data = past, weights = bf)

  # The pitchers who made their KBO debut that season, scored by the same models.
  signings <- kbo_debuts(kbo) |>
    dplyr::filter(debut_season == target) |>
    pre_kbo_features(kbo_pro, kbo_people, env = env) |>
    kbo_outcomes(league) |>
    model_frame()
  signings <- signings |>
    dplyr::left_join(window_workload(signings, kbo_pro), by = "player_key") |>
    dplyr::left_join(dplyr::select(pool, mlbam_id, pool_how = how, pool_status = status, available),
                     by = "mlbam_id")
  signings <- signings |>
    dplyr::mutate(
      target_season = target,
      scored   = dplyr::coalesce(aaa_bf, 0) >= min_aaa_bf,
      pred_k   = predict_ridge(b$k_model$fit, as.data.frame(signings[b$k_model$predictors])),
      pred_bb  = predict_ridge(b$bb_model$fit, as.data.frame(signings[b$bb_model$predictors])),
      pred_kbb = pred_k - pred_bb,
      # Average of all earlier debuts (the model's own intercept)...
      base_k = b$k_model$fit$intercept, base_bb = b$bb_model$fit$intercept,
      # ...the average of the last few debut seasons...
      base5_k = base5_k, base5_bb = base5_bb,
      # ...and a one-variable line on the matching Triple-A rate.
      line_k   = unname(stats::predict(line_k, newdata = signings)),
      line_bb  = unname(stats::predict(line_bb, newdata = signings)),
      line_kbb = unname(stats::predict(line_kbb, newdata = signings)),
      # 80% interval for the season actually pitched (the pitcher's own batters faced).
      kbb_half = z * sqrt(b$kbb_noise$tau2 + b$kbb_noise$sigma2 / bf),
      out_reason = profile_reason(aaa_bf, age, ip_window, ip_last, b$profile, min_aaa_bf),
      in_profile = is.na(out_reason),
      group    = dplyr::if_else(role %in% "Reliever", "Relievers", "Starters and swingmen"),
      # In MLB's feed as a free agent by the board's date...
      in_pool  = mlbam_id %in% pool$mlbam_id,
      available = dplyr::coalesce(available, FALSE),
      # ...and still unsigned that day, so the board could have offered the pitcher.
      on_board = in_pool & available & in_profile
    )

  # The place on the list the pitcher would belong to, among that winter's unsigned
  # free agents: by the model, and by raw Triple-A K-BB% (the naive sort).
  others <- function(grp, id) lists$group == grp & !lists$mlbam_id %in% id
  place <- purrr::pmap(list(signings$pred_kbb, signings$group, signings$mlbam_id), function(v, grp, id) {
    list_place(v, lists$pred_kbb[others(grp, id)])
  }) |> purrr::list_rbind()
  place_raw <- purrr::pmap(list(signings$aaa_kbb_pct, signings$group, signings$mlbam_id), function(v, grp, id) {
    list_place(v, lists$aaa_kbb_pct[others(grp, id)])
  }) |> purrr::list_rbind()
  signings <- dplyr::bind_cols(signings, place, dplyr::transmute(place_raw, pctile_raw = pctile)) |>
    dplyr::mutate(dplyr::across(c(pred_k, pred_bb, pred_kbb, line_k, line_bb, line_kbb, list_n, would_rank,
                                  pctile, pctile_raw), ~ replace(.x, !scored, NA))) |>
    dplyr::select(
      target_season, player_key, mlbam_id, name_en, name_ko, team_code, age, throws, role, group,
      scored, in_profile, out_reason, in_pool, available, on_board, pool_how, pool_status,
      aaa_bf, aaa_k_pct, aaa_bb_pct, aaa_kbb_pct, pred_k, pred_bb, pred_kbb,
      base_k, base_bb, base5_k, base5_bb, line_k, line_bb, line_kbb, kbb_half,
      list_n, would_rank, pctile, pctile_raw,
      bf, kbo_k_rel, kbo_bb_rel, kbo_kbb_rel, kbo_fip_minus, released
    )

  # What became of the pitchers the board listed: the KBO season they first
  # pitched in on or after the target season, if any.
  later <- kbo |>
    dplyr::filter(season >= target, !is.na(mlbam_id), is.na(g) | g > 0) |>
    dplyr::group_by(mlbam_id) |>
    dplyr::summarise(kbo_next_season = min(season), kbo_next_team = team_code[which.min(season)],
                     .groups = "drop")
  board <- board |>
    dplyr::left_join(later, by = "mlbam_id") |>
    dplyr::mutate(reached_same_season = kbo_next_season %in% target) |>
    dplyr::group_by(group, available) |>
    # Place among the unsigned on the same list, by the model and by the naive sort.
    dplyr::mutate(
      list_rank     = dplyr::if_else(in_profile & available, rank(-pred_kbb, ties.method = "min"), NA_integer_),
      list_rank_raw = dplyr::if_else(in_profile & available, rank(-aaa_kbb_pct, ties.method = "min"), NA_integer_)
    ) |>
    dplyr::ungroup() |>
    dplyr::mutate(target_season = target, .before = 1)

  meta <- tibble::tibble(
    target_season = target, as_of = inputs$as_of, window_start = inputs$window_start,
    n_transactions = inputs$n_transactions,
    n_pool = nrow(inputs$pool), n_scored = nrow(board), n_in_profile = sum(board$in_profile),
    n_main = sum(lists$group == "Starters and swingmen"), n_relievers = sum(lists$group == "Relievers"),
    n_signed_by_date = sum(board$in_profile & !board$available),
    n_train = b$k_model$n, train_first = min(b$seasons), train_last = max(b$seasons),
    k_set = b$k_model$set, k_lambda = b$k_model$lambda, bb_set = b$bb_model$set, bb_lambda = b$bb_model$lambda,
    age_min = b$profile$age_min, age_max = b$profile$age_max,
    ip_window_min = b$profile$ip_window_min, ip_last_min = b$profile$ip_last_min,
    kbb_sd = b$kbb_sd, kbb_tau2 = b$kbb_noise$tau2, kbb_sigma2 = b$kbb_noise$sigma2,
    typical_kbb = b$typical_kbb
  )
  list(target_season = target, board = board, signings = signings, meta = meta)
}
