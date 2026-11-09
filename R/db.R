# Local DuckDB database at data/kbo.duckdb. It is rebuilt from data-raw/
# by the scripts, so it is safe to delete.

kbo_db_path <- function() here::here("data", "kbo.duckdb")

kbo_connect <- function(path = kbo_db_path(), read_only = FALSE) {
  # shared_home = FALSE: this project uses no DuckDB extensions, so a
  # temporary home dir is fine and keeps DuckDB's startup notice quiet.
  drv <- duckdb::duckdb(dbdir = path, read_only = read_only, shared_home = FALSE)
  DBI::dbConnect(drv)
}

team_season_fields <- c("season", "team_code", "g", "w", "l", "d", "r", "ra")

# Replaces every row for the seasons in `df`, so reloading a season after
# fixing the CSV never leaves duplicates.
write_team_season <- function(con, df) {
  df <- df[team_season_fields]
  if (!DBI::dbExistsTable(con, "team_season")) {
    DBI::dbCreateTable(con, "team_season", df)
  }
  DBI::dbWithTransaction(con, {
    for (s in unique(df$season)) {
      DBI::dbExecute(con, "DELETE FROM team_season WHERE season = ?", params = list(s))
    }
    DBI::dbAppendTable(con, "team_season", df)
  })
  invisible(nrow(df))
}

# Replaces a whole table. For tables that are fully rebuilt by a script.
db_replace <- function(con, name, df) {
  DBI::dbWriteTable(con, name, as.data.frame(df), overwrite = TRUE)
  invisible(nrow(df))
}

read_team_season <- function(con, season) {
  DBI::dbGetQuery(
    con,
    "SELECT * FROM team_season WHERE season = ? ORDER BY team_code",
    params = list(as.integer(season))
  ) |>
    tibble::as_tibble()
}
