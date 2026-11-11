# Loads every team-season CSV in data-raw/team_season/ into data/kbo.duckdb.
#
# Run it whenever you add or fix a CSV. In RStudio: open kbo-analytics.Rproj,
# open this file, click Source. From a terminal in the project folder:
#   Rscript scripts/01_load_team_seasons.R

invisible(lapply(list.files(here::here("R"), pattern = "\\.R$", full.names = TRUE), source))

files <- list.files(here::here("data-raw", "team_season"), pattern = "\\.csv$", full.names = TRUE)
if (!length(files)) cli::cli_abort("No CSVs found in {.path data-raw/team_season}.")

team_season <- purrr::map(files, read_team_season_csv) |> purrr::list_rbind()

# League pitching totals (data-raw/league_season/), used by the
# foreign-pitcher study to compare each pitcher with his league that year.
league <- read_league_pitching_csv(here::here("data-raw", "league_season", "kbo_league_pitching.csv"))

con <- kbo_connect()
n <- write_team_season(con, team_season)
db_replace(con, "league_pitching", league)
DBI::dbDisconnect(con)

cli::cli_alert_success(
  "Loaded {n} team-season{?s} ({length(unique(team_season$season))} season{?s}) into {.path {kbo_db_path()}}."
)
cli::cli_alert_success("Loaded league pitching totals for {length(league$season)} season{?s}: {.val {sort(league$season)}}.")
