# Builds the foreign-player roster from Korean Wikipedia, links players
# through Wikidata to English names, birth dates and MLB IDs, and seeds the
# hand-maintained pitching file.
#
# Two Wikipedia sources (CC BY-SA 4.0, credit it):
#   - the ten "<team>의 외국인 선수 목록" pages: seasons, ERA, release notes.
#     Good through about 2019.
#   - the "<year>년 KBO 리그" season pages: each club's new, re-signed and
#     mid-season foreign signings, plus releases with reasons. Present for
#     2020–2024.
#
# Writes (all committed):
#   data-raw/foreign_players/roster_wikipedia.csv  team pages, rebuilt every run
#   data-raw/foreign_players/moves_wikipedia.csv   season pages, rebuilt every run
#   data-raw/foreign_players/kbo_pitching.csv      YOUR file: created on the
#       first run, then only appended to. Rows already in it are never
#       changed, so your edits are safe. A row you delete comes back on the
#       next run if Wikipedia still has it.
#
#   Rscript scripts/02_seed_foreign_roster.R

invisible(lapply(list.files(here::here("R"), pattern = "\\.R$", full.names = TRUE), source))

out_dir <- here::here("data-raw", "foreign_players")
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)
move_seasons <- 2020:2025

# 1. Team pages ---------------------------------------------------------------
cli::cli_h2("Team pages")
roster <- purrr::map2(kbo_teams$team_ko_full, kbo_teams$code, function(team, code) {
  parse_foreign_roster(wiki_page_html(foreign_list_title(team)), code)
}) |>
  purrr::list_rbind()

links <- wiki_title_qids(roster$wiki_title)
roster <- roster |>
  dplyr::left_join(links, by = "wiki_title") |>
  dplyr::left_join(wikidata_people(links$qid), by = "qid") |>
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

# 2. Season pages -------------------------------------------------------------
cli::cli_h2("Season pages ({min(move_seasons)}–{max(move_seasons)})")
moves <- purrr::map(move_seasons, function(season) {
  parse_foreign_moves(wiki_page_wikitext(season_page_title(season)), season)
}) |>
  purrr::list_rbind()

move_links <- wiki_title_qids(moves$wiki_title)
moves <- moves |>
  dplyr::left_join(move_links, by = "wiki_title") |>
  dplyr::left_join(wikidata_people(move_links$qid), by = "qid")

# Pitcher or hitter? MLB's listed position first, then the team pages.
bios <- mlb_people(moves$mlbam_id)
roles_from_team_pages <- roster |>
  dplyr::filter(!is.na(wiki_title)) |>
  dplyr::distinct(wiki_title, role) |>
  dplyr::group_by(wiki_title) |>
  dplyr::filter(dplyr::n() == 1) |>
  dplyr::ungroup() |>
  dplyr::rename(team_page_role = role)

moves <- moves |>
  dplyr::left_join(dplyr::select(bios, mlbam_id, mlb_position = position), by = "mlbam_id") |>
  dplyr::left_join(roles_from_team_pages, by = "wiki_title") |>
  dplyr::mutate(role = dplyr::case_when(
    mlb_position %in% c("P", "TWP") ~ "P",
    !is.na(mlb_position)            ~ "H",
    .default = team_page_role
  )) |>
  dplyr::select(-team_page_role)
readr::write_csv(moves, file.path(out_dir, "moves_wikipedia.csv"), na = "")

moves_with_role <- dplyr::distinct(moves, wiki_title, role)
season_rows <- season_rosters_from_moves(moves) |>
  dplyr::left_join(moves_with_role, by = "wiki_title") |>
  dplyr::left_join(dplyr::distinct(moves, wiki_title, name_en, mlbam_id), by = "wiki_title")

unknown <- season_rows |> dplyr::filter(is.na(role))
if (nrow(unknown)) {
  cli::cli_alert_warning("Couldn't tell pitcher from hitter for these. Add the pitchers by hand:")
  cli::cli_bullets(stats::setNames(
    sprintf("%d %s %s (%s)", unknown$season, unknown$team_code, unknown$name_ko, unknown$how),
    rep("*", nrow(unknown))
  ))
}

# 3. Seed the pitching file -----------------------------------------------------
from_team_pages <- roster |>
  dplyr::filter(role == "P") |>
  dplyr::transmute(season, team_code, name_ko, name_en, mlbam_id, g, era_listed = era,
                   released, source = "wikipedia")
from_season_pages <- season_rows |>
  dplyr::filter(role == "P") |>
  dplyr::transmute(season, team_code, name_ko, name_en, mlbam_id, g = NA_integer_,
                   era_listed = NA_real_, released, source = "wikipedia-season-page")

row_key <- function(df) paste(df$season, df$team_code, dplyr::coalesce(as.character(df$mlbam_id), df$name_ko))

seed <- dplyr::bind_rows(from_team_pages, from_season_pages) |>
  dplyr::mutate(
    gs = NA_integer_, ip = NA_character_, bf = NA_integer_, so = NA_integer_,
    bb = NA_integer_, hbp = NA_integer_, hr = NA_integer_, er = NA_integer_
  ) |>
  dplyr::filter(!duplicated(row_key(dplyr::pick(dplyr::everything())))) |>  # team pages win
  dplyr::select(season, team_code, name_ko, name_en, mlbam_id, g, gs, ip, bf, so, bb,
                hbp, hr, er, era_listed, released, source)

entry_path <- file.path(out_dir, "kbo_pitching.csv")
if (!file.exists(entry_path)) {
  readr::write_csv(seed, entry_path, na = "")
  cli::cli_alert_success("Created {.path {entry_path}} with {nrow(seed)} pitcher-seasons.")
} else {
  existing <- readr::read_csv(entry_path, col_types = kbo_pitching_col_types, progress = FALSE)
  new_rows <- seed |>
    dplyr::filter(
      !row_key(seed) %in% row_key(existing),
      !paste(season, team_code, name_ko) %in% paste(existing$season, existing$team_code, existing$name_ko)
    ) |>
    dplyr::arrange(season, team_code, name_ko)
  if (nrow(new_rows)) {
    # Append only: the rows already in your file are left exactly as they are.
    readr::write_csv(new_rows[names(existing)[names(existing) %in% names(new_rows)]],
                     entry_path, append = TRUE, na = "")
    cli::cli_alert_success("Added {nrow(new_rows)} pitcher-season{?s} to {.path {entry_path}}:")
    print(dplyr::count(new_rows, season, name = "added"), n = Inf)
  } else {
    cli::cli_alert_success("{.path {entry_path}} already has every Wikipedia pitcher-season.")
  }
}

# 4. Coverage -----------------------------------------------------------------
cli::cli_h2("Pitchers per season in your file")
final <- readr::read_csv(entry_path, col_types = kbo_pitching_col_types, progress = FALSE)
final |>
  dplyr::filter(season >= 2010) |>
  dplyr::group_by(season) |>
  dplyr::summarise(pitchers = dplyr::n(), with_mlb_id = sum(!is.na(mlbam_id)),
                   with_stat_line = sum(!is.na(bf)), .groups = "drop") |>
  print(n = Inf)
