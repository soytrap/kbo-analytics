# Stage B, the scouting board: which available pitchers does the model like
# for next KBO season?
#
# Availability comes from MLB's own transactions feed: everyone who was
# declared a free agent or released since the season began, and whether a
# club has signed the pitcher since. One request covers the whole window. Signings
# in Korea or Japan aren't in that feed; data-raw/scouting/known_signings.csv
# is where those get added by hand.

# Teams of one level for a season: id, name, parent club, league.
mlb_teams <- function(sport_id, season) {
  j <- mlb_get("teams", list(sportId = sport_id, season = season))
  purrr::map(j$teams %||% list(), function(t) tibble::tibble(
    team_id = as.integer(t$id), team = json_chr(t$name),
    parent  = dplyr::coalesce(json_chr(t$parentOrgName), json_chr(t$name)),
    league  = json_chr(t$league$name)
  )) |> purrr::list_rbind()
}

# Every transaction between two dates, one row each. cache_tag (the day the
# board is built) keeps a dated copy, because this list changes daily.
parse_transactions <- function(json) {
  purrr::map(json$transactions %||% list(), function(t) tibble::tibble(
    tx_id       = as.integer(t$id),
    date        = as.Date(json_chr(t$date)),
    type_code   = json_chr(t$typeCode),
    description = json_chr(t$description),
    mlbam_id    = as.integer(t$person$id %||% NA_integer_),
    name        = json_chr(t$person$fullName),
    team_id     = as.integer(t$toTeam$id %||% t$fromTeam$id %||% NA_integer_),
    team        = dplyr::coalesce(json_chr(t$toTeam$name), json_chr(t$fromTeam$name))
  )) |> purrr::list_rbind()
}

mlb_transactions <- function(start, end, cache_tag) {
  parse_transactions(mlb_get("transactions", list(startDate = format(start), endDate = format(end)),
                             cache_tag = cache_tag))
}

# Pitchers who became free agents in the window, one row each, with what
# has happened to them since.
#   tx:    parse_transactions() output
#   teams: team_id, level ("MLB"/"AAA"/"AA"), parent; pitchers whose last
#          team isn't in it (lower minors) are left out
# In the feed, type DFA is "Declared Free Agency" (not designated for
# assignment, which is DES), REL is released, SFA is signed as a free agent.
free_agent_pitchers <- function(tx, teams) {
  became_free <- tx |>
    dplyr::filter(type_code %in% c("DFA", "REL"), !is.na(mlbam_id),
                  grepl("\\b(RHP|LHP)\\b", description)) |>
    dplyr::inner_join(dplyr::select(teams, team_id, last_level = level, last_org = parent), by = "team_id") |>
    dplyr::group_by(mlbam_id) |>
    dplyr::slice_max(date, n = 1, with_ties = FALSE) |>
    dplyr::ungroup() |>
    dplyr::transmute(
      mlbam_id, name, fa_date = date, last_team = team, last_level, last_org,
      how = dplyr::case_when(
        type_code == "REL"   ~ "Released",
        last_level == "MLB"  ~ "Free agent (major-league roster)",
        TRUE                 ~ "Minor-league free agent"
      )
    )

  # The latest signing on or after the day the pitcher became free, if there is one.
  # (A signing from before that day belongs to an earlier stint.)
  signed <- tx |>
    dplyr::filter(type_code == "SFA", !is.na(mlbam_id)) |>
    dplyr::select(mlbam_id, signed_date = date, signed_team = team, signed_note = description) |>
    dplyr::inner_join(dplyr::select(became_free, mlbam_id, fa_date), by = "mlbam_id") |>
    dplyr::filter(signed_date >= fa_date) |>
    dplyr::group_by(mlbam_id) |>
    dplyr::slice_max(signed_date, n = 1, with_ties = FALSE) |>
    dplyr::ungroup() |>
    dplyr::select(-fa_date)

  became_free |>
    dplyr::left_join(signed, by = "mlbam_id") |>
    dplyr::arrange(name)
}

# Hand-entered signings the MLB feed can't see (KBO, NPB, CPBL...).
known_signings_col_types <- readr::cols(
  mlbam_id = readr::col_integer(), name = readr::col_character(), league = readr::col_character(),
  team = readr::col_character(), date = readr::col_date(), source = readr::col_character()
)

read_known_signings <- function(path) {
  if (!file.exists(path)) {
    return(tibble::tibble(mlbam_id = integer(), name = character(), league = character(),
                          team = character(), date = as.Date(character()), source = character()))
  }
  readr::read_csv(path, col_types = known_signings_col_types, progress = FALSE)
}

