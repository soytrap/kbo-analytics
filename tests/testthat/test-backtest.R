# A small synthetic world: foreign pitchers who debuted in the KBO 2014-2020
# after Triple-A careers, and a free-agent pool for the 2020 board. Built
# from a fixed seed so the tests are repeatable.
synthetic_world <- function(seed = 7, per_season = 12, target = 2020L) {
  set.seed(seed)
  seasons <- 2014:2020
  n <- per_season * length(seasons)
  ids <- 1000L + seq_len(n)
  debut <- rep(seasons, each = per_season)
  talent_k <- stats::rnorm(n, 0, 0.04)
  talent_bb <- stats::rnorm(n, 0, 0.02)

  # Two Triple-A seasons before each debut, plus one after (which must never be used).
  pro_rows <- function(id, season, tk, tb, level = "AAA") {
    bf <- round(stats::runif(1, 250, 650))
    tibble::tibble(
      mlbam_id = id, season = as.integer(season), level = level,
      league = if (id %% 2) "International League" else "Pacific Coast League",
      g = 25, gs = 20, outs = round(bf * 0.7), bf = bf, h = round(bf * 0.22), hr = round(bf * 0.03),
      bb = round(bf * (0.09 + tb)), ibb = 1, hbp = 3, so = round(bf * (0.21 + tk)),
      r = round(bf * 0.12), er = round(bf * 0.11), go = round(bf * 0.3), ao = round(bf * 0.3)
    )
  }
  kbo_pro <- purrr::pmap(list(ids, debut, talent_k, talent_bb), function(id, d, tk, tb) {
    dplyr::bind_rows(pro_rows(id, d - 2L, tk, tb), pro_rows(id, d - 1L, tk, tb), pro_rows(id, d + 1L, tk, tb, "MLB"))
  }) |> purrr::list_rbind()

  bf_kbo <- round(stats::runif(n, 300, 750))
  kbo <- tibble::tibble(
    season = debut, team_code = "OB", name_ko = paste("투수", ids), name_en = paste("Pitcher", ids),
    mlbam_id = ids, g = 25L, gs = 25L, outs = round(bf_kbo * 0.72), bf = bf_kbo,
    so = round(bf_kbo * (0.19 + 0.5 * talent_k + stats::rnorm(n, 0, 0.02))),
    bb = round(bf_kbo * (0.085 + 0.5 * talent_bb + stats::rnorm(n, 0, 0.01))),
    hbp = 5, hr = round(bf_kbo * 0.025), er = round(bf_kbo * 0.1), era_listed = NA_real_, released = FALSE
  )
  kbo_people <- tibble::tibble(mlbam_id = ids,
                               birth_date = as.Date(sprintf("%d-03-01", debut - sample(25:32, n, replace = TRUE))),
                               throws = ifelse(ids %% 3 == 0, "L", "R"))
  league <- tibble::tibble(season = seasons, bf = 50000L, so = 9500L, bb = 4500L, hbp = 600L, hr = 1200L,
                           er = 5500L, outs = 37500L)
  env <- tidyr::expand_grid(season = 2008:2025, league = c("International League", "Pacific Coast League")) |>
    dplyr::mutate(teams = 15L, env_bf = 80000,
                  env_k_pct = 0.19 + 0.003 * (season - 2008) + ifelse(league == "Pacific Coast League", -0.01, 0),
                  env_bb_pct = 0.09, env_hr_pct = 0.03, env_gb_rate = 0.5)
  kbo_pro$go <- round(kbo_pro$go * stats::runif(nrow(kbo_pro), 0.7, 1.3))

  # The 2020 free-agent pool: the 2020 debut class (as if they were free
  # agents that November) plus 30 others.
  others <- 5000L + 1:30
  pool_ids <- c(ids[debut == target], others)
  pool_pro <- dplyr::bind_rows(
    dplyr::filter(kbo_pro, mlbam_id %in% pool_ids),
    purrr::map(others, function(id) {
      dplyr::bind_rows(pro_rows(id, target - 2L, stats::rnorm(1, 0, 0.04), stats::rnorm(1, 0, 0.02)),
                       pro_rows(id, target - 1L, stats::rnorm(1, 0, 0.04), stats::rnorm(1, 0, 0.02)))
    }) |> purrr::list_rbind()
  )
  pool_people <- dplyr::bind_rows(
    dplyr::filter(kbo_people, mlbam_id %in% pool_ids),
    tibble::tibble(mlbam_id = others, birth_date = as.Date(sprintf("%d-03-01", target - 29L)), throws = "R")
  )
  pool <- tibble::tibble(
    mlbam_id = pool_ids, name = paste("Pitcher", pool_ids), fa_date = as.Date(sprintf("%d-11-02", target - 1L)),
    last_team = "AAA Club", last_level = "AAA", last_org = "MLB Club", how = "Minor-league free agent",
    signed_date = as.Date(NA), signed_team = NA_character_, signed_note = NA_character_
  )
  inputs <- list(target_season = target, as_of = as.Date(sprintf("%d-11-17", target - 1L)),
                 window_start = as.Date(sprintf("%d-09-21", target - 1L)), n_transactions = 999L,
                 pool = pool, pro = pool_pro, people = pool_people)
  list(kbo = kbo, kbo_pro = kbo_pro, kbo_people = kbo_people, league = league, env = env, inputs = inputs)
}

