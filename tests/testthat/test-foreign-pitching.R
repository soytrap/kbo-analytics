test_that("innings parse from KBO style, baseball notation and whole numbers", {
  expect_equal(parse_ip_outs(c("153 1/3", "153 2/3", "153.1", "153.2", "153", "2/3", "0")),
               c(460L, 461L, 460L, 461L, 459L, 2L, 0L))
  expect_true(all(is.na(parse_ip_outs(c("153.5", "abc", "", NA)))))
})

test_that("API innings convert to outs", {
  expect_equal(ip_to_outs(c("183.1", "200.0", "31.2", "7")), c(550L, 600L, 95L, 21L))
  expect_true(is.na(ip_to_outs("12.4")))
})

kbo_row <- function(...) {
  base <- tibble::tibble(
    season = 2018L, team_code = "OB", name_ko = "가상 투수", name_en = "Test Pitcher",
    mlbam_id = 1L, g = 30L, gs = 30L, ip = "180", bf = 750L, so = 150L, bb = 50L,
    hbp = 5L, hr = 15L, er = 60L, era_listed = 3.00, released = FALSE
  )
  utils::modifyList(base, list(...)) |> tibble::as_tibble()
}

test_that("a consistent row passes and gets outs", {
  out <- validate_kbo_pitching(kbo_row())
  expect_equal(out$outs, 540L)
})

test_that("an ERA that doesn't match ER and IP is caught", {
  expect_error_unwrapped(validate_kbo_pitching(kbo_row(er = 66L)), "ERA doesn't match")
})

test_that("ERA rounding to two decimals is accepted", {
  # 61 ER in 180 IP = 3.05
  expect_no_error(validate_kbo_pitching(kbo_row(er = 61L, era_listed = 3.05)))
  # 153 1/3 IP, 59 ER = 3.4637 -> 3.46
  expect_no_error(validate_kbo_pitching(kbo_row(ip = "153 1/3", er = 59L, era_listed = 3.46)))
})

test_that("SO + BB + HBP above BF is caught", {
  expect_error_unwrapped(validate_kbo_pitching(kbo_row(bf = 200L)), "more than BF")
})

test_that("rows still being filled in pass", {
  expect_no_error(validate_kbo_pitching(kbo_row(
    gs = NA, ip = NA, bf = NA, so = NA, bb = NA, hbp = NA, hr = NA, er = NA
  )))
})

test_that("unreadable innings are reported", {
  expect_error_unwrapped(validate_kbo_pitching(kbo_row(ip = "180.7")), "can't read IP")
})

test_that("debut season is the first KBO season, and trades in that year are summed", {
  kbo <- dplyr::bind_rows(
    kbo_row(season = 2018L, team_code = "OB", g = 10L, gs = 10L, bf = 200L, so = 40L,
            bb = 10L, hbp = 1L, hr = 4L, er = 20L, ip = "50", era_listed = 3.60),
    kbo_row(season = 2018L, team_code = "LT", g = 15L, gs = 15L, bf = 300L, so = 60L,
            bb = 15L, hbp = 2L, hr = 6L, er = 30L, ip = "75", era_listed = 3.60),
    kbo_row(season = 2019L, team_code = "LT")
  ) |>
    validate_kbo_pitching()
  d <- kbo_debuts(kbo)
  expect_equal(nrow(d), 1)
  expect_equal(d$debut_season, 2018L)
  expect_equal(d$g, 25L)
  expect_equal(d$bf, 500)
  expect_equal(d$team_code, "OB/LT")
})

test_that("the same MLB ID twice for one team and season is caught, whatever the spelling", {
  two <- dplyr::bind_rows(kbo_row(name_ko = "닉 킹엄"), kbo_row(name_ko = "닉 킹험"))
  expect_error_unwrapped(validate_kbo_pitching(two), "listed twice for the same team and season")
  traded <- dplyr::bind_rows(kbo_row(team_code = "OB"), kbo_row(team_code = "LT"))
  expect_no_error(validate_kbo_pitching(traded))
})

