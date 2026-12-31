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

# --- Several seasons ---

three <- function() dplyr::bind_rows(lapply(2097:2099, function(y) dplyr::mutate(catchers(), season = y)))

test_that("the teams' putouts can stand in for their innings", {
  d <- catchers(); t <- totals(d)
  by_po <- dplyr::mutate(t, po = parse_ip_outs(ip), ip = NULL)
  expect_silent(check_kbo_catchers(d, by_po))
  expect_error_unwrapped(check_kbo_catchers(d[-4, ], by_po), "don't add up.*HH")
  # Seasons copied from different pages sit together in one table.
  mixed <- dplyr::bind_rows(t, dplyr::mutate(by_po, season = 2098L))
  expect_silent(check_kbo_catchers(dplyr::bind_rows(d, dplyr::mutate(d, season = 2098L)), mixed))
  expect_error_unwrapped(check_kbo_catchers(d, dplyr::mutate(t, po = 1)), "putouts don't match")
  expect_error_unwrapped(check_kbo_catchers(d, dplyr::mutate(t, ip = NULL)), "aren't filled in")
})

test_that("a team's caught stealing has to fit the percentage beside it", {
  t <- dplyr::mutate(totals(catchers()), po = parse_ip_outs(ip), ip = NULL)
  expect_error_unwrapped(check_team_rows(t), "isn't filled in.*2099 LG")
  t$cs_pct <- round(100 * t$cs / (t$sb + t$cs), 1)
  expect_silent(check_team_rows(t))
  expect_error_unwrapped(check_team_rows(dplyr::mutate(t, cs = cs + c(1, rep(0, 9)))), "doesn't match.*2099 LG")
  # Not asked of a season whose innings came from the pitching page.
  expect_silent(check_team_rows(totals(catchers())))
})

test_that("mistakes in two seasons can't cancel, and the message says which season", {
  d <- three(); t <- dplyr::bind_rows(lapply(2097:2099, function(y) totals(d[d$season == y, ])))
  expect_silent(check_kbo_catchers(d, t))
  bad <- d; bad$pb[1] <- bad$pb[1] + 1; bad$pb[21] <- bad$pb[21] - 1
  expect_error_unwrapped(check_kbo_catchers(bad, t), "passed balls.*2097 LG.*2098 LG")
  # Each season's uncredited runners stay in that season.
  t$cs[t$season == 2098] <- t$cs[t$season == 2098] + 6
  s <- share_pitcher_cs(d, t)
  expect_equal(unique(s$cs[s$season != 2098]), c(20, 10)); expect_equal(unique(s$cs[s$season == 2098]), c(24, 12))
})

test_that("a total is the sum of the seasons, each against its own average", {
  d <- three(); i <- d$player == "c1"
  d$cs[i] <- c(30, 35, 40); d$sb[i] <- c(50, 45, 40)
  t <- kbo_catcher_totals(d); best <- t[1, ]; s <- kbo_catcher_runs(d)
  expect_equal(best$player, "c1")
  expect_equal(best$throw_runs, sum(s$throw_runs[s$player == "c1"]))
  # Three seasons of 80 tries: six ordered pairs share season_link of a season's miss.
  expect_equal(best$throw_hi - best$throw_runs, stats::qnorm(0.9) * 0.1791 * sqrt(240 + 0.36 * 6 * 80))
  expect_equal(best$verdict, "above average")
  expect_equal(nrow(t), 20)
  # The two seasons before stand beside it, with a range of their own.
  expect_equal(best$before_runs, sum(s$throw_runs[s$player == "c1" & s$season < 2099]))
  expect_equal(best$before_hi - best$before_runs, stats::qnorm(0.9) * 0.1791 * sqrt(160 + 0.36 * 2 * 80))
  # One season gives the one-season range.
  expect_equal(total_miss(80), throw_miss(80))
  # A season in which everyone catches more changes nobody's total.
  up <- three(); k <- up$season == 2098; up$cs[k] <- up$cs[k] * 2; up$sb[k] <- up$sb[k] - up$cs[k] / 2
  expect_equal(kbo_catcher_totals(up)$throw_runs, rep(0, 20))
  low <- three(); i <- low$player == "c1"; low$cs[i] <- 0; low$sb[i] <- 80
  expect_equal(dplyr::last(kbo_catcher_totals(low)$verdict), "below average")
})

