# Backtest of the scouting board: rebuild the board for past offseasons from
# what was known on its date, then compare it with what KBO clubs did.
#
#   Rscript scripts/06_backtest_board.R
#
# Run 01, 03 and 05 first. For each target season it builds the board as of
# November 17 of the year before, the same calendar date as the live 2027
# board, with models trained only on earlier debuts.
#
# What it asks MLB's Stats API for, per past offseason: one transactions
# request, three team lists, and one year-by-year record per free-agent
# pitcher (about 450-525 each; pitchers in several pools are fetched once).
# All cached. Results go to data/kbo.duckdb, outside git.

invisible(lapply(list.files(here::here("R"), pattern = "\\.R$", full.names = TRUE), source))

targets <- 2022:2025       # every season whose debuts are fully entered, with an offseason feed
board_day <- "11-17"       # month-day of each board, as for the live board

con <- kbo_connect()
tbl <- function(x) tibble::as_tibble(DBI::dbGetQuery(con, paste("SELECT * FROM", x)))
kbo <- tbl("kbo_foreign_pitching"); kbo_pro <- tbl("mlb_milb_pitching"); kbo_people <- tbl("mlb_people")
league <- tbl("league_pitching"); env <- tbl("aaa_league_env")

results <- purrr::map(targets, function(target) {
  as_of <- as.Date(sprintf("%d-%s", target - 1L, board_day))
  cli::cli_alert_info("{target} board as of {as_of}: building the free-agent pool.")
  inputs <- board_inputs(target, as_of, progress = TRUE)
  r <- backtest_board(inputs, kbo = kbo, kbo_pro = kbo_pro, kbo_people = kbo_people, league = league, env = env)
  s <- r$signings
  cli::cli_alert_success(paste(
    "{target}: {nrow(inputs$pool)} free-agent pitchers, {r$meta$n_main} starters and swingmen on the board;",
    "{nrow(s)} KBO debuts, {sum(s$on_board)} of them on the board."
  ))
  r
})

meta     <- purrr::map(results, "meta") |> purrr::list_rbind()
boards   <- purrr::map(results, "board") |> purrr::list_rbind()
# When each debut was signed: a November board can only be judged on the
# offseason signings; mid-season pickups replace a pitcher who got hurt or
# was released, months later.
signings <- purrr::map(results, "signings") |> purrr::list_rbind() |>
  dplyr::left_join(dplyr::select(read_signing_timing(), season, mlbam_id, signed_when = signed, signed_date = date,
                                 timing_source = source),
                   by = c(target_season = "season", "mlbam_id"))
untimed <- dplyr::filter(signings, is.na(signed_when) | signed_when == "unknown")
if (nrow(untimed)) cli::cli_warn("No signing timing for {.val {untimed$name_en}}; add them to signing_timing.csv.")

db_replace(con, "backtest_meta", meta)
db_replace(con, "backtest_signings", signings)
db_replace(con, "backtest_boards", boards)
DBI::dbDisconnect(con)

on <- dplyr::filter(signings, on_board, signed_when == "offseason")
cli::cli_alert_success(paste(
  "Backtest of {length(targets)} offseasons ({min(targets)}-{max(targets)}): {nrow(signings)} KBO debuts,",
  "{sum(signings$scored)} with enough Triple-A to score, {sum(signings$on_board)} on that winter's board",
  "({nrow(on)} of them signed in the offseason, average place {round(mean(on$pctile, na.rm = TRUE), 2)};",
  "raw Triple-A K-BB% sort {round(mean(on$pctile_raw, na.rm = TRUE), 2)})."
))
