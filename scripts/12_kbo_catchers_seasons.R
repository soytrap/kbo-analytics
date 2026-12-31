# KBO catchers over several seasons, by the rules in docs/kbo-fielding-runs.md
# ("Rules for past seasons"): each season's table, the totals, and whether the
# results repeat, by the KBO's count of caught runners and by MLB's.
#
#   Rscript scripts/12_kbo_catchers_seasons.R            checks only
#   Rscript scripts/12_kbo_catchers_seasons.R checked    the results
#
# The first run lists names that are missing from a season, to be read before any
# result is shown: a misspelt name would quietly lose that season.
#
# Reads players_<season>.csv and teams_<season>.csv in data-raw/fielding/, plus
# movers.csv there: catchers whose name shows up with two teams. The second entry
# of 2024 and 2025, typed again from the source, is in data/second_entry/ under the
# same names (not in git).

invisible(lapply(list.files(here::here("R"), pattern = "\\.R$", full.names = TRUE), source))

seasons <- 2024:2026
known   <- 2026L      # its results were published before these rules were written
file <- function(...) here::here("data-raw", "fielding", paste0(...))
need <- c(file("players_", seasons, ".csv"), file("teams_", seasons, ".csv"))
gone <- basename(need[!file.exists(need)])
if (length(gone)) cli::cli_abort("Not entered yet: {.file {gone}}. The rules need all three seasons, so nothing is calculated.")

read_season <- function(kind, y) {
  d <- if (kind == "players") read_kbo_fielding(file("players_", y, ".csv")) else readr::read_csv(file("teams_", y, ".csv"), show_col_types = FALSE)
  if (!all(d$season == y)) cli::cli_abort("{kind}_{y}.csv holds another season than {y}.")
  d
}
fielders <- dplyr::bind_rows(lapply(seasons, read_season, kind = "players"))
teams    <- dplyr::bind_rows(lapply(seasons, read_season, kind = "teams"))
movers   <- readr::read_csv(file("movers.csv"), show_col_types = FALSE)
for (y in setdiff(seasons, known)) for (kind in c("players", "teams")) {
  again <- here::here("data", "second_entry", paste0(kind, "_", y, ".csv"))
  if (!file.exists(again)) cli::cli_abort("{.file {basename(again)}} hasn't been typed a second time yet ({.path data/second_entry}).")
  read <- function(p) readr::read_csv(p, col_types = readr::cols(.default = "c"))
  check_second_entry(read(file(kind, "_", y, ".csv")), read(again), basename(again))
}
check_team_rows(teams)
check_kbo_catchers(fielders, teams)

# The league's innings were entered earlier from another page, the pitching one.
league <- readr::read_csv(here::here("data-raw", "league_season", "kbo_league_pitching.csv"), show_col_types = FALSE)
sums <- dplyr::mutate(teams, outs = team_outs(teams)) |> dplyr::summarise(outs = sum(outs), .by = "season") |>
  dplyr::left_join(dplyr::transmute(league, season, league_outs = parse_ip_outs(ip)), by = "season")
wrong <- is.na(sums$league_outs) | sums$outs != sums$league_outs
if (any(wrong)) cli::cli_abort("The teams' outs don't add up to the league's innings in {.val {sums$season[wrong]}}.")

# Who is who, before anything is shown.
invisible(name_catchers(catcher_seasons(fielders), movers))
options(width = 200)
if (!"checked" %in% commandArgs(trailingOnly = TRUE)) {
  cli::cli_alert_success("The numbers add up for all three seasons.")
  cli::cli_alert_info("Names with 100 or more innings in one season and none in another. Typed differently, or really not there?")
  print(names_missing(fielders), n = 80)
  cli::cli_alert_info("If they're right, run this again with the word {.code checked}.")
  quit(status = 0)
}

show <- function(d) print(dplyr::mutate(d, dplyr::across(dplyr::ends_with("_outs"), ~ round(.x / 3)), dplyr::across(dplyr::contains("_runs") | dplyr::ends_with(c("_lo", "_hi")), ~ round(.x, 1))) |>
                            dplyr::rename(dplyr::any_of(c(inn = "inn_outs", before_inn = "before_outs"))), n = 90)
shared <- share_pitcher_cs(fielders, teams)

dplyr::filter(fielders, pos == "C") |>
  dplyr::summarise(catchers = dplyr::n(), sb = sum(sb), cs = sum(cs), outs = sum(inn_outs), .by = "season") |>
  dplyr::left_join(dplyr::summarise(teams, team_cs = sum(cs), .by = "season"), by = "season") |>
  dplyr::mutate(caught = round(cs / (sb + cs), 3), tries_per_9 = round((sb + cs) * 27 / outs, 2), uncredited = team_cs - cs) |> print()

second <- function(d, by, ...) dplyr::select(d, dplyr::all_of(by), ...)
runs <- kbo_catcher_runs(fielders) |>
  dplyr::left_join(second(kbo_catcher_runs(shared), c("season", "player", "team"), throw_runs_2 = throw_runs, verdict_2 = verdict), by = c("season", "player", "team"))
for (y in seasons) { cli::cli_h2("{y}"); show(dplyr::filter(runs, season == y) |> dplyr::select(-season, -block_lo, -block_hi)) }

cli::cli_h2("{min(seasons)}-{max(seasons)}, 1,000 innings or more (before = without {known})")
totals <- kbo_catcher_totals(fielders, movers, known) |>
  dplyr::left_join(second(kbo_catcher_totals(shared, movers, known), c("player", "team"), throw_runs_2 = throw_runs, verdict_2 = verdict, before_runs_2 = before_runs), by = c("player", "team"))
show(totals)

cli::cli_h2("The clear verdicts of {known}, and the two seasons before")
clear  <- clear_verdicts(fielders, known)
before <- verdicts_before(fielders, known, movers, clear) |>
  dplyr::left_join(second(verdicts_before(shared, known, movers, clear), c("player", "team"), compared_2 = compared, before_runs_2 = before_runs), by = c("player", "team"))
show(before)

cli::cli_h2("Does it repeat?")
pairs <- list("the KBO's count" = repeat_pairs(fielders, movers), "MLB's count" = repeat_pairs(shared, movers))
for (count in names(pairs)) {
  p <- pairs[[count]]
  if (nrow(p) < 4) { cli::cli_alert_info("By {count}: {nrow(p)} pair{?s} of seasons, too few for a correlation."); next }
  ci <- stats::cor.test(p$per_try, p$next_per_try, conf.level = 0.90)
  cli::cli_alert_info("By {count}: {nrow(p)} pairs of seasons, r = {round(ci$estimate, 2)}, 90% interval {round(ci$conf.int[1], 2)} to {round(ci$conf.int[2], 2)}.")
}

saveRDS(list(runs = runs, totals = totals, before = before, pairs = pairs), here::here("data", "kbo_catchers_seasons.rds"))
