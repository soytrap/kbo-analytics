tx_row <- function(id, date, code, desc, person, team_id, team = paste("Team", team_id)) {
  tibble::tibble(tx_id = id, date = as.Date(date), type_code = code, description = desc,
                 mlbam_id = as.integer(person), name = paste("Pitcher", person),
                 team_id = as.integer(team_id), team = team)
}

scouting_teams <- tibble::tibble(
  team_id = c(100L, 200L, 300L), team = c("MLB Club", "AAA Club", "AA Club"),
  parent = c("MLB Club", "MLB Club", "MLB Club"), league = NA_character_,
  level = c("MLB", "AAA", "AA")
)

scouting_tx <- dplyr::bind_rows(
  tx_row(1, "2026-11-02", "DFA", "RHP Pitcher 1 elected free agency.", 1, 200),
  tx_row(2, "2026-11-02", "DFA", "LHP Pitcher 2 elected free agency.", 2, 200),
  tx_row(3, "2026-11-10", "SFA", "Other Club signed free agent LHP Pitcher 2 to a minor league contract.", 2, 100, "Other Club"),
  tx_row(4, "2026-10-01", "SFA", "MLB Club signed free agent RHP Pitcher 3 to a minor league contract.", 3, 100),
  tx_row(5, "2026-10-20", "REL", "AAA Club released RHP Pitcher 3.", 3, 200),
  tx_row(6, "2026-11-02", "DFA", "CF Pitcher 4 elected free agency.", 4, 200),
  tx_row(7, "2026-11-02", "DFA", "RHP Pitcher 5 elected free agency.", 5, 999),
  tx_row(8, "2026-10-29", "DFA", "RHP Pitcher 6 elected free agency.", 6, 100)
)

test_that("the pool is pitchers from MLB, AAA and AA teams who became free", {
  pool <- free_agent_pitchers(scouting_tx, scouting_teams)
  expect_setequal(pool$mlbam_id, c(1L, 2L, 3L, 6L))   # 4 is a hitter, 5 is from the low minors
  expect_equal(pool$how[pool$mlbam_id == 1L], "Minor-league free agent")
  expect_equal(pool$how[pool$mlbam_id == 3L], "Released")
  expect_equal(pool$how[pool$mlbam_id == 6L], "Free agent (major-league roster)")
})

test_that("only a signing on or after the free-agent date counts", {
  pool <- free_agent_pitchers(scouting_tx, scouting_teams)
  expect_equal(pool$signed_team[pool$mlbam_id == 2L], "Other Club")
  expect_true(is.na(pool$signed_date[pool$mlbam_id == 3L]))   # signed in October, released after
  expect_true(is.na(pool$signed_date[pool$mlbam_id == 1L]))
})

test_that("status marks MLB signings and hand-entered ones", {
  pool <- free_agent_pitchers(scouting_tx, scouting_teams)
  known <- tibble::tibble(mlbam_id = 1L, name = "Pitcher 1", league = "KBO", team = "LG Twins",
                          date = as.Date("2026-11-20"), source = "club announcement")
  s <- board_status(pool, known)
  expect_equal(s$status[s$mlbam_id == 1L], "Signed: LG Twins, KBO (Nov 20)")
  expect_false(s$available[s$mlbam_id == 1L])
  expect_false(s$available[s$mlbam_id == 2L])
  expect_true(s$available[s$mlbam_id == 3L])
  expect_equal(s$status[s$mlbam_id == 6L], "Unsigned")
})

