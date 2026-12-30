# KBO catchers. Made-up players and numbers, not real KBO data.

fielding_line <- function(rank, player, team, pos, ip, e, po, a, pb, sb, cs) {
  pct <- function(x, n) if (n == 0) "-" else sprintf("%.3f", x / n)
  c(rank, player, team, pos, 100, if (ip == "2/3") 0 else 90, ip, e, 1, po, a, 5, pct(po + a, po + a + e), pb, sb, cs, if (pos == "포수") pct(cs, sb + cs) else "-")
}
made_up <- list(
  fielding_line(1, "가나다", "두산", "포수", "900 1/3", 5, 700, 50, 4, 60, 30),
  fielding_line(2, "라마", "LG", "포수", "1000", 6, 800, 60, 9, 90, 20),
  fielding_line(3, "존 스미스", "SSG", "좌익수", "2/3", 0, 0, 0, 0, 0, 0),
  fielding_line(14, "바사아", "KIA", "3루수", "512 2/3", 7, 40, 90, 0, 0, 0)
)
header <- "순위 선수명 팀명 POS G GS IP E PKO PO A DP FPCT PB SB CS CS%"

test_that("a copied table is read the same however the cells were split", {
  tabs  <- parse_kbo_fielding(c(gsub(" ", "\t", header), vapply(made_up, paste, "", collapse = "\t")), 2099)
  lines <- parse_kbo_fielding(c(strsplit(header, " ")[[1]], unlist(made_up)), 2099)
  expect_equal(tabs, lines)
  expect_equal(nrow(tabs), 4)
  expect_equal(tabs$player, c("가나다", "라마", "존 스미스", "바사아"))
  expect_equal(tabs$team_code, c("OB", "LG", "SK", "HT"))
  expect_equal(tabs$pos, c("C", "C", "LF", "3B"))
  expect_equal(tabs$ip, c("900 1/3", "1000", "2/3", "512 2/3"))
  expect_equal(tabs$cs, c(30, 20, 0, 0))
  expect_equal(tabs$cs_pct, c(0.333, 0.182, NA, NA))
  expect_equal(validate_kbo_fielding(tabs)$inn_outs, c(2701, 3000, 2, 1538))
})

test_that("a row that can't be read stops the reading instead of vanishing", {
  cut <- vapply(made_up, paste, "", collapse = "\t"); cut[2] <- sub("\t9\t90\t20", "\t9\t90", cut[2])
  expect_error_unwrapped(parse_kbo_fielding(cut, 2099), "1 row can't be read.*라마")
  expect_error_unwrapped(parse_kbo_fielding(header, 2099), "No fielding rows")
  ok <- vapply(made_up, paste, "", collapse = " ")
  # No rank on the first row, an older team name, a rank shown as a dash.
  expect_error_unwrapped(parse_kbo_fielding(sub("^1 ", "", ok), 2099), "가나다")
  expect_error_unwrapped(parse_kbo_fielding(sub("LG", "넥센", ok), 2099), "라마")
  expect_error_unwrapped(parse_kbo_fielding(sub("^2 ", "- ", ok), 2099), "라마")
  # The position missing, or in the wrong place.
  expect_error_unwrapped(parse_kbo_fielding(sub("LG 포수", "LG", ok), 2099), "라마")
  expect_error_unwrapped(parse_kbo_fielding(sub("LG 포수", "포수 LG", ok), 2099), "라마")
})

test_that("page numbers, menus, long names and odd characters don't end up in a row", {
  ok <- vapply(made_up, paste, "", collapse = " ")
  want <- parse_kbo_fielding(ok, 2099)
  # Two pages pasted one after the other, with the menu above and the pager between.
  expect_equal(parse_kbo_fielding(c("2099 KBO 정규시즌 두산 LG 포수 내야수", header, ok[1:2], "1 2 3 4 5", header, ok[3:4]), 2099), want)
  expect_equal(parse_kbo_fielding(c(ok[1:2], "1 2 3 4 5", ok[3:4]), 2099), want)
  # Full-width letters, an invisible character, a non-breaking space.
  expect_equal(parse_kbo_fielding(sub("포수 ", "포수\u200b\u00a0", sub("LG", "\uff2c\uff27", ok)), 2099), want)
  expect_equal(parse_kbo_fielding(sub("존 스미스", "J. B. 존 스미스", ok), 2099)$player[3], "J. B. 존 스미스")
})

