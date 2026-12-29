# Saves the model's forecasts for a season's KBO debuts before their results
# are entered, so the test on that season can't be adjusted afterwards.
#
#   Rscript scripts/08_forecast_debuts.R          (the 2026 debuts)
#
# Run 01 and 03 first. Makes no requests. Writes two files to boards/<season>/,
# and never overwrites them:
#   forecast-<date>.csv        one row per debut with 100+ Triple-A batters faced
#   forecast-<date>-model.csv  one row: what the models were trained on, their
#                              error estimates, and the averages to beat
# Rates are fractions relative to the KBO league (0.052 = 5.2 points above it).
# The pitchers' MLB and Triple-A statistics are left out on purpose.
#
# How the forecasts will be scored is set out in docs/2026-forward-test.md.

invisible(lapply(list.files(here::here("R"), pattern = "\\.R$", full.names = TRUE), source))

target <- 2026L

# Check the CSV, not the database: it's where results are typed first.
csv <- read_kbo_pitching_csv(here::here("data-raw", "foreign_players", "kbo_pitching.csv"))
entered <- entered_results(csv, target)
if (nrow(entered)) {
  cli::cli_abort(c(
    "{nrow(entered)} of the {target} debuts already {?has/have} results in {.path kbo_pitching.csv}: {.val {entered$name_en}}.",
    i = "A forecast saved now wouldn't come before the results."
  ))
}
out_dir <- here::here("boards", target)
earlier <- list.files(out_dir, pattern = "^forecast-.*\\.csv$")
if (length(earlier)) {
  cli::cli_abort("The {target} forecast is already saved ({.path {earlier}}); not writing another.")
}

con <- kbo_connect(read_only = TRUE)
tbl <- function(x) tibble::as_tibble(DBI::dbGetQuery(con, paste("SELECT * FROM", x)))
f <- forecast_debuts(
  kbo = tbl("kbo_foreign_pitching"), kbo_pro = tbl("mlb_milb_pitching"), kbo_people = tbl("mlb_people"),
  league = tbl("league_pitching"), env = tbl("aaa_league_env"), target = target
)
DBI::dbDisconnect(con)

# Every debut in the CSV must be accounted for, or the database is out of date.
n_csv <- sum(kbo_debuts(csv)$debut_season == target)
if (f$model$n_forecasts + f$model$n_not_scored != n_csv) {
  cli::cli_abort("The CSV has {n_csv} debuts for {target}, the database a different number. Rerun {.file scripts/03_fetch_mlb_history.R}.")
}

dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)
stamp <- function(d) dplyr::mutate(d, saved_on = Sys.Date(), .before = 1)
path <- file.path(out_dir, sprintf("forecast-%s.csv", Sys.Date()))
f$forecasts |>
  dplyr::mutate(dplyr::across(where(is.double), ~ round(.x, 4))) |>
  stamp() |>
  readr::write_csv(path, na = "")
f$model |>
  dplyr::mutate(dplyr::across(where(is.double), ~ signif(.x, 6))) |>
  stamp() |>
  readr::write_csv(sub("\\.csv$", "-model.csv", path), na = "")
cli::cli_alert_success(paste(
  "Wrote {.path {path}}: {nrow(f$forecasts)} forecasts for {target}, from models trained on",
  "{f$model$n_train} debuts ({f$model$train_first}-{f$model$train_last}). {f$model$n_not_scored} debuts have too little Triple-A to score."
))