test_that("workload counts the two seasons before and labels role", {
  players <- tibble::tibble(player_key = c("a", "b"), mlbam_id = 1:2, debut_season = 2027L)
  pro <- tibble::tibble(
    mlbam_id = c(1L, 1L, 1L, 2L),
    season   = c(2026L, 2025L, 2024L, 2026L),
    level    = c("AAA", "MLB", "AAA", "AAA"),
    g = c(25, 10, 30, 50), gs = c(25, 2, 30, 0), outs = c(420, 90, 480, 180)
  )
  w <- window_workload(players, pro)
  a <- w[w$player_key == "a", ]
  expect_equal(a$ip_window, (420 + 90) / 3)          # 2024 is outside the window
  expect_equal(a$ip_last, 140)
  expect_equal(a$role, "Starter")
  expect_equal(w$role[w$player_key == "b"], "Reliever")
  expect_equal(w$last_level_pitched[w$player_key == "b"], "AAA")
})

test_that("a window that includes 2020 counts the season that was played, scaled to two", {
  players <- tibble::tibble(player_key = c("a", "b"), mlbam_id = 1:2, debut_season = c(2022L, 2026L))
  pro <- tibble::tibble(
    mlbam_id = c(1L, 1L, 2L, 2L), season = c(2020L, 2021L, 2024L, 2025L), level = c("MLB", "AAA", "AAA", "AAA"),
    g = c(5, 25, 25, 25), gs = c(0, 25, 25, 25), outs = c(30, 360, 360, 360)
  )
  w <- window_workload(players, pro)
  expect_equal(w$ip_window[w$player_key == "a"], 120 * 2)   # 2021 only, as two seasons; 2020's MLB stint ignored
  expect_equal(w$ip_window[w$player_key == "b"], 240)       # two normal seasons, unchanged
  expect_equal(w$ip_last[w$player_key == "a"], 120)
})

test_that("the signing profile leaves out the post-2020 class for last-season innings", {
  past <- tibble::tibble(age = c(26, 28, 30, 32), debut_season = c(2019L, 2021L, 2022L, 2023L),
                         ip_window = c(100, 150, 200, 250), ip_last = c(80, 0, 100, 120))
  p <- signing_profile(past)
  expect_equal(p$age_min, 26); expect_equal(p$age_max, 32)
  expect_gt(p$ip_last_min, 79)                        # the 2021 debut's 0 is ignored
})

test_that("a KBO track record is relative to each season's league and pools seasons", {
  league <- tibble::tibble(season = c(2098L, 2099L), bf = 1000L, so = c(200L, 250L), bb = 100L, hbp = 10L,
                           hr = 20L, er = 100L, outs = 750L)
  kbo <- tibble::tibble(
    mlbam_id = c(1L, 1L, 2L, 3L), season = c(2098L, 2099L, 2099L, 2099L),
    bf = c(500, 500, 400, NA), so = c(125, 125, 60, NA), bb = c(25, 25, 40, NA)
  )
  tr <- kbo_track_record(kbo, league)
  expect_setequal(tr$mlbam_id, c(1L, 2L))                 # no batters faced, no record
  a <- tr[tr$mlbam_id == 1L, ]
  expect_equal(a$kbo_bf, 1000)
  expect_equal(a$kbo_seasons, "2098–2099")
  # +10 points over a 10-point league in 2098, +5 over a 15-point league in 2099
  expect_equal(a$kbo_kbb_rel, mean(c(0.20 - 0.10, 0.20 - 0.15)))
  expect_equal(tr$kbo_seasons[tr$mlbam_id == 2L], "2099")
})

test_that("a dated cache tag gets its own cache entry and leaves untagged keys alone", {
  untagged <- cache_key("u", list(a = 1))
  # Files cached before tags existed were named this way and must still be found.
  expect_identical(untagged, rlang::hash(list("u", list(a = 1), list())))
  expect_false(identical(untagged, cache_key("u", list(a = 1), cache_tag = "2026-11-17")))
  expect_false(identical(cache_key("u", list(a = 1), cache_tag = "2026-11-16"),
                         cache_key("u", list(a = 1), cache_tag = "2026-11-17")))
  expect_identical(cache_key("u", list(a = 1), cache_tag = as.Date("2026-11-17")),
                   cache_key("u", list(a = 1), cache_tag = "2026-11-17"))
})
