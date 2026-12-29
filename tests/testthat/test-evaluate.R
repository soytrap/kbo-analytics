# The checks shared by the reports. Made-up pitchers, not real data.

fake_pro <- function() tibble::tribble(
  ~mlbam_id, ~season, ~level, ~go, ~ao,
  1L,        2018L,   "AAA",  50,  50,
  1L,        2019L,   "AAA",  10,  50,
  2L,        2019L,   "AAA",  10,  50,
  3L,        2021L,   "AAA",  60,  40,
  3L,        2019L,   "MLB",  30,  30
) |>
  dplyr::mutate(g = 10, gs = 10, outs = 150, bf = 200, h = 40, hr = 5, bb = 15, ibb = 0, hbp = 2, so = 40, r = 20, er = 18,
                league = "International League")

test_that("the 2019 Triple-A ground-ball counts are left out, and nothing else is", {
  debuts <- tibble::tibble(player_key = c("a", "b", "c"), mlbam_id = 1:3, debut_season = c(2020L, 2020L, 2022L))
  people <- tibble::tibble(mlbam_id = 1:3, birth_date = as.Date("1992-01-01"), throws = "R")
  before <- pre_kbo_features(debuts, fake_pro(), people)
  after  <- correct_ground_balls(before, fake_pro(), people)
  expect_equal(before$aaa_gb_rate, c(60 / 160, 10 / 60, 0.6))
  expect_equal(after$aaa_gb_rate, c(0.5, NA, 0.6))       # 2018 alone; nothing left; untouched
  same <- setdiff(names(before), "aaa_gb_rate")
  expect_equal(after[same], before[same])
})

test_that("a trend shared by both columns doesn't count within seasons", {
  season <- rep(1:4, each = 25)
  set.seed(1)
  x <- season + rnorm(100, sd = 0.3); y <- season + rnorm(100, sd = 0.3)
  w <- rep(100, 100)
  expect_gt(wcor(x, y, w), 0.8)
  expect_lt(abs(boot_wcor_within(x, y, w, season, reps = 50)$r), 0.25)
})

test_that("removing group means uses the weights", {
  out <- remove_group_mean(c(1, 3, 10, 10), c("a", "a", "b", "b"), c(3, 1, 1, 1))
  expect_equal(out, c(-0.5, 1.5, 0, 0))
})

test_that("rmse_difference is zero for identical forecasts and signed the right way", {
  d <- tibble::tibble(actual = c(0.01, 0.05, -0.02), bf = c(100, 300, 200), a = actual, b = actual + 0.02)
  expect_equal(rmse_difference(d, "a", "a", reps = 50)$diff, 0)
  r <- rmse_difference(d, "a", "b", reps = 50)
  expect_equal(c(r$diff, r$lo, r$hi), c(-2, -2, -2))
})

test_that("rolling_line uses earlier debuts only", {
  d <- tibble::tibble(debut_season = c(1, 1, 1, 2, 2), bf = 100, x = c(1, 2, 3, 4, 5),
                      y = c(2, 4, 6, 100, 200))
  out <- rolling_line(d, "y", "x", 2)
  expect_equal(out$line, c(8, 10))      # the 100 and 200 being forecast don't reach the fit
  expect_equal(out$actual, c(100, 200))
})