test_that("short seasons count in a total, but not toward its two seasons", {
  d <- three()
  d <- dplyr::filter(d, !(player == "c2" & season < 2099)); d$ip[d$player == "c2"] <- "1000"; d$inn_outs[d$player == "c2"] <- 3000
  expect_false("c2" %in% kbo_catcher_totals(d)$player)
  cameo <- function(ip) dplyr::bind_rows(d, dplyr::mutate(d[d$player == "c2", ], season = 2098L, ip = as.character(!!ip), inn_outs = 3 * !!ip, sb = 5, cs = 0))
  expect_false("c2" %in% kbo_catcher_totals(cameo(99))$player)
  t <- kbo_catcher_totals(cameo(100))
  expect_equal(t$seasons[t$player == "c2"], 2); expect_equal(t$sb[t$player == "c2"], 35)
  # A third season of 50 innings adds its runs and its runners.
  short <- three(); k <- short$player == "c1" & short$season == 2097
  short$ip[k] <- "50"; short$inn_outs[k] <- 150; short$sb[k] <- 9; short$cs[k] <- 0
  all <- catcher_seasons(short); t <- kbo_catcher_totals(short); t <- t[t$player == "c1", ]
  expect_equal(t$seasons, 2); expect_equal(t$sb + t$cs, 169); expect_equal(t$throw_runs, sum(all$throw_runs[all$player == "c1"]))
  expect_lt(all$throw_runs[all$player == "c1" & all$season == 2097], 0)
  # 999 2/3 innings aren't enough.
  d <- three(); d$inn_outs[d$player == "c2"] <- c(1000, 1000, 999)
  expect_false("c2" %in% kbo_catcher_totals(d)$player)
})

test_that("a total that is mostly the season already known gets no verdict", {
  d <- three(); i <- d$player == "c1"
  d$cs[i & d$season == 2099] <- 60; d$sb[i & d$season == 2099] <- 20
  d <- d[!(i & d$season == 2097), ]; k <- d$player == "c1" & d$season == 2098
  d$inn_outs[k] <- 1499
  expect_equal(kbo_catcher_totals(d)$verdict[1], "mostly 2099"); expect_equal(verdicts_before(d, 2099)$compared, "too little to compare")
  d$inn_outs[k] <- 1500
  expect_equal(kbo_catcher_totals(d)$verdict[1], "above average"); expect_false(verdicts_before(d, 2099)$compared == "too little to compare")
})

test_that("a name with another team in another season has to be settled by hand", {
  d <- three(); d$team_code[d$player == "c1" & d$season == 2099] <- "HH"
  expect_error_unwrapped(kbo_catcher_totals(d), "c1.*changed teams")
  yes <- tibble::tibble(player = "c1", same = TRUE); no <- tibble::tibble(player = "c1", same = FALSE)
  t <- kbo_catcher_totals(d, yes)
  expect_equal(sum(t$player == "c1"), 1); expect_equal(t$team[t$player == "c1"], "HH"); expect_equal(t$seasons[t$player == "c1"], 3)
  # Two catchers: only the one with two seasons is left.
  t <- kbo_catcher_totals(d, no)
  expect_equal(t$team[t$player == "c1"], "LG"); expect_equal(t$seasons[t$player == "c1"], 2)
  expect_error_unwrapped(kbo_catcher_totals(d, tibble::tibble(player = "c1", same = NA)), "c1.*changed teams")
  expect_error_unwrapped(kbo_catcher_totals(d, dplyr::bind_rows(yes, no)), "twice")
  expect_error_unwrapped(kbo_catcher_totals(d, tibble::tibble(player = "c1", same = "yes")), "must be TRUE or FALSE")
  # Two of one name, and one of them on a third team.
  third <- d; third$team_code[third$player == "c1" & third$season == 2098] <- "KT"
  expect_error_unwrapped(kbo_catcher_totals(third, no), "one of them changed teams")
  split <- d; split$traded <- NA; k <- which(split$player == "c1" & split$season == 2098)
  split <- dplyr::bind_rows(split, dplyr::mutate(split[k, ], team_code = "HH")); split$traded[split$player == "c1" & split$season == 2098] <- TRUE
  expect_error_unwrapped(kbo_catcher_totals(split, no), "one of them changed teams")
  # The list of movers can hold the name in the other way of storing Hangul.
  hangul <- d; hangul$player[hangul$player == "c1"] <- "가나다"
  expect_true("가나다" %in% kbo_catcher_totals(hangul, tibble::tibble(player = stringi::stri_trans_nfd("가나다"), same = TRUE))$player)
  # Two lines for one name in one season can't be added up as one catcher.
  extra <- dplyr::mutate(d[1, ], team_code = "HH", traded = FALSE); d$traded <- d$player != "c1" | d$season != 2097
  d$traded[d$player == "c1" & d$season == 2097] <- FALSE
  expect_error_unwrapped(kbo_catcher_totals(dplyr::bind_rows(d, extra), yes), "two lines in one season")
})

