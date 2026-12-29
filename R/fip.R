# FIP and xFIP for Triple-A seasons, measured against the pitcher's own
# league and year.
#
#   FIP  = (13*HR + 3*(BB + HBP) - 2*SO) / IP + constant
#   xFIP = the same, with home runs replaced by fly balls x the league's home
#          runs per fly ball
#
# The constant makes the league's FIP equal its ERA (the usual convention), so
# both read like an ERA. Fly balls include pop-ups, as FanGraphs counts them.
# Walks include intentional ones, matching the KBO side (kbo_outcomes()).

fip_core <- function(hr, bb, hbp, so, outs) {
  (13 * hr + 3 * (bb + dplyr::coalesce(hbp, 0)) - 2 * so) / (outs / 3)
}

# Batted balls by type, outs and hits together, from one "advanced" stat line.
# Fly balls include home runs. NA when MLB has no batted-ball counts.
batted_balls <- function(st) {
  n <- function(field) json_num(st[[field]])
  tibble::tibble(
    bip = n("ballsInPlay"),
    fb  = n("flyOuts") + n("flyHits") + n("popOuts") + n("popHits"),
    ld  = n("lineOuts") + n("lineHits"),
    gb  = n("groundOuts") + n("groundHits")
  )
}

# One pitcher's batted balls, one row per season, level and team, keyed like
# parse_mlb_pitching() so the two can be joined.
parse_mlb_batted_balls <- function(json, mlbam_id) {
  splits <- purrr::pluck(json, "stats", 1, "splits", .default = list())
  purrr::map(splits, function(s) {
    if (is.null(s$team)) return(NULL)
    league_id <- as.integer(s$league$id %||% NA_integer_)
    dplyr::bind_cols(
      tibble::tibble(
        mlbam_id = as.integer(mlbam_id), season = as.integer(s$season),
        level = if (identical(league_id, mexican_league_id)) "LMB" else json_chr(s$sport$abbreviation),
        league = json_chr(s$league$name), team = json_chr(s$team$name)
      ),
      batted_balls(s$stat)
    )
  }) |> purrr::list_rbind()
}

mlb_batted_balls <- function(mlbam_id) {
  json <- mlb_get(sprintf("people/%s/stats", mlbam_id), list(
    stats = "yearByYearAdvanced", group = "pitching", leagueListId = "mlb_milb"
  ))
  parse_mlb_batted_balls(json, mlbam_id)
}

# Batted balls allowed by each Triple-A team in a season (one request).
aaa_team_batted_balls <- function(season) {
  stats <- mlb_get("teams/stats", list(season = season, sportIds = 11, group = "pitching", stats = "seasonAdvanced"))
  purrr::map(purrr::pluck(stats, "stats", 1, "splits", .default = list()), function(s) {
    dplyr::bind_cols(tibble::tibble(season = as.integer(season), team_id = as.integer(s$team$id)), batted_balls(s$stat))
  }) |> purrr::list_rbind()
}

# What FIP and xFIP need from each Triple-A league and season: ERA, the FIP
# constant and home runs per fly ball.
#   totals:  aaa_team_pitching(), all seasons bound together
#   batted:  aaa_team_batted_balls(), the same seasons
aaa_fip_env <- function(totals, batted) {
  totals |>
    dplyr::inner_join(batted, by = c("season", "team_id")) |>
    dplyr::group_by(season, league) |>
    dplyr::summarise(dplyr::across(c(hr, bb, hbp, so, er, outs, fb), ~ sum(.x)), .groups = "drop") |>
    dplyr::transmute(
      season, league,
      env_era = er * 27 / outs,
      env_fip_const = env_era - fip_core(hr, bb, hbp, so, outs),
      env_hr_fb = hr / fb,
      env_fip_outs = outs
    )
}