test_that("typing errors are caught by the row's own percentages", {
  ok <- parse_kbo_fielding(vapply(made_up, paste, "", collapse = " "), 2099)
  expect_error_unwrapped(validate_kbo_fielding(dplyr::mutate(ok, sb = sb + c(9, 0, 0, 0))), "caught-stealing percentage.*가나다")
  expect_error_unwrapped(validate_kbo_fielding(dplyr::mutate(ok, e = e + c(0, 9, 0, 0))), "fielding percentage.*라마")
  expect_error_unwrapped(validate_kbo_fielding(dplyr::bind_rows(ok, ok[1, ])), "in twice")
  expect_error_unwrapped(validate_kbo_fielding(dplyr::mutate(ok, pb = c(NA, 1, 1, 1))), "missing or can't be read")
  expect_error_unwrapped(validate_kbo_fielding(dplyr::mutate(ok, gs = gs + 900)), "games don't add up")
  expect_error_unwrapped(validate_kbo_fielding(dplyr::mutate(ok, sb = 0, cs = 0)), "caught-stealing percentage")
  # 33.3 and 0.333 are the same percentage.
  expect_equal(nrow(validate_kbo_fielding(dplyr::mutate(ok, cs_pct = cs_pct * 100))), 4)
  withr::with_options(list(cli.width = 1000),
    expect_warning(validate_kbo_fielding(dplyr::bind_rows(ok, dplyr::mutate(ok[1, ], pb = 0))), "Two players of one name"))
})

catchers <- function() {
  tibble::tibble(
    season = 2099L, team_code = rep(kbo_teams$code, each = 2), player = paste0("c", 1:20), pos = "C",
    ip = rep(c("800", "400"), 10), inn_outs = rep(c(2400, 1200), 10), pb = rep(c(6, 3), 10), sb = rep(c(60, 30), 10), cs = rep(c(20, 10), 10)
  )
}
totals <- function(d) {
  dplyr::summarise(d, ip = paste(sum(inn_outs) / 3), pb = sum(pb), sb = sum(sb), cs = sum(cs), .by = c("season", "team_code"))
}

test_that("a missing catcher is noticed, and a traded one is only reported", {
  d <- catchers(); t <- totals(d)
  expect_silent(check_kbo_catchers(d, t))
  expect_error_unwrapped(check_kbo_catchers(d[-4, ], t), "don't add up.*HH")
  expect_error_unwrapped(check_kbo_catchers(d[-(1:2), ], t), "No catchers.*LG")
  expect_error_unwrapped(check_kbo_catchers(d[-(1:2), ], t[-1, ]), "each of the ten teams")
  expect_error_unwrapped(check_kbo_catchers(d, dplyr::mutate(t, sb = NA)), "aren't filled in")
  withr::local_options(cli.width = 1000)
  # A team can have runners caught that no catcher is credited with, never the reverse.
  expect_silent(check_kbo_catchers(d, dplyr::mutate(t, cs = cs + 5)))
  expect_error(check_kbo_catchers(d, dplyr::mutate(t, cs = cs - 1)), "more caught stealing than the team")
  moved <- d; moved$team_code[2] <- "HH"; t$cs[t$team_code == "HH"] <- 40
  expect_warning(check_kbo_catchers(moved, t), "traded catcher.*LG: -1200 outs, -3 passed balls, -30 steals")
  # Two teams' numbers swapped while the innings are right isn't a trade.
  swap <- d; swap$sb[c(1, 3)] <- c(70, 50)
  expect_error(check_kbo_catchers(swap, t), "swapped")
})

test_that("runners no catcher is credited with are shared out by innings", {
  d <- catchers(); t <- dplyr::mutate(totals(d), cs = cs + 6)
  s <- share_pitcher_cs(d, t)
  expect_equal(s$cs, rep(c(24, 12), 10))
  expect_equal(s$sb, d$sb)
  expect_equal(kbo_catcher_runs(s)$throw_runs, rep(0, 20))
})

