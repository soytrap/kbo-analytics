# testthat runs helper-*.R before the tests: load the project's functions.
invisible(lapply(list.files(here::here("R"), pattern = "\\.R$", full.names = TRUE), source))

# expect_error() whose regex doesn't depend on terminal width (cli wraps
# long messages at the console width).
expect_error_unwrapped <- function(expr, pattern) {
  withr::with_options(list(cli.width = 1000), expect_error(expr, pattern))
}

# Synthetic numbers (season 2099) that pass every league-balance check.
# Not real KBO data.
fixture_path <- function() test_path("fixtures", "team_season_synthetic.csv")