run_backtest <- function(w) {
  backtest_board(w$inputs, kbo = w$kbo, kbo_pro = w$kbo_pro, kbo_people = w$kbo_people,
                 league = w$league, env = w$env, study_first = 2014L)
}

test_that("list_place ranks against the others and gives a percentile", {
  p <- list_place(0.05, c(0.08, 0.06, 0.01, -0.02))
  expect_equal(p$list_n, 5L)
  expect_equal(p$would_rank, 3L)
  expect_equal(p$pctile, 1 - 2 / 4)
  expect_equal(list_place(0.10, c(0.01, 0.02))$pctile, 1)
  expect_equal(list_place(-0.10, c(0.01, 0.02))$pctile, 0)
  expect_true(is.na(list_place(0.05, numeric())$pctile))
})

test_that("no look-ahead: the target season's results never change its board", {
  w <- synthetic_world()
  a <- run_backtest(w)

  # Rewrite every 2020 KBO line, and add Triple-A and MLB seasons from 2020
  # on (after the board's date) for everyone.
  w2 <- w
  w2$kbo <- dplyr::mutate(w$kbo,
    so = dplyr::if_else(season == 2020L, round(bf * 0.40), so),
    bb = dplyr::if_else(season == 2020L, round(bf * 0.02), bb))
  late <- dplyr::filter(w$kbo_pro, season == 2019L) |> dplyr::mutate(season = 2020L, so = bf, bb = 0)
  w2$kbo_pro <- dplyr::bind_rows(w$kbo_pro, late)
  # ...and the target season's KBO league totals and Triple-A averages.
  w2$league <- dplyr::mutate(w$league, so = dplyr::if_else(season == 2020L, 20000L, so))
  w2$env <- dplyr::mutate(w$env, env_k_pct = dplyr::if_else(season >= 2020L, 0.40, env_k_pct))
  w2$inputs$pro <- dplyr::bind_rows(w$inputs$pro, dplyr::filter(late, mlbam_id %in% w$inputs$pool$mlbam_id))
  b <- run_backtest(w2)

  expect_equal(a$meta$n_train, b$meta$n_train)
  expect_equal(a$board$pred_kbb, b$board$pred_kbb)
  expect_equal(a$board$rank, b$board$rank)
  expect_equal(a$signings$pred_kbb, b$signings$pred_kbb)
  expect_equal(a$signings$pctile, b$signings$pctile)
  # ...while the scored outcome does see the new 2020 results.
  expect_false(isTRUE(all.equal(a$signings$kbo_k_rel, b$signings$kbo_k_rel)))
})

