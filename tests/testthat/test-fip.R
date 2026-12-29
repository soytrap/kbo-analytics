# Triple-A FIP and xFIP. Made-up pitchers and leagues, not real data.

fake_totals <- function() tibble::tibble(
  season = 2018L, team_id = 1:2, team = c("A", "B"), league = c("International League", "Pacific Coast League"),
  outs = c(4000, 4000), bf = 5800, so = c(1200, 1100), bb = c(450, 500), ibb = 5, hbp = 60, hr = c(120, 180),
  er = c(560, 700), go = 1300, ao = 1200
)
fake_batted <- function() tibble::tibble(season = 2018L, team_id = 1:2, bip = 4100, fb = c(1400, 1500), ld = 800, gb = 1800)

one_season <- function(...) {
  base <- tibble::tibble(mlbam_id = 1L, season = 2018L, level = "AAA", league = "International League", team = "A",
                         outs = 300, bf = 420, hr = 10, bb = 30, hbp = 4, so = 90, er = 45)
  tibble::as_tibble(utils::modifyList(base, list(...)))
}
batted_row <- function(...) {
  base <- tibble::tibble(mlbam_id = 1L, season = 2018L, level = "AAA", league = "International League", team = "A",
                         bip = 296, fb = 100, ld = 56, gb = 140)
  tibble::as_tibble(utils::modifyList(base, list(...)))
}
debut <- tibble::tibble(player_key = "p", mlbam_id = 1L, debut_season = 2019L)

test_that("the constant makes each league's FIP equal its ERA", {
  t <- fake_totals(); env <- aaa_fip_env(t, fake_batted())
  expect_equal(fip_core(t$hr, t$bb, t$hbp, t$so, t$outs) + env$env_fip_const, t$er * 27 / t$outs)
})

test_that("a pitcher who matches the league has FIP- and xFIP- of 100", {
  t <- fake_totals()[1, ]; b <- fake_batted()[1, ]
  env <- aaa_fip_env(fake_totals(), fake_batted())
  same <- one_season(outs = t$outs, bf = t$bf, hr = t$hr, bb = t$bb, hbp = t$hbp, so = t$so, er = t$er)
  f <- aaa_fip_features(debut, same, batted_row(bip = b$bip, fb = b$fb, ld = b$ld, gb = b$gb), env)
  expect_equal(c(f$aaa_fip_minus, f$aaa_xfip_minus), c(100, 100))
  expect_equal(c(f$aaa_fip_rel, f$aaa_xfip_rel), c(0, 0))
})

test_that("FIP and xFIP match a hand calculation", {
  env <- aaa_fip_env(fake_totals(), fake_batted())
  f <- aaa_fip_features(debut, one_season(), batted_row(), env)
  const <- 560 * 27 / 4000 - (13 * 120 + 3 * 510 - 2 * 1200) / (4000 / 3)
  expect_equal(f$aaa_fip, (13 * 10 + 3 * 34 - 180) / 100 + const)
  expect_equal(f$aaa_xfip, (13 * 100 * 120 / 1400 + 3 * 34 - 180) / 100 + const)
})

test_that("xFIP ignores a pitcher's own home runs, and FIP doesn't", {
  env <- aaa_fip_env(fake_totals(), fake_batted())
  few <- aaa_fip_features(debut, one_season(hr = 2), batted_row(), env)
  many <- aaa_fip_features(debut, one_season(hr = 25), batted_row(), env)
  expect_equal(few$aaa_xfip, many$aaa_xfip)
  expect_lt(few$aaa_fip, many$aaa_fip)
})

test_that("only Triple-A seasons in the window count, each against its own league", {
  env <- aaa_fip_env(fake_totals(), fake_batted())
  pro <- dplyr::bind_rows(one_season(), one_season(league = "Pacific Coast League", team = "B", outs = 150),
                          one_season(season = 2016L), one_season(level = "MLB", league = "American League"), one_season(season = 2019L))
  bat <- dplyr::bind_rows(batted_row(), batted_row(league = "Pacific Coast League", team = "B"))
  f <- aaa_fip_features(debut, pro, bat, env)
  expect_equal(f$aaa_fip_ip, 150)
  expect_equal(f$aaa_lg_era, (560 * 27 / 4000 * 300 + 700 * 27 / 4000 * 150) / 450)
})

test_that("batted balls count hits as well as outs, and pop-ups as fly balls", {
  st <- list(ballsInPlay = 170, flyOuts = 42, flyHits = 19, popOuts = 6, popHits = 1, lineOuts = 7, lineHits = 30,
             groundOuts = 43, groundHits = 22)
  b <- batted_balls(st)
  expect_equal(c(b$bip, b$fb, b$ld, b$gb), c(170, 68, 37, 65))
  expect_true(is.na(batted_balls(list(ballsInPlay = 10))$fb))
})

test_that("a repeated Triple-A row is refused, a repeated Mexican League row isn't", {
  env <- aaa_fip_env(fake_totals(), fake_batted())
  expect_error_unwrapped(aaa_fip_features(debut, one_season(), dplyr::bind_rows(batted_row(), batted_row()), env), "repeat")
  lmb <- batted_row(level = "LMB", league = "Mexican League")
  expect_equal(nrow(aaa_fip_features(debut, one_season(), dplyr::bind_rows(batted_row(), lmb, lmb), env)), 1)
})

test_that("boot_wcor_gap compares sizes of correlations, whatever their sign", {
  set.seed(3)
  y <- stats::rnorm(200); w <- rep(1, 200)
  close <- y + stats::rnorm(200, sd = 0.3); loose <- y + stats::rnorm(200, sd = 3)
  expect_equal(boot_wcor_gap(close, -close, y, w, reps = 20)$gap, 0)
  g <- boot_wcor_gap(-close, loose, y, w, reps = 200)
  expect_gt(g$lo, 0)
})

test_that("boot_wcor_gap can compare each number with its own outcome", {
  set.seed(4)
  y <- stats::rnorm(200); w <- rep(1, 200)
  noise <- stats::rnorm(200)
  # b tracks y2 exactly and y not at all, so only y2 makes the two level.
  expect_equal(boot_wcor_gap(y, noise, y, w, reps = 20, y2 = noise)$gap, 0)
  expect_gt(boot_wcor_gap(y, noise, y, w, reps = 200)$lo, 0.5)
})

test_that("a signed gap counts a link in the wrong direction as worse than none", {
  set.seed(5)
  y <- stats::rnorm(200); w <- rep(1, 200)
  expect_equal(boot_wcor_gap(y, -y, y, w, reps = 20)$gap, 0)
  expect_equal(boot_wcor_gap(y, -y, y, w, reps = 20, signed = TRUE)$gap, 2)
})
