# Reading and checking the hand-filled team-season CSVs in
# data-raw/team_season/. Typos are the main risk with hand-copied numbers,
# so every file is checked against facts that must hold for a full league.

team_season_col_types <- readr::cols(
  season    = readr::col_integer(),
  team_code = readr::col_character(),
  g         = readr::col_integer(),
  w         = readr::col_integer(),
  l         = readr::col_integer(),
  d         = readr::col_integer(),
  r         = readr::col_integer(),
  ra        = readr::col_integer(),
  .default  = readr::col_character()
)

read_team_season_csv <- function(path) {
  df <- readr::read_csv(
    path,
    col_types = team_season_col_types,
    locale = readr::locale(encoding = "UTF-8"),
    progress = FALSE
  )
  validate_team_season(df, source = basename(path))
}

validate_team_season <- function(df, source = "team_season") {
  required <- c("season", "team_code", "g", "w", "l", "d", "r", "ra")
  missing_cols <- setdiff(required, names(df))
  if (length(missing_cols)) {
    cli::cli_abort("{source}: missing column{?s} {.field {missing_cols}}.")
  }

  if (anyNA(df[c("season", "team_code", "g", "w", "l", "d")])) {
    cli::cli_abort("{source}: season, team_code, g, w, l and d must all be filled in.")
  }

  bad_codes <- setdiff(df$team_code, kbo_teams$code)
  if (length(bad_codes)) {
    cli::cli_abort(c(
      "{source}: unknown team code{?s} {.val {bad_codes}}.",
      "i" = "Valid codes: {.val {kbo_teams$code}}."
    ))
  }

  dupes <- df |> dplyr::count(season, team_code) |> dplyr::filter(n > 1)
  if (nrow(dupes)) {
    cli::cli_abort("{source}: team listed twice in one season: {.val {dupes$team_code}}.")
  }

  bad_g <- df |> dplyr::filter(w + l + d != g)
  if (nrow(bad_g)) {
    cli::cli_abort("{source}: W + L + D doesn't equal G for {.val {bad_g$team_code}}.")
  }

  seasons <- df |>
    dplyr::group_by(season) |>
    dplyr::summarise(
      # Find blank teams first: summarise() lets later lines see earlier
      # results, so the sums below must not reuse the names r / ra.
      missing_runs = list(team_code[is.na(r) | is.na(ra)]),
      w_total  = sum(w),
      l_total  = sum(l),
      r_total  = sum(r, na.rm = TRUE),
      ra_total = sum(ra, na.rm = TRUE),
      .groups = "drop"
    )

  for (i in seq_len(nrow(seasons))) {
    s <- seasons[i, ]
    # Every win is somebody's loss.
    if (s$w_total != s$l_total) {
      cli::cli_abort("{source}: {s$season} league wins ({s$w_total}) and losses ({s$l_total}) don't match. A W or L is mistyped.")
    }
    missing <- s$missing_runs[[1]]
    if (length(missing)) {
      cli::cli_warn("{source}: {s$season} R/RA not filled in yet for {.val {missing}}.")
    } else if (s$r_total != s$ra_total) {
      # Every run scored is a run allowed by someone.
      cli::cli_abort(c(
        "{source}: {s$season} league runs scored ({s$r_total}) and allowed ({s$ra_total}) don't match.",
        "i" = "One of the R or RA numbers is probably mistyped."
      ))
    }
  }

  df
}
