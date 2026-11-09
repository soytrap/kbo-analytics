# Pre-KBO features: what a pitcher had done in MLB and Triple-A in the
# seasons just before his KBO debut. These are the inputs a KBO club sees
# when it decides whether to sign him.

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

# debuts: player_key, mlbam_id, debut_season (from kbo_debuts())
# pro:    MLB/MiLB season rows (from mlb_pitching_history())
# people: mlbam_id, birth_date, throws (from mlb_people())
# window: how many seasons before the debut to pool (default 2)
pre_kbo_features <- function(debuts, pro, people, window = 2) {
  stats_cols <- c("g", "gs", "outs", "bf", "h", "hr", "bb", "ibb", "hbp", "so", "r", "er", "go", "ao")

  before <- debuts |>
    dplyr::select(player_key, mlbam_id, debut_season) |>
    dplyr::inner_join(pro, by = "mlbam_id", relationship = "many-to-many") |>
    dplyr::filter(season < debut_season)

  pooled <- function(level_name) {
    before |>
      dplyr::filter(level == level_name, season >= debut_season - window) |>
      dplyr::group_by(player_key) |>
      dplyr::summarise(dplyr::across(dplyr::all_of(stats_cols), ~ sum(.x, na.rm = TRUE)), .groups = "drop")
  }

  aaa <- pooled("AAA")
  mlb <- pooled("MLB")
  career_mlb <- before |>
    dplyr::filter(level == "MLB") |>
    dplyr::group_by(player_key) |>
    dplyr::summarise(mlb_career_ip = sum(outs, na.rm = TRUE) / 3, .groups = "drop")

  debuts |>
    dplyr::left_join(dplyr::bind_cols(aaa["player_key"], rate_cols(aaa, "aaa")), by = "player_key") |>
    dplyr::left_join(dplyr::bind_cols(mlb["player_key"], rate_cols(mlb, "mlb")), by = "player_key") |>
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
