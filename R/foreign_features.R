# Pre-KBO features: what a pitcher had done in MLB and Triple-A in the
# seasons just before the KBO debut. These are the inputs a KBO club sees
# when it decides whether to sign the pitcher.

rate_cols <- function(df, prefix) {
  df |>
    dplyr::transmute(
      "{prefix}_bf"      := bf,
      "{prefix}_ip"      := outs / 3,
      "{prefix}_k_pct"   := so / bf,
      "{prefix}_bb_pct"  := (bb - dplyr::coalesce(ibb, 0)) / bf,
      "{prefix}_kbb_pct" := (so - bb + dplyr::coalesce(ibb, 0)) / bf,
      "{prefix}_hr_pct"  := hr / bf,
      "{prefix}_gb_rate" := go / (go + ao),
      "{prefix}_era"     := er * 27 / outs
    )
}

# Triple-A rates minus what an average pitcher in the same league and
# season would have posted over the same batters: "+3 pts of K%" means 3
# points above that league's average, wherever and whenever the pitcher played.
aaa_relative_rates <- function(aaa_rows, env) {
  attach_aaa_env(aaa_rows, env) |>
    dplyr::mutate(
      exp_so = bf * env_k_pct,
      exp_bb = bf * env_bb_pct,
      exp_hr = bf * env_hr_pct,
      exp_go = (go + ao) * env_gb_rate
    ) |>
    dplyr::group_by(player_key) |>
    dplyr::summarise(
      bf = sum(bf), so = sum(so), ubb = sum(bb - dplyr::coalesce(ibb, 0)), hr = sum(hr),
      bip = sum(go + ao), go = sum(go),
      dplyr::across(c(exp_so, exp_bb, exp_hr, exp_go), ~ sum(.x, na.rm = TRUE)),
      .groups = "drop"
    ) |>
    dplyr::transmute(
      player_key,
      aaa_k_rel   = (so - exp_so) / bf,
      aaa_bb_rel  = (ubb - exp_bb) / bf,
      aaa_kbb_rel = aaa_k_rel - aaa_bb_rel,
      aaa_hr_rel  = (hr - exp_hr) / bf,
      aaa_gb_rel  = (go - exp_go) / bip
    )
}

# debuts: player_key, mlbam_id, debut_season (from kbo_debuts())
# pro:    MLB/MiLB season rows (from mlb_pitching_history())
# people: mlbam_id, birth_date, throws (from mlb_people())
# window: how many seasons before the debut to pool (default 2)
# env:    optional aaa_league_env(); adds league-and-year-relative AAA rates
pre_kbo_features <- function(debuts, pro, people, window = 2, env = NULL) {
  stats_cols <- c("g", "gs", "outs", "bf", "h", "hr", "bb", "ibb", "hbp", "so", "r", "er", "go", "ao")

  before <- debuts |>
    dplyr::select(player_key, mlbam_id, debut_season) |>
    dplyr::inner_join(pro, by = "mlbam_id", relationship = "many-to-many") |>
    dplyr::filter(season < debut_season)

  window_rows <- function(level_name) {
    dplyr::filter(before, level == level_name, season >= debut_season - window)
  }
  pooled <- function(level_name) {
    window_rows(level_name) |>
      dplyr::group_by(player_key) |>
      dplyr::summarise(dplyr::across(dplyr::all_of(stats_cols), ~ sum(.x, na.rm = TRUE)), .groups = "drop")
  }

  aaa <- pooled("AAA")
  mlb <- pooled("MLB")
  aaa_rel <- if (is.null(env)) NULL else aaa_relative_rates(window_rows("AAA"), env)
  career_mlb <- before |>
    dplyr::filter(level == "MLB") |>
    dplyr::group_by(player_key) |>
    dplyr::summarise(mlb_career_ip = sum(outs, na.rm = TRUE) / 3, .groups = "drop")

  out <- debuts |>
    dplyr::left_join(dplyr::bind_cols(aaa["player_key"], rate_cols(aaa, "aaa")), by = "player_key") |>
    dplyr::left_join(dplyr::bind_cols(mlb["player_key"], rate_cols(mlb, "mlb")), by = "player_key")
  if (!is.null(aaa_rel)) out <- dplyr::left_join(out, aaa_rel, by = "player_key")

  out |>
    dplyr::left_join(career_mlb, by = "player_key") |>
    dplyr::left_join(dplyr::select(people, mlbam_id, birth_date, throws), by = "mlbam_id") |>
    dplyr::mutate(
      mlb_career_ip = dplyr::coalesce(mlb_career_ip, 0),
      # Baseball "season age": age on June 30 of the debut season.
      age = as.integer(floor(as.numeric(
        as.Date(paste0(debut_season, "-06-30")) - birth_date
      ) / 365.25))
    )
}
