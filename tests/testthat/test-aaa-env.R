env_fixture <- function() {
  tibble::tibble(
    season = 2019L, league = c("International League", "Pacific Coast League"), teams = c(14L, 16L),
    env_bf = c(1000, 1000), env_k_pct = c(0.20, 0.25), env_bb_pct = c(0.08, 0.10),
    env_hr_pct = c(0.02, 0.03), env_gb_rate = c(0.50, 0.40)
  )
}

aaa_rows <- function(...) {
  base <- tibble::tibble(player_key = "p1", season = 2019L, league = "International League",
                         bf = 400, so = 80, bb = 32, ibb = 0, hr = 8, go = 150, ao = 150)
  utils::modifyList(base, list(...)) |> tibble::as_tibble()
}

test_that("a pitcher at the league's rates is 0 points relative", {
  r <- aaa_relative_rates(aaa_rows(), env_fixture())
  expect_equal(r$aaa_k_rel, 0)
  expect_equal(r$aaa_bb_rel, 0)
  expect_equal(r$aaa_hr_rel, 0)
  expect_equal(r$aaa_gb_rel, 0)
})

test_that("the same raw line counts lower in the higher-strikeout league", {
  il  <- aaa_relative_rates(aaa_rows(), env_fixture())
  pcl <- aaa_relative_rates(aaa_rows(league = "Pacific Coast League"), env_fixture())
  expect_equal(pcl$aaa_k_rel, 0.20 - 0.25)
  expect_lt(pcl$aaa_k_rel, il$aaa_k_rel)
})

test_that("an unknown league falls back to that season's all-Triple-A average", {
  r <- aaa_relative_rates(aaa_rows(league = "American Association"), env_fixture())
  expect_equal(r$aaa_k_rel, 0.20 - 0.225)
})
