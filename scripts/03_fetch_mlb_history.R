# Fetches MLB and minor-league pitching history, plus birth date and
# throwing hand, for every pitcher in data-raw/foreign_players/kbo_pitching.csv,
# and loads everything into data/kbo.duckdb.
#
# Only the players in your file are requested (one request each, cached in
# data/cache/mlb/), in line with MLB's "individual, non-commercial,
# non-bulk" terms. The raw MLB data stays out of git.
#
#   Rscript scripts/03_fetch_mlb_history.R

invisible(lapply(list.files(here::here("R"), pattern = "\\.R$", full.names = TRUE), source))

# The study covers KBO seasons from 2010 on; older rows stay in the CSV for
# reference but aren't fetched.
study_start <- 2010L
kbo <- read_kbo_pitching_csv(here::here("data-raw", "foreign_players", "kbo_pitching.csv")) |>
  dplyr::filter(season >= study_start)

# Rows you added by hand may have an English name but no MLB ID. Fill those
# in when MLB's search finds exactly one pitcher by that name. A name match
# can still be the wrong person, so every one is printed for you to check.
kbo$id_source <- ifelse(is.na(kbo$mlbam_id), NA_character_, "file")
need <- kbo |>
  dplyr::filter(is.na(mlbam_id), !is.na(name_en)) |>
  dplyr::distinct(name_en)
if (nrow(need)) {
  cli::cli_alert_info("Looking up MLB IDs for {nrow(need)} name{?s}.")
  need$found_id <- purrr::map_int(need$name_en, mlb_find_pitcher)
  kbo <- kbo |>
    dplyr::left_join(need, by = "name_en") |>
    dplyr::mutate(
      id_source = ifelse(is.na(mlbam_id) & !is.na(found_id), "name search", id_source),
      mlbam_id  = dplyr::coalesce(mlbam_id, found_id)
    ) |>
    dplyr::select(-found_id)
  matched <- need |> dplyr::filter(!is.na(found_id))
  if (nrow(matched)) {
    cli::cli_alert_info("Matched by name. Check these, and copy correct IDs into the CSV:")
    cli::cli_bullets(stats::setNames(
      sprintf("%s -> https://www.mlb.com/player/%d", matched$name_en, matched$found_id),
      rep("*", nrow(matched))
    ))
  }
  unresolved <- need$name_en[is.na(need$found_id)]
  if (length(unresolved)) {
    cli::cli_alert_warning("No single match for {.val {unresolved}}. Add mlbam_id by hand (from the player's MLB.com URL).")
  }
}

ids <- sort(unique(stats::na.omit(kbo$mlbam_id)))
cli::cli_alert_info("Fetching history for {length(ids)} pitcher{?s} (about one per second the first time).")
pro    <- purrr::map(ids, mlb_pitching_history, .progress = TRUE) |> purrr::list_rbind()
people <- mlb_people(ids)

# Triple-A league averages for every season a pre-KBO window can touch
# (two requests per season, league totals only).
env_seasons <- setdiff(seq(study_start - 2L, max(kbo$season)), 2020L)  # no minor-league season in 2020
cli::cli_alert_info("Fetching Triple-A league averages for {length(env_seasons)} seasons.")
aaa_env <- purrr::map(env_seasons, aaa_team_pitching) |> purrr::list_rbind() |> aaa_league_env()

con <- kbo_connect()
# Keep league averages another script added for other seasons (the scouting
# board adds the newest one); replace only the seasons fetched here.
if (DBI::dbExistsTable(con, "aaa_league_env")) {
  other <- tibble::as_tibble(DBI::dbGetQuery(con, "SELECT * FROM aaa_league_env")) |>
    dplyr::filter(!season %in% env_seasons)
  aaa_env <- dplyr::arrange(dplyr::bind_rows(aaa_env, other), season, league)
}
db_replace(con, "kbo_foreign_pitching", kbo)
db_replace(con, "mlb_milb_pitching", pro)
db_replace(con, "mlb_people", people)
db_replace(con, "aaa_league_env", aaa_env)
DBI::dbDisconnect(con)

debuts <- kbo_debuts(kbo)
with_aaa <- pre_kbo_features(debuts, pro, people) |>
  dplyr::filter(!is.na(aaa_bf), aaa_bf >= 100)
cli::cli_alert_success(paste(
  "Loaded {nrow(kbo)} KBO pitcher-seasons, {nrow(pro)} MLB/MiLB team-seasons.",
  "{nrow(with_aaa)} of {nrow(debuts)} KBO debuts have 100+ batters faced in Triple-A in the two seasons before."
))