# One status line per pitcher for the board.
board_status <- function(pool, known = NULL) {
  out <- pool |>
    dplyr::mutate(status = dplyr::if_else(
      is.na(signed_date), "Unsigned",
      paste0("Signed: ", signed_team, " (", format(signed_date, "%b %d"), ")")
    ))
  if (!is.null(known) && nrow(known)) {
    k <- known |>
      dplyr::transmute(mlbam_id, known_status = paste0("Signed: ", team, ", ", league,
                                                       dplyr::if_else(is.na(date), "", paste0(" (", format(date, "%b %d"), ")"))))
    out <- out |>
      dplyr::left_join(k, by = "mlbam_id") |>
      dplyr::mutate(status = dplyr::coalesce(known_status, status)) |>
      dplyr::select(-known_status)
  }
  dplyr::mutate(out, available = status == "Unsigned")
}

# Workload and role over the seasons just before the target season, counted
# the same way for past KBO signings and for this year's candidates.
#   players: player_key, mlbam_id, debut_season (the season being predicted)
#
# ip_window is innings per `window` seasons actually played: 2020, when
# there was no minor-league season, is left out and the rest scaled up, so
# a window that includes it isn't read as half a workload. (Without this,
# the board for 2022 cut pitchers clubs went on to sign.)
window_workload <- function(players, pro, window = 2, no_season = 2020L) {
  players |>
    dplyr::select(player_key, mlbam_id, debut_season) |>
    dplyr::mutate(seasons_played = purrr::map_int(debut_season, function(d) {
      length(setdiff(seq(d - window, d - 1L), no_season))
    })) |>
    dplyr::inner_join(pro, by = "mlbam_id", relationship = "many-to-many") |>
    dplyr::filter(season < debut_season, season >= debut_season - window, level %in% c("MLB", "AAA", "AA")) |>
    dplyr::group_by(player_key) |>
    dplyr::summarise(
      ip_window  = sum(outs[!season %in% no_season], na.rm = TRUE) / 3 * window / dplyr::first(seasons_played),
      gs_share   = sum(gs, na.rm = TRUE) / sum(g, na.rm = TRUE),
      ip_last    = sum(outs[season == debut_season - 1], na.rm = TRUE) / 3,
      last_level_pitched = dplyr::case_when(
        any(level == "MLB" & season == debut_season - 1) & any(level == "AAA" & season == debut_season - 1) ~ "MLB and AAA",
        any(level == "MLB" & season == debut_season - 1) ~ "MLB",
        any(level == "AAA" & season == debut_season - 1) ~ "AAA",
        any(level == "AA" & season == debut_season - 1)  ~ "AA",
        TRUE ~ "Did not pitch"
      ),
      .groups = "drop"
    ) |>
    dplyr::mutate(role = dplyr::case_when(
      gs_share >= 0.5 ~ "Starter",
      gs_share >= 0.2 ~ "Swingman",
      TRUE            ~ "Reliever"
    ))
}

# What past signings looked like: the middle 90% of ages, and the workload
# all but the lowest 5% had. Debuts right after the cancelled 2020 minor-
# league season are left out of the "last season" figure.
signing_profile <- function(past) {
  q <- function(x, p) unname(stats::quantile(x, p, na.rm = TRUE))
  list(
    n = nrow(past),
    age_min = floor(q(past$age, 0.05)), age_max = ceiling(q(past$age, 0.95)),
    ip_window_min = q(past$ip_window, 0.05),
    ip_last_min   = q(past$ip_last[past$debut_season != 2021], 0.05)
  )
}

# Why a pitcher falls outside the profile of past signings; NA if inside it.
profile_reason <- function(aaa_bf, age, ip_window, ip_last, profile, min_aaa_bf = 100) {
  dplyr::case_when(
    dplyr::coalesce(aaa_bf, 0) < min_aaa_bf ~ sprintf("fewer than %d Triple-A batters faced in the two seasons before", min_aaa_bf),
    is.na(age) ~ "no birth date",
    age < profile$age_min ~ sprintf("younger than past signings (under %d)", profile$age_min),
    age > profile$age_max ~ sprintf("older than past signings (over %d)", profile$age_max),
    dplyr::coalesce(ip_window, 0) < profile$ip_window_min ~ sprintf("under %.0f innings over two seasons", profile$ip_window_min),
    dplyr::coalesce(ip_last, 0) < profile$ip_last_min ~ sprintf("under %.0f innings last season", profile$ip_last_min),
    TRUE ~ NA_character_
  )
}

