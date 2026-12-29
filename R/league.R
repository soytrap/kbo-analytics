# KBO league pitching totals, one row per season, hand-entered from the
# 합계 (total) row of KBO's team pitching table: data-raw/league_season/
# kbo_league_pitching.csv. The study uses these to compare a pitcher with
# the league that year (K%, BB%, HR% and ERA all move with the run
# environment).
#
# bf (batters faced) isn't on the pitching table. The league total equals
# league plate appearances (PA) on the team batting table, so it's taken
# from there.

league_pitching_col_types <- readr::cols(
  season     = readr::col_integer(),
  bf         = readr::col_integer(),
  ip         = readr::col_character(),
  h          = readr::col_integer(),
  hr         = readr::col_integer(),
  bb         = readr::col_integer(),
  hbp        = readr::col_integer(),
  so         = readr::col_integer(),
  r          = readr::col_integer(),
  er         = readr::col_integer(),
  era_listed = readr::col_double(),
  .default   = readr::col_character()
)

read_league_pitching_csv <- function(path) {
  df <- readr::read_csv(path, col_types = league_pitching_col_types,
                        locale = readr::locale(encoding = "UTF-8"), progress = FALSE)
  validate_league_pitching(df, source = basename(path))
}

validate_league_pitching <- function(df, source = "league_pitching") {
  if (anyNA(df$season) || anyDuplicated(df$season)) {
    cli::cli_abort("{source}: every row needs a season, and each season appears once.")
  }
  df$outs <- parse_ip_outs(df$ip)
  bad <- function(rows, why) {
    if (nrow(rows)) cli::cli_abort("{source}: {why} for {.val {rows$season}}.")
  }
  bad(dplyr::filter(df, !is.na(ip), is.na(outs)), "can't read IP (use \"12773 2/3\" or \"12773.2\")")
  bad(dplyr::filter(df, !is.na(bf), so + bb + hbp > bf), "SO + BB + HBP is more than BF")
  bad(dplyr::filter(df, !is.na(r), !is.na(er), er > r), "ER is more than R")
  bad(
    dplyr::filter(df, !is.na(er), !is.na(outs), !is.na(era_listed)) |>
      dplyr::filter(abs(round(er * 27 / outs, 2) - era_listed) > 0.011),
    "ERA doesn't match ER and IP"
  )
  df |>
    dplyr::mutate(
      k_pct  = so / bf,
      bb_pct = bb / bf,
      hr_pct = hr / bf
    )
}
