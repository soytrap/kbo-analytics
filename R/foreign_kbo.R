# The hand-maintained KBO side of the foreign-pitcher study:
# data-raw/foreign_players/kbo_pitching.csv, one row per foreign pitcher per
# KBO team-season. Seeded from Wikipedia, completed by hand from each
# player's KBO record page (see data-raw/README.md).

kbo_pitching_col_types <- readr::cols(
  season     = readr::col_integer(),
  team_code  = readr::col_character(),
  name_ko    = readr::col_character(),
  name_en    = readr::col_character(),
  mlbam_id   = readr::col_integer(),
  g          = readr::col_integer(),
  gs         = readr::col_integer(),
  ip         = readr::col_character(),
  bf         = readr::col_integer(),
  so         = readr::col_integer(),
  bb         = readr::col_integer(),
  hbp        = readr::col_integer(),
  hr         = readr::col_integer(),
  er         = readr::col_integer(),
  era_listed = readr::col_double(),
  released   = readr::col_logical(),
  .default   = readr::col_character()
)

# Innings as people write them -> outs.
#   "153 1/3" (KBO site style), "153.1" (baseball notation), "153" -> 459/460
parse_ip_outs <- function(ip) {
  ip <- stringr::str_squish(as.character(ip))
  out <- rep(NA_integer_, length(ip))

  frac <- stringr::str_match(ip, "^(\\d+)\\s+([12])/3$")
  ok <- !is.na(frac[, 1])
  out[ok] <- as.integer(frac[ok, 2]) * 3L + as.integer(frac[ok, 3])

  only_frac <- stringr::str_match(ip, "^([12])/3$")
  ok <- !is.na(only_frac[, 1])
  out[ok] <- as.integer(only_frac[ok, 2])

  dotted <- stringr::str_match(ip, "^(\\d+)(?:\\.([012]))?$")
  ok <- !is.na(dotted[, 1])
  out[ok] <- as.integer(dotted[ok, 2]) * 3L + dplyr::coalesce(as.integer(dotted[ok, 3]), 0L)

  out
}

read_kbo_pitching_csv <- function(path) {
  df <- readr::read_csv(path, col_types = kbo_pitching_col_types,
                        locale = readr::locale(encoding = "UTF-8"), progress = FALSE)
  validate_kbo_pitching(df, source = basename(path))
}

validate_kbo_pitching <- function(df, source = "kbo_pitching") {
  required <- c("season", "team_code", "name_ko", "mlbam_id", "g", "ip", "bf",
                "so", "bb", "hbp", "hr", "er", "era_listed")
  missing_cols <- setdiff(required, names(df))
  if (length(missing_cols)) cli::cli_abort("{source}: missing column{?s} {.field {missing_cols}}.")

  if (anyNA(df[c("season", "team_code", "name_ko")])) {
    cli::cli_abort("{source}: every row needs season, team_code and name_ko.")
  }
  bad_codes <- setdiff(df$team_code, kbo_teams$code)
  if (length(bad_codes)) cli::cli_abort("{source}: unknown team code{?s} {.val {bad_codes}}.")

  dupes <- df |> dplyr::count(season, team_code, name_ko) |> dplyr::filter(n > 1)
  if (nrow(dupes)) {
    cli::cli_abort("{source}: listed twice for the same team and season: {.val {dupes$name_ko}}.")
  }
  # The same pitcher under two Korean spellings (닉 킹엄 / 닉 킹험) slips past
  # the name check, so check the MLB ID too.
  id_dupes <- df |> dplyr::filter(!is.na(mlbam_id)) |> dplyr::count(season, team_code, mlbam_id) |> dplyr::filter(n > 1)
  if (nrow(id_dupes)) {
    cli::cli_abort("{source}: MLB ID {.val {id_dupes$mlbam_id}} listed twice for the same team and season (two spellings?).")
  }

  df$outs <- parse_ip_outs(df$ip)
  bad_ip <- df$name_ko[!is.na(df$ip) & is.na(df$outs)]
  if (length(bad_ip)) {
    cli::cli_abort("{source}: can't read IP for {.val {bad_ip}}. Use \"153 1/3\" or \"153.1\".")
  }

  row_id <- function(rows) paste0(rows$name_ko, " (", rows$season, ")")
  fail <- function(rows, why) {
    if (nrow(rows)) cli::cli_abort("{source}: {why} for {.val {row_id(rows)}}.")
  }

  # Batters faced must cover every strikeout, walk and hit batter.
  fail(dplyr::filter(df, !is.na(bf), so + bb + hbp > bf), "SO + BB + HBP is more than BF")
  fail(dplyr::filter(df, !is.na(gs), !is.na(g), gs > g), "GS is more than G")

  # The ERA the source printed must match ER and IP, which catches a
  # mistyped ER or IP. KBO rounds ERA to two decimals.
  era_check <- dplyr::filter(df, !is.na(er), !is.na(outs), outs > 0, !is.na(era_listed)) |>
    dplyr::filter(abs(round(er * 27 / outs, 2) - era_listed) > 0.011)
  fail(era_check, "ERA doesn't match ER and IP")

  df
}

# A pitcher's first KBO season (any team). Players without an MLB ID are
# keyed by their Korean name. Rows recorded with 0 games don't count: a
# player signed and released before pitching, KT's 2014 Futures League
# year, or the earlier team in a combined mid-season line.
kbo_debuts <- function(kbo) {
  kbo |>
    dplyr::filter(is.na(g) | g > 0) |>
    dplyr::mutate(player_key = dplyr::coalesce(as.character(mlbam_id), name_ko)) |>
    dplyr::group_by(player_key) |>
    dplyr::mutate(debut_season = min(season)) |>
    dplyr::ungroup() |>
    dplyr::filter(season == debut_season) |>
    # A mid-season trade in the debut year gives two rows; add them up.
    dplyr::group_by(player_key, debut_season, mlbam_id) |>
    dplyr::summarise(
      name_ko    = dplyr::first(name_ko),
      name_en    = dplyr::first(name_en),
      team_code  = paste(unique(team_code), collapse = "/"),
      dplyr::across(c(g, gs, outs, bf, so, bb, hbp, hr, er), ~ sum(.x)),
      era_listed = if (dplyr::n() == 1) dplyr::first(era_listed) else NA_real_,
      # Unknown stays unknown: only a row marked TRUE or FALSE settles it.
      released   = if (any(released %in% TRUE)) TRUE else if (all(is.na(released))) NA else FALSE,
      .groups = "drop"
    )
}
