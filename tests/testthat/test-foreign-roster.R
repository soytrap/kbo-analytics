fixture_roster <- function() {
  html <- paste(readLines(test_path("fixtures", "roster_page.html"), encoding = "UTF-8"), collapse = "\n")
  parse_foreign_roster(html, "LG")
}

test_that("rowspan year cells apply to every row they cover", {
  r <- fixture_roster()
  expect_equal(nrow(r), 4)
  expect_equal(sort(unique(r$season)), c(2014L, 2015L))
  expect_equal(sum(r$season == 2014), 3)  # two pitchers + one hitter
  expect_true(all(r$team_code == "LG"))
})

test_that("player names, links, roles and nationality are read correctly", {
  r <- fixture_roster()
  p1 <- r[r$name_ko == "가상 투수", ]
  expect_equal(p1$role, "P")
  expect_equal(p1$wiki_title, "가상 투수")
  expect_equal(p1$nationality, "미국")
  expect_equal(p1$position, "투수")

  h1 <- r[r$name_ko == "가상 타자", ]
  expect_equal(h1$role, "H")
  expect_equal(h1$position, "1루수")
  expect_equal(h1$nationality, "도미니카 공화국")
})

test_that("links to missing articles keep the name but get no title", {
  r <- fixture_roster()
  red <- r[r$name_ko == "빨간 링크", ]
  expect_equal(nrow(red), 1)
  expect_true(is.na(red$wiki_title))
  expect_true(is_released_note(red$note))
})

test_that("only the first wikitable is read", {
  expect_false("무시" %in% fixture_roster()$name_ko)
})

test_that("pitcher summaries parse, including saves, holds and 평균자책점", {
  s <- parse_pitcher_summary(c(
    "30경기 12승 8패, 평균자책 3.45",
    "60경기 3승 2패 30세이브 5홀드, 평균자책점 2.10",
    "18경기 3승 10패 평균자책 5.40",
    ""
  ))
  expect_equal(s$g,   c(30L, 60L, 18L, NA))
  expect_equal(s$w,   c(12L, 3L, 3L, NA))
  expect_equal(s$l,   c(8L, 2L, 10L, NA))
  expect_equal(s$sv,  c(NA, 30L, NA, NA))
  expect_equal(s$hld, c(NA, 5L, NA, NA))
  expect_equal(s$era, c(3.45, 2.10, 5.40, NA))
})

test_that("every ERA wording seen on the team pages parses", {
  s <- parse_pitcher_summary(c(
    "29경기 15승 7패, 방어율 2.55",
    "30경기 9승 10패, 평균 자책 4.20",
    "12경기4승5패,방어율 5.1",
    "20경기 3승 9패, 방어률 6.33",
    "10승 12패 평균자책점 4.03",
    "시범경기만 등판"
  ))
  expect_equal(s$era, c(2.55, 4.20, 5.1, 6.33, 4.03, NA))
  expect_equal(s$g,   c(29L, 30L, 12L, 20L, NA, NA))
})

test_that("unlinked rows borrow the link from the same player's other rows", {
  roster <- tibble::tibble(
    name_ko    = c("가상 투수", "가상 투수", "동명이인", "동명이인", "외톨이"),
    qid        = c("Q1", NA, "Q2", "Q3", NA),
    name_en    = c("Test Pitcher", NA, "Same A", "Same B", NA),
    birth_date = as.Date(c("1990-01-01", NA, NA, NA, NA)),
    mlbam_id   = c(11L, NA, 22L, 33L, NA)
  )
  out <- fill_links_by_name(roster)
  expect_equal(out$mlbam_id, c(11L, 11L, 22L, 33L, NA))
  expect_equal(out$linked_by_name, c(FALSE, TRUE, FALSE, FALSE, FALSE))
})

test_that("hitter summaries parse", {
  s <- parse_hitter_summary(c("103경기 15홈런 70타점, 타율 0.338", "122경기, 22홈런 80타점 10도루, 타율 .320"))
  expect_equal(s$g,   c(103L, 122L))
  expect_equal(s$hr,  c(15L, 22L))
  expect_equal(s$rbi, c(70L, 80L))
  expect_equal(s$sb,  c(NA, 10L))
  expect_equal(s$avg, c(0.338, 0.320))
})

test_that("release notes are recognized and ordinary notes are not", {
  expect_equal(
    is_released_note(c("방출", "퇴출", "웨이버 공시", "시즌 중 교체", "시즌 후 재계약", "", NA)),
    c(TRUE, TRUE, TRUE, TRUE, FALSE, FALSE, FALSE)
  )
})