test_that("an unknown release flag stays unknown in the debut", {
  d <- kbo_debuts(validate_kbo_pitching(kbo_row(released = NA)))
  expect_true(is.na(d$released))
  two <- dplyr::bind_rows(kbo_row(team_code = "OB", released = NA),
                          kbo_row(team_code = "LT", released = TRUE)) |>
    validate_kbo_pitching()
  expect_true(kbo_debuts(two)$released)
})

test_that("rows with 0 games don't set the debut season", {
  kbo <- dplyr::bind_rows(
    kbo_row(season = 2014L, team_code = "KT", g = 0L, gs = 0L, bf = 0L, so = 0L,
            bb = 0L, hbp = 0L, hr = 0L, er = 0L, ip = "0"),
    kbo_row(season = 2015L, team_code = "KT", g = 17L, gs = 17L, bf = 400L, so = 70L,
            bb = 30L, hbp = 3L, hr = 10L, er = 50L, ip = "90", era_listed = 5.00)
  ) |>
    validate_kbo_pitching()
  d <- kbo_debuts(kbo)
  expect_equal(d$debut_season, 2015L)
  expect_equal(d$bf, 400)
})

test_that("MLB API splits parse and team-less total rows are dropped", {
  json <- jsonlite::read_json(test_path("fixtures", "mlb_pitching.json"), simplifyVector = FALSE)
  p <- parse_mlb_pitching(json, 123)
  expect_equal(nrow(p), 2)
  expect_setequal(p$level, c("AAA", "MLB"))
  aaa <- p[p$level == "AAA", ]
  expect_equal(aaa$outs, 422L)
  expect_equal(aaa$so, 135)
})

test_that("Mexican League seasons filed under AAA get their own level", {
  json <- jsonlite::read_json(test_path("fixtures", "mlb_pitching.json"), simplifyVector = FALSE)
  lmb <- json$stats[[1]]$splits[[1]]
  lmb$league <- list(id = 125L, name = "Mexican League")
  lmb$team$name <- "Sultanes de Monterrey"
  json$stats[[1]]$splits <- c(json$stats[[1]]$splits, list(lmb))
  p <- parse_mlb_pitching(json, 123)
  expect_equal(sum(p$level == "AAA"), 1)
  expect_equal(p$level[p$team == "Sultanes de Monterrey"], "LMB")
})

test_that("a player with no MLB or minor-league pitching gives zero rows", {
  expect_equal(nrow(parse_mlb_pitching(list(stats = list()), 1)), 0)
  expect_equal(nrow(parse_mlb_pitching(list(), 1)), 0)
})

test_that("pre-KBO features pool the seasons before the debut, by level", {
  json <- jsonlite::read_json(test_path("fixtures", "mlb_pitching.json"), simplifyVector = FALSE)
  pro <- parse_mlb_pitching(json, 123)
  debuts <- tibble::tibble(player_key = "123", mlbam_id = 123L, debut_season = 2017L)
  people <- tibble::tibble(mlbam_id = 123L, birth_date = as.Date("1990-07-01"), throws = "R")
  f <- pre_kbo_features(debuts, pro, people)
  expect_equal(f$aaa_bf, 600)
  expect_equal(f$aaa_k_pct, 135 / 600)
  expect_equal(f$aaa_bb_pct, (45 - 2) / 600)
  expect_equal(f$aaa_gb_rate, 180 / 300)
  expect_equal(f$mlb_career_ip, 31 / 3)
  expect_equal(f$age, 26L)  # turns 27 on July 1, after the June 30 cutoff

  # Seasons in or after the debut year don't count.
  late <- pre_kbo_features(dplyr::mutate(debuts, debut_season = 2016L), pro, people)
  expect_true(is.na(late$aaa_bf))
  expect_equal(late$mlb_career_ip, 0)
})
