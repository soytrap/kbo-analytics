# Builds the scouting board for next KBO season (Stage B of the study):
# who is available, and what the model predicts for each of them.
#
#   Rscript scripts/05_scouting_board.R
#
# Run 01 and 03 first. What it asks MLB's Stats API for:
#   - one request: every transaction since the season ended (who became a
#     free agent, who has signed since)
#   - three requests: team lists (which level each team is)
#   - two requests per season: Triple-A league totals for the two seasons
#     before the target season
#   - one request per free-agent pitcher: his year-by-year record, the same
#     request the KBO roster uses, cached forever
# Raw MLB data stays in data/ (not in git). The dated board, which is this
# study's own output, is written to boards/.

invisible(lapply(list.files(here::here("R"), pattern = "\\.R$", full.names = TRUE), source))

target_season <- 2027L                       # the KBO season being scouted
as_of         <- Sys.Date()                  # the board's date; also the cache tag
window_start  <- as.Date(sprintf("%d-09-21", target_season - 1L))  # end of the minor-league season

# --- Who is available -------------------------------------------------------
tx <- mlb_transactions(window_start, as_of, cache_tag = as_of)
teams <- purrr::imap(c(MLB = 1, AAA = 11, AA = 12), function(sport, level) {
  dplyr::mutate(mlb_teams(sport, target_season - 1L), level = level)
}) |> purrr::list_rbind()

pool <- free_agent_pitchers(tx, teams)
cli::cli_alert_info(paste(
  "{nrow(tx)} transactions since {window_start}: {nrow(pool)} pitchers from MLB, Triple-A or Double-A",
  "teams became free agents; {sum(!is.na(pool$signed_date))} have signed with an MLB club since."
))

# --- Their records ------------------------------------------------------------
cli::cli_alert_info("Fetching history for {nrow(pool)} pitchers (about one per second the first time).")
pro <- purrr::map(pool$mlbam_id, mlb_pitching_history, .progress = TRUE) |> purrr::list_rbind()
people <- mlb_people(pool$mlbam_id)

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
  kbo = kbo, kbo_pro = kbo_pro, kbo_people = kbo_people, league = league,
  target_season = target_season
)

# The dated record of the forecast: every scored pitcher and what the model
# predicted for him, which is this study's own output. His MLB and Triple-A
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
readr::write_csv(snapshot, out_path, na = "")

main <- dplyr::filter(board$board, group == "Starters and swingmen")
cli::cli_alert_success(paste(
  "Wrote {.path {out_path}}: {nrow(board$board)} pitchers scored.",
  "{nrow(main)} starters and swingmen fit the profile of past KBO signings ({sum(main$available)} unsigned),",
  "plus {sum(board$board$group == 'Relievers')} relievers."
))
