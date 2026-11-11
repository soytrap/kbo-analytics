league_row <- function(...) {
  # 2025 KBO league totals (team pitching 합계 row; BF = league PA).
  base <- tibble::tibble(
    season = 2025L, bf = 55996L, ip = "12773 2/3", h = 12824L, hr = 1191L,
    bb = 5123L, hbp = 806L, so = 11024L, r = 6813L, er = 6115L, era_listed = 4.31
  )
  utils::modifyList(base, list(...)) |> tibble::as_tibble()
}

test_that("the real 2025 totals pass and give league rates", {
  out <- validate_league_pitching(league_row())
  expect_equal(out$outs, 38321L)
  expect_equal(out$k_pct, 11024 / 55996)
  expect_equal(round(out$bb_pct, 3), 0.091)
})

test_that("a mistyped ER is caught by the ERA check", {
  expect_error_unwrapped(validate_league_pitching(league_row(er = 6151L)), "ERA doesn't match")
})

test_that("BF too small for SO + BB + HBP is caught", {
  expect_error_unwrapped(validate_league_pitching(league_row(bf = 15000L)), "more than BF")
})

test_that("a season can only appear once", {
  expect_error_unwrapped(
    validate_league_pitching(dplyr::bind_rows(league_row(), league_row())),
    "each season appears once"
  )
})

test_that("the committed league file validates", {
  df <- read_league_pitching_csv(here::here("data-raw", "league_season", "kbo_league_pitching.csv"))
  expect_true(2025L %in% df$season)
})
