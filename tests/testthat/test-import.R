good <- function() readr::read_csv(fixture_path(), col_types = team_season_col_types, progress = FALSE)

test_that("a balanced league passes", {
  expect_no_error(read_team_season_csv(fixture_path()))
})

test_that("a typo in runs is caught by the league balance check", {
  df <- good()
  df$r[1] <- df$r[1] + 10
  expect_error_unwrapped(validate_team_season(df), "runs scored .* allowed .* don't match")
})

test_that("a typo in wins is caught", {
  df <- good()
  df$w[1] <- df$w[1] + 1
  df$d[1] <- df$d[1] - 1   # keep W + L + D = G so the league check is what fires
  expect_error_unwrapped(validate_team_season(df), "wins .* losses .* don't match")
})

test_that("W + L + D must equal G", {
  df <- good()
  df$g[2] <- 143L
  expect_error_unwrapped(validate_team_season(df), "doesn't equal G")
})

test_that("unknown team codes are rejected", {
  df <- good()
  df$team_code[1] <- "XX"
  expect_error_unwrapped(validate_team_season(df), "unknown team code")
})

test_that("blank R/RA warns instead of failing", {
  df <- good()
  df$r[3] <- NA
  expect_warning(validate_team_season(df), "not filled in yet")
})

test_that("duplicate teams are rejected", {
  df <- good()
  df <- rbind(df, df[1, ])
  expect_error_unwrapped(validate_team_season(df), "listed twice")
})

test_that("the real 2025 CSV has a consistent standings table", {
  path <- here::here("data-raw", "team_season", "2025.csv")
  # R/RA may still be blank, which only warns.
  df <- suppressWarnings(read_team_season_csv(path))
  expect_equal(nrow(df), 10)
  expect_setequal(df$team_code, kbo_teams$code)
})

test_that("DuckDB round trip replaces a season instead of duplicating it", {
  db <- withr::local_tempfile(fileext = ".duckdb")
  con <- kbo_connect(db)
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  df <- read_team_season_csv(fixture_path())
  write_team_season(con, df)
  write_team_season(con, df)
  back <- read_team_season(con, 2099)
  expect_equal(nrow(back), 10)
  expect_equal(sum(back$r), sum(df$r))
})
