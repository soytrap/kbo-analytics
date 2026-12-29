# Scores the saved forecasts for a season's KBO debuts against what happened.
#
#   Rscript scripts/09_score_forecasts.R          (the 2026 debuts)
#
# Run 01 and 03 first, once the season's stat lines and league totals are in.
# Makes no requests and never changes the saved forecast. Writes
# boards/<season>/results.csv: each pitcher's forecast, the two simple
# forecasts it has to beat, and the actual rates (fractions relative to the KBO
# league). The rules are in docs/2026-forward-test.md.

invisible(lapply(list.files(here::here("R"), pattern = "\\.R$", full.names = TRUE), source))

target <- 2026L
dir <- here::here("boards", target)
model_file <- list.files(dir, pattern = "^forecast-.*-model\\.csv$", full.names = TRUE)
if (length(model_file) != 1) cli::cli_abort("Expected one saved forecast in {.path {dir}}, found {length(model_file)}.")
model <- readr::read_csv(model_file, show_col_types = FALSE)
forecasts <- readr::read_csv(sub("-model\\.csv$", ".csv", model_file), show_col_types = FALSE)

con <- kbo_connect(read_only = TRUE)
tbl <- function(x) tibble::as_tibble(DBI::dbGetQuery(con, paste("SELECT * FROM", x)))
s <- score_forecasts(forecasts, model, tbl("kbo_foreign_pitching"), tbl("league_pitching"))
DBI::dbDisconnect(con)

timing <- read_signing_timing() |> dplyr::filter(season == target) |> dplyr::select(mlbam_id, signed)
p <- dplyr::left_join(s$pitchers, timing, by = "mlbam_id")

pts <- function(x) sprintf("%.2f", 100 * x)
show <- function(d) {
  d |>
    dplyr::mutate(rmse = pts(rmse)) |>
    dplyr::select(-bias) |>
    tidyr::pivot_wider(names_from = method, values_from = rmse) |>
    as.data.frame() |>
    print(row.names = FALSE)
}
cat("\nWeighted RMSE, percentage points (lower is better)\n"); show(s$scores)
cat("\nAverage miss, forecast minus actual, points\n")
s$scores |> dplyr::mutate(bias = pts(bias)) |> dplyr::select(outcome, method, bias) |>
  tidyr::pivot_wider(names_from = method, values_from = bias) |> as.data.frame() |> print(row.names = FALSE)
cat("\nShare of redraws in which the model is ahead\n"); print(as.data.frame(s$ahead), row.names = FALSE, digits = 2)
cat(sprintf("\n80%% intervals for K-BB%%: %d of %d inside\n", s$inside, s$n))
cat("\nShown, not used to judge:\n")
for (g in c("role", "signed")) {
  purrr::iwalk(split(p, p[[g]]), function(d, nm) { cat("\n", nm, "\n", sep = ""); show(s$score_rows(d)) })
}

p |>
  dplyr::arrange(dplyr::desc(pred_kbb)) |>
  dplyr::select(target_season, team_code, mlbam_id, name_en, name_ko, role, signed, bf,
                pred_k, line_k, base5_k, act_k, pred_bb, line_bb, base5_bb, act_bb,
                pred_kbb, line_kbb, base5_kbb, act_kbb, kbb_lo_bf, kbb_hi_bf, inside) |>
  dplyr::mutate(dplyr::across(where(is.double) & !c(mlbam_id, bf, target_season), ~ round(.x, 4))) |>
  readr::write_csv(file.path(dir, "results.csv"), na = "")
cli::cli_alert_success("Wrote {.path {file.path(dir, 'results.csv')}}.")
