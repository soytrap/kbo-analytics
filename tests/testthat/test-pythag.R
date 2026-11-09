test_that("equal runs scored and allowed means a .500 expectation", {
  expect_equal(pythag_win_pct(650, 650, 1.83), 0.5)
  expect_equal(pythag_win_pct(650, 650, 2), 0.5)
})

test_that("exponent 2 matches Bill James' original formula", {
  expect_equal(pythag_win_pct(800, 600, 2), 800^2 / (800^2 + 600^2))
})

test_that("Pythagenpat exponent rises with the run environment", {
  low  <- pythagenpat_exponent(rs = 550, ra = 550, g = 144)
  high <- pythagenpat_exponent(rs = 800, ra = 800, g = 144)
  expect_gt(high, low)
  # ~9 runs per game, typical of the KBO, gives an exponent near 1.88
  expect_equal(pythagenpat_exponent(650, 650, 144), (1300 / 144)^0.287)
})

test_that("draws are left out of win% and expected wins", {
  team <- tibble::tibble(g = 144, w = 70, l = 70, d = 4, r = 650, ra = 650)
  out <- add_pythag(team)
  expect_equal(out$decisions, 140)
  expect_equal(out$win_pct, 0.5)
  expect_equal(out$x_w, 70)
  expect_equal(out$luck_w, 0)
})

test_that("luck is actual minus expected wins", {
  out <- add_pythag(tibble::tibble(g = 144, w = 80, l = 60, d = 4, r = 600, ra = 650))
  expect_lt(out$x_w, 70)            # outscored, so expected below .500
  expect_equal(out$luck_w, 80 - out$x_w)
  expect_equal(out$x_w + out$x_l, out$decisions)
})

test_that("fixed exponent option is honored", {
  out <- add_pythag(tibble::tibble(g = 144, w = 80, l = 60, d = 4, r = 700, ra = 600),
                    method = "fixed", exponent = 2)
  expect_equal(out$exponent, 2)
  expect_equal(out$x_win_pct, 700^2 / (700^2 + 600^2))
})

test_that("exponent fit recovers the exponent that generated the data", {
  df <- tibble::tibble(r = c(800, 700, 650, 600, 550), ra = c(600, 650, 650, 700, 750))
  wp <- pythag_win_pct(df$r, df$ra, 1.9)
  df$w <- round(wp * 1e6)
  df$l <- 1e6 - df$w
  expect_equal(fit_pythag_exponent(df), 1.9, tolerance = 1e-3)
})