# The board. Trains the final K% and BB% models on every past debut, then
# scores each pitcher in `pool` as if next season were the KBO debut.
#   pool:   free_agent_pitchers() |> board_status()
#   pro, people: the pool's MLB/MiLB records and bios
#   kbo, kbo_pro, kbo_people, league: the study's data (Stage A)
#   fix_2019: train without MLB's faulty 2019 Triple-A ground outs (see
#     correct_ground_balls()). Off by default, because the dated 2027 boards
#     were made with them. To reproduce those boards, also pass only the KBO
#     seasons through 2025 in `kbo`, as scripts/05 does.
build_board <- function(pool, pro, people, env, kbo, kbo_pro, kbo_people, league, target_season,
                        study_first = 2012L, min_aaa_bf = 100, bf_assumed = 600, recent_seasons = 5,
                        fix_2019 = FALSE) {
  # --- Stage A: past signings and the final models ---------------------------
  study <- kbo_debuts(kbo) |>
    pre_kbo_features(kbo_pro, kbo_people, env = env) |>
    kbo_outcomes(league) |>
    dplyr::filter(debut_season >= study_first, debut_season < target_season,
                  dplyr::coalesce(aaa_bf, 0) >= min_aaa_bf, !is.na(bf), bf > 0)
  if (fix_2019) study <- correct_ground_balls(study, kbo_pro, kbo_people)
  seasons <- sort(unique(study$debut_season))
  mf <- model_frame(study)
  k_model  <- fit_final(mf, "kbo_k_rel", seasons)
  bb_model <- fit_final(mf, "kbo_bb_rel", seasons)

  # Uncertainty of predicted K-BB%, from the two models' out-of-sample errors together.
  both <- dplyr::inner_join(
    dplyr::select(k_model$loso, player_key, bf, k_act = actual, k_pred = pred),
    dplyr::select(bb_model$loso, player_key, bb_act = actual, bb_pred = pred), by = "player_key")
  kbb_noise <- noise_model((both$k_act - both$bb_act) - (both$k_pred - both$bb_pred), both$bf)
  kbb_sd <- sqrt(kbb_noise$tau2 + kbb_noise$sigma2 / bf_assumed)

  past <- study |>
    dplyr::left_join(window_workload(study, kbo_pro), by = "player_key") |>
    dplyr::mutate(
      pred_k   = predict_ridge(k_model$fit, as.data.frame(mf[k_model$predictors])),
      pred_bb  = predict_ridge(bb_model$fit, as.data.frame(mf[bb_model$predictors])),
      pred_kbb = pred_k - pred_bb
    )
  profile <- signing_profile(past)
  recent <- dplyr::filter(study, debut_season > max(seasons) - recent_seasons)
  typical_kbb <- stats::weighted.mean(recent$kbo_kbb_rel, recent$bf)

  # How past signings did against their out-of-sample predictions, by the
  # role they had before Korea. The board uses it to say how far a
  # reliever's or swingman's prediction should be trusted.
  role_check <- past |>
    dplyr::inner_join(dplyr::select(both, player_key, k_act, k_pred, bb_act, bb_pred), by = "player_key") |>
    dplyr::group_by(role) |>
    dplyr::summarise(
      n = dplyr::n(),
      aaa_k_pct = stats::weighted.mean(aaa_k_pct, bf),
      kbb_vs_prediction = stats::weighted.mean((k_act - bb_act) - (k_pred - bb_pred), bf),
      .groups = "drop"
    )

  # --- Stage B: this year's candidates -----------------------------------------
  window_seasons <- setdiff(c(target_season - 2L, target_season - 1L), 2020L)
  missing_env <- setdiff(window_seasons, env$season)
  if (length(missing_env)) {
    cli::cli_abort(c(
      "No Triple-A league averages for {.val {missing_env}}.",
      i = "Run {.file scripts/05_scouting_board.R}, which fetches them."
    ))
  }
  cands <- pool |>
    dplyr::transmute(player_key = as.character(mlbam_id), mlbam_id, debut_season = as.integer(target_season))
  feats <- pre_kbo_features(cands, pro, people, env = env) |> model_frame()
  k_pred  <- predict_final(k_model, feats, bf = bf_assumed)
  bb_pred <- predict_final(bb_model, feats, bf = bf_assumed)
  z <- stats::qnorm(0.9)

  board <- feats |>
    dplyr::left_join(window_workload(cands, pro), by = "player_key") |>
    dplyr::mutate(
      pred_k = k_pred$pred, k_lo = k_pred$lo, k_hi = k_pred$hi,
      pred_bb = bb_pred$pred, bb_lo = bb_pred$lo, bb_hi = bb_pred$hi,
      pred_kbb = pred_k - pred_bb, kbb_lo = pred_kbb - z * kbb_sd, kbb_hi = pred_kbb + z * kbb_sd,
      p_beat_typical = 1 - stats::pnorm((typical_kbb - pred_kbb) / kbb_sd),
      former_kbo = mlbam_id %in% kbo$mlbam_id,
      out_reason = profile_reason(aaa_bf, age, ip_window, ip_last, profile, min_aaa_bf),
      scored = dplyr::coalesce(aaa_bf, 0) >= min_aaa_bf,
      in_profile = is.na(out_reason),
      # KBO clubs sign foreign pitchers to start, and a reliever's Triple-A
      # strikeout rate is inflated by short outings, so relievers are ranked
      # on a list of their own.
      group = dplyr::case_when(
        !in_profile        ~ "Outside the profile",
        role == "Reliever" ~ "Relievers",
        TRUE               ~ "Starters and swingmen"
      )
    ) |>
    dplyr::inner_join(
      dplyr::select(pool, mlbam_id, name, how, last_org, last_level, fa_date, status, available, signed_team, signed_date),
      by = "mlbam_id") |>
    dplyr::arrange(factor(group, levels = c("Starters and swingmen", "Relievers", "Outside the profile")),
                   dplyr::desc(pred_kbb)) |>
    dplyr::group_by(group) |>
    dplyr::mutate(rank = dplyr::if_else(in_profile, dplyr::row_number(), NA_integer_)) |>
    dplyr::ungroup() |>
    dplyr::select(
      group, rank, mlbam_id, name, age, throws, role, how, last_org, last_level, fa_date, status, available,
      signed_team, signed_date, former_kbo, last_level_pitched, ip_last, ip_window, gs_share, aaa_bf,
      aaa_k_pct, aaa_bb_pct, aaa_k_rel, aaa_bb_rel, mlb_career_ip,
      pred_k, k_lo, k_hi, pred_bb, bb_lo, bb_hi, pred_kbb, kbb_lo, kbb_hi, p_beat_typical,
      scored, in_profile, out_reason
    )

  list(board = dplyr::filter(board, scored), unscored = dplyr::filter(board, !scored),
       k_model = k_model, bb_model = bb_model, kbb_sd = kbb_sd, kbb_noise = kbb_noise,
       profile = profile, typical_kbb = typical_kbb, past = past, seasons = seasons,
       role_check = role_check, bf_assumed = bf_assumed, target_season = target_season)
}

