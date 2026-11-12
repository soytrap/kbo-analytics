league_row <- function() {
  tibble::tibble(season = 2099L, bf = 1000L, so = 200L, bb = 90L, hbp = 10L, hr = 20L,
                 er = 100L, outs = 750L)
}

test_that("league FIP equals league ERA by construction", {
  lg <- league_rates(league_row())
  expect_equal(lg$lg_era, 100 * 27 / 750)
  league_as_pitcher <- tibble::tibble(debut_season = 2099L, bf = 1000, so = 200, bb = 90,
                                      hbp = 10, hr = 20, outs = 750)
  o <- kbo_outcomes(league_as_pitcher, league_row())
  expect_equal(o$kbo_fip, lg$lg_era)
  expect_equal(o$kbo_fip_minus, 100)
  expect_equal(o$kbo_k_rel, 0)
  expect_equal(o$kbo_kbb_rel, 0)
})

test_that("rates relative to league are in percentage points", {
  p <- tibble::tibble(debut_season = 2099L, bf = 500, so = 125, bb = 30, hbp = 5, hr = 8, outs = 375)
  o <- kbo_outcomes(p, league_row())
  expect_equal(o$kbo_k_rel, 0.25 - 0.20)
  expect_equal(o$kbo_kbb_rel, (125 - 30) / 500 - (200 - 90) / 1000)
})

test_that("weighted correlation matches cor() with equal weights and ignores NAs", {
  x <- c(1, 2, 3, 4, 5, NA); y <- c(2, 1, 4, 3, 6, 1); w <- rep(1, 6)
  expect_equal(wcor(x, y, w), stats::cor(x[1:5], y[1:5]))
  b <- boot_wcor(x, y, w, reps = 200)
  expect_equal(b$n, 5)
  expect_true(b$lo <= b$r && b$r <= b$hi)
})
