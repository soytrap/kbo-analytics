# Synthetic wikitext in the layout of Korean Wikipedia's season pages.
# Names are made up.
moves_fixture <- paste(
  "== 선수 이동 ==",
  "=== 시즌 전 ===",
  "* 신규 영입 외국인 선수",
  "** [[두산 베어스]] : [[가상 투수]], [[가상 타자]]<ref name=\"a\">[[kt 위즈]]와 재계약을 포기했다.</ref>",
  "** [[SK 와이번스]] : [[가상 선발|가상 선발 표기]]",
  "** [[kt 위즈]]: [[가상 마무리]]",
  "",
  "* 재계약 성공 외국인 선수",
  "** [[LG 트윈스]] : [[오래된 투수]]",
  "",
  "* 재계약 포기 외국인 선수",
  "** [[키움 히어로즈]] : [[떠난 투수]]",
  "",
  "* 군 입대 선수",
  "** [[두산 베어스]] : [[국내 선수]]",
  "",
  "=== 시즌 중 ===",
  "* 방출 외국인 선수",
  "** [[두산 베어스]] : [[가상 타자]] (사유 : 성적 부진)",
  "** [[대체된 투수]] : [[LG 트윈스]] (사유 : [[가상 대체]]으로 대체)",
  "",
  "* 신규 영입 외국인 선수",
  "** [[LG 트윈스]] : [[가상 대체]]",
  "",
  "== 시범 경기 ==",
  "* 신규 영입 외국인 선수",
  "** [[롯데 자이언츠]] : [[다른 섹션]]",
  sep = "\n"
)

test_that("club names, old and new, map to franchise codes", {
  expect_equal(
    team_code_from_name(c("SK 와이번스", "SSG 랜더스", "kt 위즈", "KT 위즈", "넥센 히어로즈",
                          "키움 히어로즈", "KIA 타이거즈", "두산 베어스", "가상 투수")),
    c("SK", "SK", "KT", "KT", "WO", "WO", "HT", "OB", NA)
  )
})

test_that("every foreign-player list in both sections is read, and nothing else", {
  m <- parse_foreign_moves(moves_fixture, 2022)
  expect_setequal(unique(m$list), c("new", "re-signed", "not re-signed", "released"))
  expect_false("국내 선수" %in% m$name_ko)   # 군 입대 list is ignored
  expect_false("다른 섹션" %in% m$name_ko)   # outside 선수 이동
  expect_false("kt 위즈" %in% m$name_ko)     # link inside a <ref>
  expect_true(all(m$season == 2022L))
})

test_that("team-first lines give one row per player", {
  m <- parse_foreign_moves(moves_fixture, 2022)
  doosan_new <- m[m$team_code == "OB" & m$list == "new", ]
  expect_equal(doosan_new$name_ko, c("가상 투수", "가상 타자"))
  expect_equal(unique(doosan_new$section), "pre")
})

test_that("piped links keep the article title and the displayed name", {
  m <- parse_foreign_moves(moves_fixture, 2022)
  row <- m[m$team_code == "SK", ]
  expect_equal(row$wiki_title, "가상 선발")
  expect_equal(row$name_ko, "가상 선발 표기")
})

test_that("player-first release lines read the club, and a player named in the reason is skipped", {
  m <- parse_foreign_moves(moves_fixture, 2022)
  rel <- m[m$list == "released", ]
  expect_setequal(rel$name_ko, c("가상 타자", "대체된 투수"))
  expect_equal(rel$team_code[rel$name_ko == "대체된 투수"], "LG")
  expect_equal(rel$reason[rel$name_ko == "가상 타자"], "성적 부진")
  expect_equal(rel$reason[rel$name_ko == "대체된 투수"], "가상 대체으로 대체")
})

test_that("season rosters combine signings with releases", {
  r <- season_rosters_from_moves(parse_foreign_moves(moves_fixture, 2022))
  expect_setequal(r$name_ko, c("가상 투수", "가상 타자", "가상 선발 표기", "가상 마무리", "오래된 투수", "가상 대체"))
  expect_false("떠난 투수" %in% r$name_ko)  # not re-signed: wasn't on the club this season
  expect_true(r$released[r$name_ko == "가상 타자"])
  expect_equal(r$release_reason[r$name_ko == "가상 타자"], "성적 부진")
  expect_false(r$released[r$name_ko == "가상 투수"])
  expect_equal(r$how[r$name_ko == "가상 대체"], "mid new")
})