test_that("a name typed differently in one season is listed, and Hangul is stored one way", {
  d <- three()
  expect_equal(nrow(names_missing(d)), 0)
  d$player[d$player == "c1" & d$season == 2098] <- "c1x"
  m <- names_missing(d)
  expect_equal(m$player, c("c1", "c1x")); expect_equal(m$missing, c("2098", "2097, 2099"))
  # 100 innings in one season, over two teams if need be.
  only <- function(outs) dplyr::bind_rows(three(), dplyr::mutate(d[1:2, ], player = "guest", team_code = c("LG", "HH"), inn_outs = outs))
  expect_equal(nrow(names_missing(only(c(150, 149)))), 0); expect_equal(names_missing(only(c(150, 150)))$innings, 100)
  path <- withr::local_tempfile(fileext = ".csv")
  row <- parse_kbo_fielding(paste(made_up[[1]], collapse = " "), 2099)
  readr::write_csv(dplyr::mutate(row, player = stringi::stri_trans_nfd(player)), path)
  expect_identical(read_kbo_fielding(path)$player, stringi::stri_trans_nfc("가나다"))
})

test_that("season pairs and earlier seasons line up with the right year", {
  d <- three(); i <- d$player == "c1"
  d$cs[i] <- c(10, 20, 45); d$sb[i] <- c(70, 60, 35)
  p <- repeat_pairs(d); s <- kbo_catcher_runs(d)
  expect_equal(nrow(p), 20)     # ten regulars, two steps
  mine <- dplyr::arrange(p[p$player == "c1", ], season); per_try <- s$throw_runs[s$player == "c1"][order(s$season[s$player == "c1"])] / 80
  expect_equal(mine$per_try, per_try[1:2]); expect_equal(mine$next_per_try, per_try[2:3])
  v <- verdicts_before(d, 2099)
  expect_equal(v$player, "c1"); expect_equal(v$before_runs, sum(per_try[1:2]) * 80); expect_equal(v$compared, "other side")
  # A catcher who wasn't there before is shown, not dropped.
  v <- verdicts_before(d[!(i & d$season < 2099), ], 2099)
  expect_equal(v$compared, "too little to compare"); expect_true(is.na(v$before_runs))
  # Part-time catchers' clear verdicts are kept apart, and a second count looks at the same names.
  k <- d$player == "c2" & d$season == 2099; d$cs[k] <- 30; d$sb[k] <- 10
  expect_equal(verdicts_before(d, 2099)$role, c("regular", "part-time"))
  flat <- three()
  expect_equal(verdicts_before(flat, 2099, clear = clear_verdicts(d, 2099))$player, c("c1", "c2"))
})

test_that("two entries of one table have to be the same", {
  d <- catchers()
  expect_silent(check_second_entry(d, d[20:1, ]))
  swap <- d; swap$ip[1:2] <- swap$ip[2:1]
  expect_error_unwrapped(check_second_entry(d, swap, "players"), "players: the two entries differ.*c1.*c2")
  expect_error_unwrapped(check_second_entry(d, d[-1, ]), "differ.*c1")
})