# Triple-A FIP and xFIP over the `window` seasons before a debut.
#   debuts:  player_key, mlbam_id, debut_season
#   pro:     mlb_pitching_history() rows; batted: mlb_batted_balls() rows
#   fip_env: aaa_fip_env()
# Each season is worked out against its own league, then pooled by innings:
#   aaa_fip, aaa_xfip             read like an ERA
#   aaa_fip_rel, aaa_xfip_rel     runs per nine above (+) or below (-) the league
#   aaa_fip_minus, aaa_xfip_minus 100 = league average, lower is better
aaa_fip_features <- function(debuts, pro, batted, fip_env, window = 2) {
  by_year <- fip_env |>
    dplyr::group_by(season) |>
    dplyr::summarise(dplyr::across(c(env_era, env_fip_const, env_hr_fb),
                                   ~ stats::weighted.mean(.x, env_fip_outs), .names = "{.col}_all"), .groups = "drop")
  key <- c("mlbam_id", "season", "level", "league", "team")
  # Triple-A only: the Mexican League played two half-seasons in 2018, so its
  # rows repeat. They aren't used here.
  batted <- dplyr::filter(batted, level == "AAA")
  if (anyDuplicated(batted[key])) cli::cli_abort("Batted-ball rows repeat a pitcher, season and team.")
  rows <- debuts |>
    dplyr::select(player_key, mlbam_id, debut_season) |>
    dplyr::inner_join(pro, by = "mlbam_id", relationship = "many-to-many") |>
    dplyr::filter(level == "AAA", season < debut_season, season >= debut_season - window, outs > 0) |>
    dplyr::left_join(batted, by = key) |>
    dplyr::left_join(fip_env, by = c("season", "league")) |>
    dplyr::left_join(by_year, by = "season") |>
    # A league name that isn't in the table falls back to that season's average.
    dplyr::mutate(
      era_lg = dplyr::coalesce(env_era, env_era_all),
      const  = dplyr::coalesce(env_fip_const, env_fip_const_all),
      hr_fb  = dplyr::coalesce(env_hr_fb, env_hr_fb_all),
      fip    = fip_core(hr, bb, hbp, so, outs) + const,
      xfip   = fip_core(fb * hr_fb, bb, hbp, so, outs) + const
    )
  rows |>
    dplyr::group_by(player_key) |>
    dplyr::summarise(
      aaa_fip_ip     = sum(outs) / 3,
      aaa_fb_rate    = sum(fb) / sum(bip),
      aaa_hr_fb      = sum(hr) / sum(fb),
      aaa_lg_era     = stats::weighted.mean(era_lg, outs),
      aaa_fip        = stats::weighted.mean(fip, outs),
      aaa_xfip       = stats::weighted.mean(xfip, outs),
      .groups = "drop"
    ) |>
    dplyr::mutate(
      aaa_fip_rel    = aaa_fip - aaa_lg_era,
      aaa_xfip_rel   = aaa_xfip - aaa_lg_era,
      aaa_fip_minus  = 100 * aaa_fip / aaa_lg_era,
      aaa_xfip_minus = 100 * aaa_xfip / aaa_lg_era
    )
}

# How much more closely one number goes with y than another does: the difference
# in the size of their weighted correlations, with a bootstrap interval that
# redraws the same pitchers for both. y2 is what b is compared with, when that
# isn't y (raw FIP goes with raw FIP, FIP- with FIP-). Sizes ignore the sign,
# because a good K-BB% is high and a good FIP is low. Use signed = TRUE when both
# links should be positive: near zero, dropping the sign makes a link that points
# the wrong way in a resample look like a strong one, and the gap looks smaller.
boot_wcor_gap <- function(a, b, y, w, reps = 5000, seed = 2026, level = 0.95, y2 = y, signed = FALSE) {
  size <- if (signed) identity else abs
  gap <- function(i) size(wcor(a[i], y[i], w[i])) - size(wcor(b[i], y2[i], w[i]))
  set.seed(seed)
  draws <- replicate(reps, gap(sample.int(length(y), replace = TRUE)))
  q <- stats::quantile(draws, c((1 - level) / 2, 1 - (1 - level) / 2), names = FALSE)
  tibble::tibble(gap = gap(seq_along(y)), lo = q[1], hi = q[2])
}