test_that("a catcher who changed teams is added together before anything is judged", {
  d <- catchers()
  half <- dplyr::mutate(d[1, ], player = "moved", ip = "300", inn_outs = 900, sb = 20, cs = 15, pb = 2)
  two <- dplyr::bind_rows(d, half, dplyr::mutate(half, team_code = "HH"))
  expect_error_unwrapped(kbo_catcher_runs(two), "moved.*two teams")
  one <- dplyr::bind_rows(d, dplyr::mutate(half, ip = "600", inn_outs = 1800, sb = 40, cs = 30, pb = 4))
  r <- kbo_catcher_runs(dplyr::mutate(two, traded = player == "moved"))
  expect_equal(dplyr::select(r, -team), dplyr::select(kbo_catcher_runs(one), -team))
  expect_equal(r$team[r$player == "moved"], "LG/HH")
  expect_equal(r$role[r$player == "moved"], "regular")
  # Two players of one name stay two.
  expect_equal(sum(kbo_catcher_runs(dplyr::mutate(two, traded = FALSE))$player == "moved"), 2)
})

test_that("average catchers come out at zero, and one better arm stands out", {
  r <- kbo_catcher_runs(catchers())
  expect_equal(r$throw_runs, rep(0, 20)); expect_equal(r$block_runs, rep(c(0, NA), each = 10))
  expect_equal(unique(r$verdict), "can't tell")
  d <- catchers(); d$cs[1] <- 40; d$sb[1] <- 40
  r <- kbo_catcher_runs(d)
  best <- r[r$player == "c1", ]
  expect_equal(best$throw_runs, 0.6716 * 0.65 * (40 - 320 / 1200 * 80))
  expect_equal(best$rank, 1L); expect_equal(best$verdict, "above average")
  # Part-time catchers aren't ranked, and come after the regulars.
  expect_equal(r$role, rep(c("regular", "part-time"), each = 10))
  expect_true(all(is.na(r$rank[r$role == "part-time"])))
})

test_that("the range widens with the runners who tried", {
  expect_equal(z80 * throw_miss(c(45, 100, 130)), c(1.5, 2.3, 2.6), tolerance = 0.03)
  r <- kbo_catcher_runs(catchers())
  expect_equal(r$throw_hi - r$throw_lo, 2 * stats::qnorm(0.9) * 0.1791 * sqrt(r$sb + r$cs))
})

test_that("a catcher with a handful of innings counts in the average but isn't listed", {
  d <- catchers(); d$ip[20] <- "20"; d$inn_outs[20] <- 60; d$cs[20] <- 0
  r <- kbo_catcher_runs(d)
  expect_equal(nrow(r), 19)
  lg <- sum(d$cs) / sum(d$sb + d$cs)
  expect_equal(r$throw_runs[r$player == "c1"], 0.6716 * 0.65 * (20 - lg * 80))
})

test_that("the scales and misses are the ones the MLB test gives", {
  path <- here::here("data", "fielding_test.rds")
  skip_if_not(file.exists(path)); skip_if_not_installed("Lahman")
  tries <- dplyr::filter(lahman_fielders(2018:2025), pos == "C") |> dplyr::summarise(tries = sum(sb + cs), .by = c("season", "player"))
  m <- dplyr::filter(readRDS(path)$matched, pos == "C") |> dplyr::left_join(tries, by = c("season", "player"))
  fit <- function(est, real, lo, hi) {
    d <- dplyr::mutate(m, y = above_position(.data[[real]], inn_outs, pos, season), x = .data[[est]]) |>
      dplyr::filter(inn_outs >= lo, inn_outs < hi, !is.na(y))
    a <- dplyr::filter(d, season <= 2021); b <- dplyr::filter(d, season >= 2022)
    list(scale = sum(a$x * a$y) / sum(a$x^2), left = b$y - sum(a$x * a$y) / sum(a$x^2) * b$x, tries = b$tries)
  }
  reg <- fit("est_throw_runs", "frv_throw", 1500, Inf); part <- fit("est_throw_runs", "frv_throw", 300, 1500)
  block <- fit("est_block_runs", "frv_block", 1500, Inf)
  expect_equal(catcher_rules$throw_scale, c(reg$scale, part$scale), tolerance = 1e-4)
  expect_equal(c(catcher_rules$block_scale[1], catcher_rules$block_miss[1]), c(block$scale, sqrt(mean(block$left^2))), tolerance = 1e-4)
  expect_equal(throw_miss(1), sqrt(sum(c(reg$left, part$left)^2) / sum(c(reg$tries, part$tries))), tolerance = 1e-3)
})