test_that("the script for several seasons runs to the end on made-up files", {
  root <- withr::local_tempdir(); file.create(file.path(root, ".here"))
  for (f in c("data-raw/fielding", "data-raw/league_season", "data/second_entry", "scripts")) dir.create(file.path(root, f), recursive = TRUE)
  file.copy(here::here("R"), root, recursive = TRUE); file.copy(here::here("scripts", "12_kbo_catchers_seasons.R"), file.path(root, "scripts"))
  d <- dplyr::mutate(three(), season = season - 73L, g = 100, gs = 80, e = 0, po = 100, a = 0, fpct = 1)
  i <- d$player == "c1"; d$cs[i] <- 40; d$sb[i] <- 40
  d$cs_pct <- round(d$cs / (d$sb + d$cs), 3)
  t <- dplyr::mutate(totals(d), cs_pct = round(100 * cs / (sb + cs), 1))
  for (y in 2024:2026) {
    p <- dplyr::filter(d, season == y) |> dplyr::select(-inn_outs); tt <- dplyr::filter(t, season == y)
    if (y < 2026) tt <- dplyr::mutate(tt, po = parse_ip_outs(ip), ip = NULL)
    for (dir in c("data-raw/fielding", if (y < 2026) "data/second_entry")) {
      readr::write_csv(p, file.path(root, dir, paste0("players_", y, ".csv")), na = ""); readr::write_csv(tt, file.path(root, dir, paste0("teams_", y, ".csv")), na = "")
    }
  }
  readr::write_csv(tibble::tibble(player = "nobody", same = TRUE, source = "-"), file.path(root, "data-raw/fielding/movers.csv"))
  readr::write_csv(tibble::tibble(season = 2024:2026, ip = "12000"), file.path(root, "data-raw/league_season/kbo_league_pitching.csv"))
  run <- function(...) withr::with_dir(root, withr::with_envvar(c(R_LIBS = paste(.libPaths(), collapse = ":"), R_PROFILE_USER = ""), suppressWarnings(
    system2(file.path(R.home("bin"), "Rscript"), c("scripts/12_kbo_catchers_seasons.R", ...), stdout = TRUE, stderr = TRUE))))
  first <- run()
  expect_null(attr(first, "status")); expect_match(first, "add up for all three seasons", all = FALSE); expect_false(any(grepl("average", first)))
  out <- file.path(root, "data", "kbo_catchers_seasons.rds"); expect_false(file.exists(out))
  second <- run("checked")
  expect_null(attr(second, "status")); expect_match(second, "20 pairs of seasons", all = FALSE)
  r <- readRDS(out)
  expect_equal(r$totals$player[1], "c1"); expect_equal(r$totals$verdict_2[1], "above average")
  expect_equal(r$before$compared, "same side"); expect_equal(nrow(r$runs), 60)
  # Without a second entry nothing runs.
  file.remove(file.path(root, "data/second_entry/players_2025.csv"))
  expect_match(run("checked"), "typed a second time", all = FALSE)
})

test_that("the link between seasons is the one the MLB totals give", {
  path <- here::here("data", "fielding_test.rds")
  skip_if_not(file.exists(path)); skip_if_not_installed("Lahman")
  tries <- dplyr::filter(lahman_fielders(2018:2025), pos == "C") |> dplyr::summarise(tries = sum(sb + cs), .by = c("season", "player"))
  m <- dplyr::filter(readRDS(path)$matched, pos == "C") |> dplyr::left_join(tries, by = c("season", "player")) |>
    dplyr::mutate(real = above_position(frv_throw, inn_outs, pos, season), est = est_throw_runs * catcher_rules$throw_scale[ifelse(inn_outs >= 1500, 1, 2)]) |>
    dplyr::filter(!is.na(real))
  totals <- dplyr::bind_rows(lapply(list(2022:2024, 2023:2025), function(y) {
    dplyr::filter(m, season %in% y) |>
      dplyr::summarise(seasons = sum(inn_outs >= 300), outs = sum(inn_outs), miss = sum(real) - sum(est), n = sum(tries),
                       shared = sum(sqrt(tries))^2 - sum(tries), half = z80 * total_miss(tries), .by = "player")
  })) |> dplyr::filter(outs >= total_rules$min_outs, seasons >= total_rules$min_seasons)
  expect_equal(season_link, (sum(totals$miss^2) / throw_miss(1)^2 - sum(totals$n)) / sum(totals$shared), tolerance = 0.02)
  expect_gt(mean(abs(totals$miss) <= totals$half), 0.75)
})
