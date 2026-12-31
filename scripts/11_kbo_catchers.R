# KBO catchers: estimated throwing and blocking runs for one season, by the rules
# in docs/kbo-fielding-runs.md.
#
#   Rscript scripts/11_kbo_catchers.R [season]
#
# Reads data-raw/fielding/players_<season>.csv (the KBO's player fielding page) and
# teams_<season>.csv (its team fielding page; for 2026 plus innings from team pitching).

invisible(lapply(list.files(here::here("R"), pattern = "\\.R$", full.names = TRUE), source))

args   <- commandArgs(trailingOnly = TRUE)
season <- if (length(args)) as.integer(args[1]) else 2026L
if (season %in% 2024:2025) cli::cli_abort("Use {.file scripts/12_kbo_catchers_seasons.R}: the rules for past seasons need all three together.")
file   <- function(kind) {
  path <- here::here("data-raw", "fielding", paste0(kind, "_", season, ".csv"))
  if (!file.exists(path)) cli::cli_abort("No {.path {path}} yet. data-raw/README.md says what goes in it.")
  path
}

fielders <- read_kbo_fielding(file("players"))
teams    <- readr::read_csv(file("teams"), show_col_types = FALSE)
if (!all(c(fielders$season, teams$season) == season)) cli::cli_abort("The files hold another season than {season}.")
check_team_rows(teams)
check_kbo_catchers(fielders, teams)
runs <- kbo_catcher_runs(fielders)
# The second version, with MLB's count of caught stealing. Only a changed verdict matters.
mlb_count <- kbo_catcher_runs(share_pitcher_cs(fielders, teams)) |> dplyr::select(season, player, team, throw_runs_mlb = throw_runs, verdict_mlb = verdict)
runs <- dplyr::left_join(runs, mlb_count, by = c("season", "player", "team"))

n_c <- sum(fielders$pos == "C")
lg  <- dplyr::filter(fielders, pos == "C") |> dplyr::summarise(sb = sum(sb), cs = sum(cs))
tries <- lg$sb + lg$cs
cli::cli_alert_info("{season}: {n_c} catcher lines; {lg$cs} of {tries} runners caught ({scales::percent(lg$cs / tries, 0.1)}).")
cli::cli_alert_info("{sum(teams$cs) - lg$cs} more were caught without a catcher being credited.")
cli::cli_alert_info("{round(tries * 27 / sum(team_outs(teams)), 2)} tried per nine innings (MLB test seasons: 0.69 to 0.96).")
options(width = 200)
print(dplyr::mutate(runs, inn = round(inn_outs / 3), tries_per_9 = round((sb + cs) * 27 / inn_outs, 2), dplyr::across(dplyr::contains("_runs") | dplyr::ends_with(c("_lo", "_hi")), ~ round(.x, 1)),
                    .keep = "unused", .after = role), n = 60)
saveRDS(runs, here::here("data", paste0("kbo_catchers_", season, ".rds")))
