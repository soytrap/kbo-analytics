# Estimated fielding runs. Made-up teams and players, not real data.

two_teams <- function(...) {
  base <- tibble::tibble(season = 2099L, team = c("A", "B"), ip_outs = 4300, bf = 6000, h = 1400, hr = 170, bb = 500,
                         hbp = 60, so = 1300, go = 1350, ao = 1400)
  tibble::as_tibble(utils::modifyList(base, list(...)))
}
lineup <- function(...) {
  pos <- c("1B", "2B", "3B", "SS", "LF", "CF", "RF", "C")
  d <- tidyr::expand_grid(season = 2099L, team = c("A", "B"), pos = pos)
  d$player <- paste0(d$team, d$pos)
  d$inn_outs <- 4300
  d$po <- c(1200, 260, 90, 210, 280, 380, 290, 1300)[match(d$pos, pos)]
  d$a  <- c(90, 420, 300, 400, 8, 6, 8, 70)[match(d$pos, pos)]
  d$dp <- c(110, 90, 25, 88, 1, 1, 1, 8)[match(d$pos, pos)]
  d$e <- 10; d$pb <- 8; d$sb <- 80; d$cs <- 25
  d
}
flat <- stats::setNames(rep(1, 7), c(infield, outfield))

test_that("identical teams come out exactly average by every method", {
  r <- range_estimates(lineup(), two_teams(), flat)
  expect_equal(max(abs(as.matrix(r[names(range_methods)]))), 0)
  expect_equal(max(abs(dp_estimates(lineup(), two_teams())$est_dp_runs)), 0)
  expect_equal(max(abs(as.matrix(catcher_estimates(lineup())[c("est_throw_runs", "est_block_runs")]))), 0)
})

test_that("extra plays at one position help that player only", {
  f <- lineup(); f$a[f$player == "ASS"] <- 440
  r <- range_estimates(f, two_teams(), flat)
  for (m in names(range_methods)) {
    expect_gt(r[[m]][r$player == "ASS"], 0)
    expect_lt(r[[m]][r$player == "BSS"], 0)
    expect_equal(r[[m]][!r$pos %in% "SS"], rep(0, 12))
  }
  # Judged on balls in play: 40 more than the other team's, half above average.
  expect_equal(r$est_bip[r$player == "ASS"], 20)
})

test_that("a second baseman's double plays don't count as range", {
  f <- lineup(); i <- f$player == "A2B"
  f$a[i] <- f$a[i] + 15; f$dp[i] <- f$dp[i] + 15
  expect_equal(range_estimates(f, two_teams(), flat)$est_bip, rep(0, 14))
})

test_that("innings are shared out: a half-season player is judged on half the chances", {
  f <- lineup()
  half <- dplyr::filter(f, player == "ASS") |> dplyr::mutate(inn_outs = 2150, a = 200, po = 105, dp = 44, e = 5)
  f <- dplyr::bind_rows(dplyr::filter(f, player != "ASS"), half, dplyr::mutate(half, player = "ASS2"))
  r <- range_estimates(f, two_teams(), flat)
  expect_equal(r$est_hits[r$pos == "SS"], c(0, 0, 0))
})

test_that("a ground-ball staff raises what's expected of infielders and lowers it for outfielders", {
  r <- range_estimates(lineup(), two_teams(go = c(1500, 1200), ao = c(1250, 1550)), flat)
  a <- dplyr::filter(r, team == "A")
  expect_true(all(a$est_hits_gb[a$pos %in% infield] < 0) && all(a$est_hits_gb[a$pos %in% outfield] > 0))
  expect_true(all(a$est_reg[a$pos %in% infield] < 0) && all(a$est_reg[a$pos %in% outfield] > 0))
  expect_equal(a$est_hits, rep(0, 7))        # this method doesn't look at it
})

test_that("catchers: a caught steal beyond the league rate is worth 0.65, a passed ball avoided 0.25", {
  f <- lineup(); f$cs[f$player == "AC"] <- 35; f$sb[f$player == "AC"] <- 70; f$pb[f$player == "AC"] <- 4
  est <- catcher_estimates(f)
  a <- dplyr::filter(est, player == "AC")
  expect_equal(a$est_throw_runs, 0.65 * (35 - 60 / 210 * 105))
  expect_equal(a$est_block_runs, 0.25 * (6 - 4))
})