test_that("the backtest trains on earlier seasons and scores the target season's debuts", {
  w <- synthetic_world()
  r <- run_backtest(w)
  expect_equal(r$meta$train_first, 2014L)
  expect_equal(r$meta$train_last, 2019L)
  expect_equal(r$meta$n_train, 72L)                     # 6 seasons x 12
  expect_equal(nrow(r$signings), 12L)
  expect_true(all(r$signings$in_pool))
  expect_true(all(r$signings$target_season == 2020L))
  on <- dplyr::filter(r$signings, on_board)
  expect_true(all(on$pctile >= 0 & on$pctile <= 1))
  # The pitchers it ranks are the pool, minus none dropped silently.
  expect_equal(nrow(r$board) + 0L, sum(dplyr::coalesce(
    pre_kbo_features(dplyr::transmute(w$inputs$pool, player_key = as.character(mlbam_id), mlbam_id, debut_season = 2020L),
                     w$inputs$pro, w$inputs$people, env = w$env)$aaa_bf, 0) >= 100))
})

test_that("a pitcher signed by an MLB club before the board date isn't counted as on the board", {
  w <- synthetic_world()
  gone <- w$inputs$pool$mlbam_id[1]
  w$inputs$pool$signed_date[1] <- as.Date("2019-11-10")
  w$inputs$pool$signed_team[1] <- "Some MLB Club"
  r <- run_backtest(w)
  s <- dplyr::filter(r$signings, mlbam_id == gone)
  expect_true(s$in_pool)
  expect_false(s$available)
  expect_false(s$on_board)
  # ...and isn't in the lists the others are ranked against.
  expect_true(all(is.na(r$board$list_rank[r$board$mlbam_id == gone])))
  expect_equal(r$meta$n_signed_by_date, as.integer(sum(r$board$in_profile & r$board$mlbam_id == gone)))
})

test_that("the naive sort ranks by raw Triple-A K-BB% on the same lists", {
  w <- synthetic_world()
  r <- run_backtest(w)
  on <- dplyr::filter(r$signings, on_board)
  expect_true(all(on$pctile_raw >= 0 & on$pctile_raw <= 1))
  lst <- dplyr::filter(r$board, group == "Starters and swingmen", available, in_profile)
  top <- lst$mlbam_id[which.max(lst$aaa_kbb_pct)]
  expect_equal(lst$list_rank_raw[lst$mlbam_id == top], 1L)
})

test_that("a pitcher outside the pool is still scored but not placed as a pool signing", {
  w <- synthetic_world()
  gone <- w$inputs$pool$mlbam_id[1]
  w$inputs$pool <- dplyr::filter(w$inputs$pool, mlbam_id != gone)
  r <- run_backtest(w)
  s <- dplyr::filter(r$signings, mlbam_id == gone)
  expect_false(s$in_pool)
  expect_false(s$on_board)
  expect_false(is.na(s$pred_kbb))
})

test_that("fix_2019 leaves the faulty 2019 ground outs out of the training data, and is off by default", {
  w <- synthetic_world()
  w$kbo_pro <- dplyr::mutate(w$kbo_pro, go = dplyr::if_else(season == 2019L & level == "AAA", round(go / 3), go))
  board <- function(...) build_board(
    pool = board_status(w$inputs$pool), pro = w$inputs$pro, people = w$inputs$people, env = w$env,
    kbo = w$kbo, kbo_pro = w$kbo_pro, kbo_people = w$kbo_people, league = w$league,
    target_season = 2021L, study_first = 2014L, ...)$past
  as_run <- board(); fixed <- board(fix_2019 = TRUE)
  y20 <- as_run$debut_season == 2020L                   # the class whose window holds 2019
  only_2018 <- dplyr::filter(w$kbo_pro, season == 2018L, level == "AAA")
  only_2018 <- only_2018[match(fixed$mlbam_id[y20], only_2018$mlbam_id), ]
  expect_equal(fixed$aaa_gb_rate[y20], only_2018$go / (only_2018$go + only_2018$ao))
  expect_true(all(as_run$aaa_gb_rate[y20] < fixed$aaa_gb_rate[y20]))
  expect_equal(fixed$aaa_gb_rate[!y20], as_run$aaa_gb_rate[!y20])
  expect_equal(fixed$aaa_k_pct, as_run$aaa_k_pct)
})