# What a pitcher has already done in the KBO, relative to each season's
# league: for pitchers on the board who have been there before, this record
# is a better guide than a model built for debuts.
kbo_track_record <- function(kbo, league) {
  kbo |>
    dplyr::filter(!is.na(mlbam_id), !is.na(bf), bf > 0) |>
    dplyr::inner_join(league_rates(league), by = "season") |>
    dplyr::group_by(mlbam_id) |>
    dplyr::summarise(
      kbo_seasons = paste(range(season), collapse = "–"),
      kbo_last_season = max(season),
      kbo_bf = sum(bf),
      kbo_kbb_rel = stats::weighted.mean((so - bb) / bf - lg_kbb_pct, bf),
      .groups = "drop"
    ) |>
    dplyr::mutate(kbo_seasons = dplyr::if_else(grepl("^(\\d{4})–\\1$", kbo_seasons), sub("–.*", "", kbo_seasons), kbo_seasons))
}

# Everything a board needs from MLB for one offseason: the free-agent pool
# as of `as_of`, and each pool pitcher's record and bio. The window ends on
# `as_of`, so a past date gives the pool as it stood that day. Pass
# cache_tag for a window that is still open (today's board); a closed
# window never changes, so it needs none.
board_inputs <- function(target_season, as_of, cache_tag = NULL, progress = FALSE) {
  # From the start of the season before: a pitcher released in midsummer and
  # still unsigned in November is as available as one who elected free
  # agency in November. (Starting at the end of the minor-league season
  # missed Tyler Eppler, released on Aug 24, 2021 and signed by Kiwoom.)
  window_start <- as.Date(sprintf("%d-03-01", target_season - 1L))
  tx <- mlb_transactions(window_start, as_of, cache_tag = cache_tag)
  teams <- purrr::imap(c(MLB = 1, AAA = 11, AA = 12), function(sport, level) {
    dplyr::mutate(mlb_teams(sport, target_season - 1L), level = level)
  }) |> purrr::list_rbind()
  pool <- free_agent_pitchers(tx, teams)
  pro <- purrr::map(pool$mlbam_id, mlb_pitching_history, .progress = progress) |> purrr::list_rbind()
  list(target_season = as.integer(target_season), as_of = as_of, window_start = window_start,
       n_transactions = nrow(tx), pool = pool, pro = pro, people = mlb_people(pool$mlbam_id))
}
