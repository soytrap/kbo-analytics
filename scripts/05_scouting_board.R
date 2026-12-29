# Builds the scouting board for next KBO season (Stage B of the study):
# who is available, and what the model predicts for each of them.
#
#   Rscript scripts/05_scouting_board.R              (today's board)
#   Rscript scripts/05_scouting_board.R 2026-11-17   (the board as of a date)
#
# Run 01 and 03 first. What it asks MLB's Stats API for:
#   - one request: every transaction since March 1 of last season (who became a
#     free agent, who has signed since)
#   - three requests: team lists (which level each team is)
#   - two requests per season: Triple-A league totals for the two seasons
#     before the target season
#   - one request per free-agent pitcher: the year-by-year record, the same
#     request the KBO roster uses, cached forever
# Raw MLB data stays in data/ (not in git). The dated board, which is this
# study's own output, is written to boards/.

invisible(lapply(list.files(here::here("R"), pattern = "\\.R$", full.names = TRUE), source))

target_season <- 2027L                       # the KBO season being scouted
train_last    <- 2025L                       # last KBO season the models learn from. The 2027 board was first saved
                                             # before any 2026 line was entered, and its forecasts don't change.
args  <- commandArgs(trailingOnly = TRUE)
as_of <- if (length(args)) as.Date(args[[1]]) else Sys.Date()   # the board's date; also the cache tag

# --- Who is available, and their records -------------------------------------
cli::cli_alert_info("Building the free-agent pool as of {as_of} (about one request per new pitcher, one per second).")
inputs <- board_inputs(target_season, as_of, cache_tag = as_of, progress = TRUE)
pool <- inputs$pool; pro <- inputs$pro; people <- inputs$people
cli::cli_alert_info(paste(
  "{inputs$n_transactions} transactions since {inputs$window_start}: {nrow(pool)} pitchers from MLB, Triple-A or",
  "Double-A teams became free agents; {sum(!is.na(pool$signed_date))} have signed with an MLB club since."
))

# Triple-A league averages for the two seasons the features use.
env_new <- purrr::map(c(target_season - 2L, target_season - 1L), aaa_team_pitching) |>
  purrr::list_rbind() |>
  aaa_league_env()

con <- kbo_connect()
env_old <- tibble::as_tibble(DBI::dbGetQuery(con, "SELECT * FROM aaa_league_env"))
env <- dplyr::bind_rows(dplyr::anti_join(env_old, env_new, by = c("season", "league")), env_new) |>
  dplyr::arrange(season, league)
db_replace(con, "aaa_league_env", env)
db_replace(con, "board_pool", dplyr::mutate(pool, as_of = as_of, target_season = target_season))
db_replace(con, "board_pro", pro)
db_replace(con, "board_people", people)

# --- Score ---------------------------------------------------------------------
tbl <- function(x) tibble::as_tibble(DBI::dbGetQuery(con, paste("SELECT * FROM", x)))
kbo <- tbl("kbo_foreign_pitching"); kbo_pro <- tbl("mlb_milb_pitching"); kbo_people <- tbl("mlb_people")
league <- tbl("league_pitching")
DBI::dbDisconnect(con)

known <- read_known_signings(here::here("data-raw", "scouting", "known_signings.csv"))
board <- build_board(
  pool = board_status(pool, known), pro = pro, people = people, env = env,
  kbo = dplyr::filter(kbo, season <= train_last), kbo_pro = kbo_pro, kbo_people = kbo_people, league = league,
  target_season = target_season
)
board$board$former_kbo <- board$board$mlbam_id %in% kbo$mlbam_id   # 2026 pitchers have been there too

# The dated record of the forecast: every scored pitcher and what the model
# predicted, which is this study's own output. The pitchers' MLB and Triple-A
# statistics are left out on purpose (MLB's data isn't republished here);
# they stay in data/ and can be rebuilt. Rates are fractions relative to the
# KBO league (0.052 = 5.2 points above it).
snapshot <- board$board |>
  dplyr::select(group, rank, mlbam_id, name, age, throws, role, status, available, former_kbo,
                pred_k, k_lo, k_hi, pred_bb, bb_lo, bb_hi, pred_kbb, kbb_lo, kbb_hi, p_beat_typical,
                in_profile, out_reason) |>
  dplyr::mutate(dplyr::across(where(is.double), ~ round(.x, 4))) |>
  dplyr::mutate(as_of = as_of, target_season = target_season, .before = 1)

out_dir <- here::here("boards", target_season)
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)
out_path <- file.path(out_dir, sprintf("board-%s.csv", as_of))
# A board from an earlier day is the record of what was forecast then, so it
# is never rewritten. (Today's board can be rerun, say after adding a KBO
# signing to known_signings.csv.)
if (file.exists(out_path) && as_of < Sys.Date()) {
  cli::cli_abort(c(
    "{.path {out_path}} is the dated record of an earlier forecast; not overwriting it.",
    i = "Run without a date to write today's board."
  ))
}
readr::write_csv(snapshot, out_path, na = "")

main <- dplyr::filter(board$board, group == "Starters and swingmen")
cli::cli_alert_success(paste(
  "Wrote {.path {out_path}}: {nrow(board$board)} pitchers scored.",
  "{nrow(main)} starters and swingmen fit the profile of past KBO signings ({sum(main$available)} unsigned),",
  "plus {sum(board$board$group == 'Relievers')} relievers."
))