test_that("names are compared without accents, suffixes or punctuation", {
  expect_equal(plain_name(c("Ronald Acu\u00f1a Jr.", "Ke'Bryan Hayes", "Michael A. Taylor")),
               c("ronald acuna", "kebryan hayes", "michael a taylor"))
  expect_equal(plain_name(c("J. T. Realmuto", "J.T. Realmuto", "J. D. Davis")), c("jt realmuto", "jt realmuto", "jd davis"))
  expect_equal(drop_middle_initial(c("michael a taylor", "jt realmuto", "michael taylor", "elly de la cruz")),
               c("michael taylor", "jt realmuto", "michael taylor", "elly de la cruz"))
})

# A made-up FRV file in Savant's layout.
write_frv <- function(d, path) {
  out <- tibble::tibble(total_runs = d$range, inf_of_runs = NA, range_runs = d$range, arm_runs = NA, dp_runs = 0,
                        fielding_runs_prevented_on_rec1b = NA, catching_runs = NA, framing_runs = NA, throwing_runs = NA,
                        blocking_runs = NA, outs_total = d$outs, id = seq_len(nrow(d)), name = d$name, year = d$year, position = d$position)
  for (k in 2:9) out[[paste0("outs_", k)]] <- ifelse(d$position == k, d$outs, 0)
  readr::write_csv(out, path, na = "")
  out
}

test_that("Savant's file is read, and position numbers become names", {
  p <- withr::local_tempfile(fileext = ".csv")
  write_frv(tibble::tibble(range = c(5.5, -2), outs = c(3000, 2500), name = c("Acu\u00f1a Jr., Ronald", "Hayes, Ke'Bryan"),
                           year = 2023, position = c(9, 5)), p)
  d <- read_frv(p)
  expect_equal(d$pos, c("RF", "3B"))
  expect_equal(d$name_key, c("ronald acuna", "kebryan hayes"))
  expect_equal(d$frv_range, c(5.5, -2))
  expect_error_unwrapped(read_frv(file.path(tempdir(), "none.csv")), "No FRV file")
})

test_that("a file in the wrong layout is refused, not half used", {
  p <- withr::local_tempfile(fileext = ".csv")
  ok <- write_frv(tibble::tibble(range = c(5.5, -2), outs = c(3000, 2500), name = c("A, B", "C, D"), year = 2023, position = c(9, 5)), p)
  bad <- function(d) { readr::write_csv(d, p, na = ""); p }
  # Innings at every position together, not at this one.
  expect_error_unwrapped(read_frv(bad(dplyr::mutate(ok, outs_total = outs_total + c(400, 0)))), "isn't the outs at that position")
  # One row per team for a traded player.
  expect_error_unwrapped(read_frv(bad(dplyr::bind_rows(ok, dplyr::mutate(ok[1, ], outs_total = 900, outs_9 = 900)))), "split by team")
  # A tiny row that disagrees isn't used, so it doesn't matter.
  tiny <- dplyr::mutate(ok[1, ], id = 99, outs_total = 3, outs_9 = 2)
  expect_equal(nrow(read_frv(bad(dplyr::bind_rows(ok, tiny)))), 3)
  # A typographic minus sign isn't a number, and must not become a blank.
  expect_error_unwrapped(read_frv(bad(dplyr::mutate(ok, range_runs = c("5.5", "\u22122")))), "aren't numbers")
  # Not grouped by position at all.
  expect_error_unwrapped(read_frv(bad(dplyr::select(ok, -position))), "no column")
})

test_that("regulars without a run value are counted, part by part", {
  d <- tibble::tibble(pos = rep(c("SS", "C"), each = 4), inn_outs = c(3000, 3000, 3000, 200, 3000, 3000, 3000, 3000),
                      frv_range = c(1, NA, 2, NA, NA, NA, NA, NA), frv_dp = c(1, 1, 1, NA, NA, NA, NA, NA),
                      frv_throw = c(NA, NA, NA, NA, 1, 1, 1, 1), frv_block = c(NA, NA, NA, NA, 1, NA, 1, 1))
  expect_equal(frv_blank_share(d), c(range = 1 / 3, double_plays = 0, throwing = 0, blocking = 1 / 4))
})

