# Triple-A run environment by season and league (International League vs
# Pacific Coast League; "Triple-A East/West" in 2021). A 22% strikeout rate
# means something different in the 2019 PCL than in the 2023 IL, so the
# study compares each pitcher with that pitcher's own league that year.
#
# Two requests per season: the team list (for each team's league) and team
# pitching totals. These are league aggregates, not player data. The
# Mexican League (league 125), which MLB files under Triple-A through 2020,
# is left out.

aaa_team_pitching <- function(season) {
  teams <- mlb_get("teams", list(sportId = 11, season = season))$teams %||% list()
  league_of <- purrr::map(teams, function(t) tibble::tibble(
    team_id = as.integer(t$id), league_id = as.integer(t$league$id %||% NA), league = json_chr(t$league$name)
  )) |> purrr::list_rbind()

  stats <- mlb_get("teams/stats", list(season = season, sportIds = 11, group = "pitching", stats = "season"))
  splits <- purrr::pluck(stats, "stats", 1, "splits", .default = list())
  totals <- purrr::map(splits, function(s) {
    st <- s$stat
    tibble::tibble(
      season = as.integer(season), team_id = as.integer(s$team$id), team = json_chr(s$team$name),
      outs = ip_to_outs(st$inningsPitched), bf = json_num(st$battersFaced), so = json_num(st$strikeOuts),
      bb = json_num(st$baseOnBalls), ibb = json_num(st$intentionalWalks), hbp = json_num(st$hitByPitch),
      hr = json_num(st$homeRuns), er = json_num(st$earnedRuns), go = json_num(st$groundOuts), ao = json_num(st$airOuts)
    )
  }) |> purrr::list_rbind()
  if (!nrow(totals)) return(totals)

  totals |>
    dplyr::inner_join(league_of, by = "team_id") |>
    dplyr::filter(is.na(league_id) | league_id != mexican_league_id)
}

# Season-by-league rates. BB% leaves out intentional walks, matching
# rate_cols().
aaa_league_env <- function(team_pitching) {
  team_pitching |>
    dplyr::group_by(season, league) |>
    dplyr::summarise(dplyr::across(c(bf, so, bb, ibb, hr, go, ao), ~ sum(.x, na.rm = TRUE)), teams = dplyr::n(),
                     .groups = "drop") |>
    dplyr::transmute(
      season, league, teams, env_bf = bf,
      env_k_pct  = so / bf,
      env_bb_pct = (bb - ibb) / bf,
      env_hr_pct = hr / bf,
      env_gb_rate = go / (go + ao)
    )
}

# Each AAA team-season row gets the rates its league averaged that year.
# A row whose league isn't in env (an old league name) falls back to that
# season's all-Triple-A rates.
attach_aaa_env <- function(pro_aaa, env) {
  season_wide <- env |>
    dplyr::group_by(season) |>
    dplyr::summarise(dplyr::across(c(env_k_pct, env_bb_pct, env_hr_pct, env_gb_rate),
                                   ~ stats::weighted.mean(.x, env_bf), .names = "{.col}_all"), .groups = "drop")
  pro_aaa |>
    dplyr::left_join(dplyr::select(env, season, league, env_k_pct, env_bb_pct, env_hr_pct, env_gb_rate),
                     by = c("season", "league")) |>
    dplyr::left_join(season_wide, by = "season") |>
    dplyr::mutate(
      env_k_pct   = dplyr::coalesce(env_k_pct, env_k_pct_all),
      env_bb_pct  = dplyr::coalesce(env_bb_pct, env_bb_pct_all),
      env_hr_pct  = dplyr::coalesce(env_hr_pct, env_hr_pct_all),
      env_gb_rate = dplyr::coalesce(env_gb_rate, env_gb_rate_all)
    ) |>
    dplyr::select(-dplyr::ends_with("_all"))
}
