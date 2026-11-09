# Builds the foreign-player roster from Korean Wikipedia's ten
# "<team>의 외국인 선수 목록" pages, then links each player through Wikidata
# to an English name, birth date and MLB ID.
#
# Writes (both committed; Wikipedia content is CC BY-SA 4.0, credit it):
#   data-raw/foreign_players/roster_wikipedia.csv  rebuilt on every run
#   data-raw/foreign_players/kbo_pitching.csv      created on the first run
#                                                  only. After that it's
#                                                  yours to edit, and new
#                                                  Wikipedia rows go to
#                                                  kbo_pitching_new_from_wikipedia.csv
#
#   Rscript scripts/02_seed_foreign_roster.R

invisible(lapply(list.files(here::here("R"), pattern = "\\.R$", full.names = TRUE), source))

out_dir <- here::here("data-raw", "foreign_players")
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)

cli::cli_h2("Reading Wikipedia team pages")
roster <- purrr::map2(kbo_teams$team_ko_full, kbo_teams$code, function(team, code) {
  parse_foreign_roster(wiki_page_html(foreign_list_title(team)), code)
}) |>
  purrr::list_rbind()

cli::cli_h2("Linking players through Wikidata")
links  <- wiki_title_qids(roster$wiki_title)
people <- wikidata_people(links$qid)

roster <- roster |>
  dplyr::left_join(links, by = "wiki_title") |>
  dplyr::left_join(people, by = "qid") |>
  fill_links_by_name() |>
  dplyr::arrange(season, team_code, role, name_ko)

pitching <- parse_pitcher_summary(roster$summary)
hitting  <- parse_hitter_summary(roster$summary)
is_p <- roster$role == "P"
roster <- roster |>
  dplyr::mutate(
    g        = pitching$g,
    w        = ifelse(is_p, pitching$w, NA),
    l        = ifelse(is_p, pitching$l, NA),
    sv       = ifelse(is_p, pitching$sv, NA),
    hld      = ifelse(is_p, pitching$hld, NA),
    era      = ifelse(is_p, pitching$era, NA),
    hr       = ifelse(is_p, NA, hitting$hr),
    rbi      = ifelse(is_p, NA, hitting$rbi),
    avg      = ifelse(is_p, NA, hitting$avg),
    released = is_released_note(note)
  )

readr::write_csv(roster, file.path(out_dir, "roster_wikipedia.csv"), na = "")

# Seed for the hand-maintained pitching file.
seed <- roster |>
  dplyr::filter(role == "P") |>
  dplyr::transmute(
    season, team_code, name_ko, name_en, mlbam_id, g,
    gs = NA_integer_, ip = NA_character_, bf = NA_integer_, so = NA_integer_,
    bb = NA_integer_, hbp = NA_integer_, hr = NA_integer_, er = NA_integer_,
    era_listed = era, released, source = "wikipedia"
  )

entry_path <- file.path(out_dir, "kbo_pitching.csv")
if (!file.exists(entry_path)) {
  readr::write_csv(seed, entry_path, na = "")
  cli::cli_alert_success("Created {.path {entry_path}} with {nrow(seed)} pitcher-seasons.")
} else {
  existing <- readr::read_csv(entry_path, col_types = kbo_pitching_col_types, progress = FALSE)
  new_rows <- dplyr::anti_join(seed, existing, by = c("season", "team_code", "name_ko"))
  new_path <- file.path(out_dir, "kbo_pitching_new_from_wikipedia.csv")
  if (nrow(new_rows)) {
    readr::write_csv(new_rows, new_path, na = "")
    cli::cli_alert_info("{nrow(new_rows)} pitcher-season{?s} on Wikipedia aren't in your file yet: see {.path {new_path}}.")
  } else {
    cli::cli_alert_success("{.path {entry_path}} already has every Wikipedia pitcher-season.")
  }
}

# Coverage: how many foreign pitchers per season Wikipedia knows about, and
# how many link to an MLB ID. A full season has roughly 20 or more.
cli::cli_h2("Pitcher coverage by season (from Wikipedia)")
coverage <- roster |>
  dplyr::filter(role == "P", season >= 2010) |>
  dplyr::group_by(season) |>
  dplyr::summarise(pitchers = dplyr::n(), with_mlb_id = sum(!is.na(mlbam_id)), .groups = "drop")
print(coverage, n = Inf)
cli::cli_alert_success(
  "Roster: {nrow(roster)} player-seasons, {sum(!is.na(roster$mlbam_id))} linked to an MLB ID."
)