test_that("two players of one name are told apart by innings", {
  skip_if_not_installed("Lahman")
  who <- dplyr::filter(tibble::as_tibble(Lahman::People), nameFirst == "Will", nameLast == "Smith")$playerID[1:2]
  est <- tibble::tibble(season = 2023L, pos = "C", player = who, inn_outs = c(3000, 1800))
  frv <- tibble::tibble(season = 2023L, pos = "C", savant_name = "Smith, Will", name_key = "will smith",
                        frv_outs = c(1795, 3004), frv_range = c(1, 2))
  m <- match_frv(est, frv)$matched
  expect_equal(m$frv_range[match(who, m$player)], c(2, 1))
})

test_that("the test seasons don't choose the method", {
  set.seed(1)
  n <- 60
  d <- tidyr::expand_grid(season = 2018:2025, pos = c(infield, outfield, "C"), i = seq_len(n)) |>
    dplyr::mutate(player = paste0(pos, i), inn_outs = 3000, frv_range = stats::rnorm(dplyr::n(), sd = 5), frv_dp = stats::rnorm(dplyr::n()),
                  frv_throw = stats::rnorm(dplyr::n()), frv_block = stats::rnorm(dplyr::n()))
  noise <- function() stats::rnorm(nrow(d), sd = 5)
  d <- dplyr::mutate(d,
    est_bip = ifelse(season <= 2021, frv_range + noise(), noise()),      # good only while choosing
    est_hits = ifelse(season <= 2021, noise(), frv_range),               # perfect, but only in the test years
    est_hits_gb = noise(), est_reg = noise(), est_dp_runs = noise(), est_throw_runs = noise(), est_block_runs = noise(),
    fielding_pct = noise(), errors_avoided = noise(), range_factor = noise(), rf_above = noise())
  out <- fielding_test(d, reps = 50)
  expect_equal(unique(out$range$method), "est_bip")
  expect_false(any(out$range$pass))

  # Every part has to beat the rivals too, not only reach 0.40.
  d <- dplyr::mutate(d, est_throw_runs = frv_throw + stats::rnorm(dplyr::n()))
  throwing <- function(d) dplyr::filter(fielding_test(d, reps = 50)$other, part == "throwing")
  expect_true(throwing(d)$pass)
  expect_false(throwing(dplyr::mutate(d, range_factor = frv_throw))$pass)
  # A blank FRV value drops that row and nothing else.
  d$frv_throw[which(d$pos == "C" & d$season == 2024)[1]] <- NA
  expect_equal(throwing(d)$n, 4 * n - 1)
  expect_false(is.na(throwing(d)$miss))
})

test_that("above_position measures FRV from the average fielder at the position", {
  # Center fielders average +5 runs per 3,000 outs: a fielder at +8 is 3 above average.
  x <- above_position(runs = c(8, 2, -3, NA), outs = c(3000, 3000, 3000, 3000),
                      pos = c("CF", "CF", "LF", "LF"), season = 2024)
  expect_equal(x, c(3, -3, 0, NA))
  # A constant offset at a position changes neither r nor the pass, nor the sizes.
  set.seed(1)
  d <- tidyr::expand_grid(player = paste0("p", 1:40), season = 2018:2025, pos = c("1B", "2B", "3B", "SS", "LF", "CF", "RF", "C")) |>
    dplyr::mutate(inn_outs = 3000, est_bip = stats::rnorm(dplyr::n(), sd = 5), est_hits = est_bip, est_hits_gb = est_bip, est_reg = est_bip,
                  est_dp_runs = est_bip, est_throw_runs = est_bip, est_block_runs = est_bip,
                  fielding_pct = stats::rnorm(dplyr::n()), errors_avoided = fielding_pct, range_factor = fielding_pct, rf_above = fielding_pct,
                  frv_range = est_bip / 2 + stats::rnorm(dplyr::n()), frv_dp = frv_range, frv_throw = frv_range, frv_block = frv_range)
  a <- fielding_test(d, reps = 20)$range
  b <- fielding_test(dplyr::mutate(d, frv_range = frv_range + ifelse(pos == "CF", 5, 0)), reps = 20)$range
  expect_equal(a[c("r", "pass", "scale", "miss", "miss_zero")], b[c("r", "pass", "scale", "miss", "miss_zero")])
  expect_true(all(a$pass))
  expect_true(all(a$miss < a$miss_zero))
})
