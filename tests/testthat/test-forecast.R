# Uses synthetic_world() from test-backtest.R's definitions, sourced here so the
# file also runs on its own.
exprs <- parse(test_path("test-backtest.R"))
for (e in exprs) if (is.call(e) && identical(e[[1]], as.name("<-")) && identical(e[[2]], as.name("synthetic_world"))) eval(e)

run_forecast <- function(w) {
  forecast_debuts(w$kbo, w$kbo_pro, w$kbo_people, w$league, w$env, target = 2020L, study_first = 2014L)
}

test_that("forecasts don't change with the target season's results or anything later", {
  w <- synthetic_world()
  a <- run_forecast(w)
  expect_equal(nrow(a$forecasts), 12L)
  expect_equal(a$model$train_last, 2019L)
  expect_equal(a$model$n_train, 72L)

  w2 <- w
  w2$kbo <- dplyr::mutate(w$kbo, so = dplyr::if_else(season == 2020L, bf, so), bb = dplyr::if_else(season == 2020L, 0, bb))
  later <- dplyr::filter(w2$kbo, season == 2020L) |> dplyr::mutate(season = 2021L, mlbam_id = mlbam_id + 9000L)
  w2$kbo <- dplyr::bind_rows(w2$kbo, later)
  late <- dplyr::filter(w$kbo_pro, season == 2019L) |> dplyr::mutate(season = 2020L, so = bf, bb = 0)
  w2$kbo_pro <- dplyr::bind_rows(w$kbo_pro, late)
  w2$league <- dplyr::mutate(w$league, so = dplyr::if_else(season == 2020L, 20000L, so))
  w2$env <- dplyr::mutate(w$env, env_k_pct = dplyr::if_else(season >= 2020L, 0.40, env_k_pct))
  b <- run_forecast(w2)
  expect_equal(a$forecasts, b$forecasts)
  expect_equal(a$model, b$model)
})

test_that("forecasts match the backtest's predictions for the same season", {
  w <- synthetic_world()
  f <- run_forecast(w)$forecasts
  bt <- backtest_board(w$inputs, kbo = w$kbo, kbo_pro = w$kbo_pro, kbo_people = w$kbo_people,
                       league = w$league, env = w$env, study_first = 2014L)$signings
  bt <- bt[match(f$mlbam_id, bt$mlbam_id), ]
  expect_equal(f$pred_k, bt$pred_k)
  expect_equal(f$pred_bb, bt$pred_bb)
  expect_equal(f$line_k, bt$line_k)
  expect_equal(f$line_kbb, bt$line_kbb)
})

test_that("entered_results finds typed-in lines and ignores blank and zero ones", {
  k <- tibble::tibble(
    season = c(2026L, 2026L, 2026L, 2025L), name_en = c("Blank", "Zero", "Entered", "Earlier"),
    g = c(NA, 0L, NA, 20L), outs = c(NA, 0L, NA, 300L), bf = c(NA, 0L, NA, 400L), so = c(NA, 0L, 55L, 90L),
    bb = c(NA, 0L, NA, 30L), hbp = c(NA, 0L, NA, 3L), hr = c(NA, 0L, NA, 8L), er = c(NA, 0L, NA, 40L), era_listed = c(NA, NA, NA, 3.6)
  )
  expect_equal(entered_results(k, 2026L)$name_en, "Entered")
})

test_that("score_forecasts weights by batters faced and checks the intervals", {
  fc <- tibble::tibble(mlbam_id = 1:2, name_en = c("A", "B"), pred_k = c(0.02, 0.04), pred_bb = c(0, 0),
                       pred_kbb = c(0.02, 0.04), line_k = c(0, 0), line_bb = c(0, 0), line_kbb = c(0, 0))
  m <- tibble::tibble(target_season = 2026L, base5_k = 0.03, base5_bb = 0.01, kbb_tau2 = 0.0001, kbb_sigma2 = 0.01)
  lg <- tibble::tibble(season = 2026L, bf = 1000, so = 200, bb = 100, hbp = 10, hr = 20, er = 100, outs = 700)
  # A: 300 batters, K 22% (+2 points), BB 10% (0). B: 100 batters, K 30% (+10), BB 10% (0).
  kbo <- tibble::tibble(season = 2026L, mlbam_id = 1:2, bf = c(300, 100), so = c(66, 30), bb = c(30, 10))
  s <- score_forecasts(fc, m, kbo, lg, reps = 200)
  get <- function(o, me) s$scores$rmse[s$scores$outcome == o & s$scores$method == me]
  expect_equal(get("k", "model"), sqrt((300 * 0 + 100 * 0.06^2) / 400))
  expect_equal(get("k", "one_line"), sqrt((300 * 0.02^2 + 100 * 0.10^2) / 400))
  expect_equal(get("k", "recent_average"), sqrt((300 * 0.01^2 + 100 * 0.07^2) / 400))
  expect_equal(get("kbb", "recent_average"), sqrt((300 * 0^2 + 100 * 0.08^2) / 400))
  # Half-widths: about 1.5 points for A and 1.8 for B, so A is inside and B isn't.
  expect_equal(s$pitchers$inside, c(TRUE, FALSE))
  expect_equal(s$inside, 1L)

  # Two stints in one season are one result, and a missing result stops the scoring.
  split_line <- dplyr::bind_rows(kbo[2, ], tibble::tibble(season = 2026L, mlbam_id = 1L, bf = c(100, 200), so = c(26, 40), bb = c(10, 20)))
  expect_equal(score_forecasts(fc, m, split_line, lg, reps = 10)$scores, s$scores)
  expect_error(score_forecasts(fc, m, kbo[1, ], lg), "every forecast has to be scored")
})
