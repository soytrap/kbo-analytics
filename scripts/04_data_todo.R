# Writes data-raw/TODO.md: every value the foreign-pitcher study still needs,
# player by player, in the order worth doing it. Rerun after each data-entry
# session; finished items drop off.
#
#   Rscript scripts/04_data_todo.R
#
# Reads data-raw/ and data/kbo.duckdb, so run 01 and 03 first.

invisible(lapply(list.files(here::here("R"), pattern = "\\.R$", full.names = TRUE), source))

study_start <- 2012L
kbo <- read_kbo_pitching_csv(here::here("data-raw", "foreign_players", "kbo_pitching.csv"))
league <- read_league_pitching_csv(here::here("data-raw", "league_season", "kbo_league_pitching.csv"))

con <- kbo_connect(read_only = TRUE)
db_kbo <- tibble::as_tibble(DBI::dbGetQuery(con, "SELECT * FROM kbo_foreign_pitching"))
pro    <- tibble::as_tibble(DBI::dbGetQuery(con, "SELECT * FROM mlb_milb_pitching"))
people <- tibble::as_tibble(DBI::dbGetQuery(con, "SELECT * FROM mlb_people"))
DBI::dbDisconnect(con)

stat_cols <- c(ip = "IP", bf = "TBF", so = "SO", bb = "BB", hbp = "HBP", hr = "HR", er = "ER")
missing_stats <- function(row) {
  miss <- names(stat_cols)[vapply(names(stat_cols), function(col) is.na(row[[col]]), logical(1))]
  paste(stat_cols[miss], collapse = ", ")
}

# Debuts, using MLB IDs found by name search too (from the last 03 run).
kbo_ids <- kbo |>
  dplyr::left_join(
    db_kbo |> dplyr::select(season, team_code, name_ko, id_db = mlbam_id, id_source),
    by = c("season", "team_code", "name_ko")
  ) |>
  dplyr::mutate(
    # An ID typed into the CSV since the last 03 run is no longer a name match to check.
    id_source = dplyr::if_else(!is.na(mlbam_id), "file", id_source),
    mlbam_id  = dplyr::coalesce(mlbam_id, id_db)
  )

debuts <- kbo_debuts(kbo_ids)
feats  <- pre_kbo_features(debuts, pro, people)
debut_rows <- kbo_ids |>
  dplyr::mutate(player_key = dplyr::coalesce(as.character(mlbam_id), name_ko)) |>
  dplyr::inner_join(dplyr::select(feats, player_key, debut_season, aaa_bf), by = "player_key") |>
  dplyr::filter(season == debut_season, season >= study_start)

complete <- function(df) !is.na(df$ip) & !is.na(df$bf) & !is.na(df$so) & !is.na(df$bb) &
  !is.na(df$hbp) & !is.na(df$hr) & !is.na(df$er)
todo_lines <- debut_rows |> dplyr::filter(!complete(debut_rows))
priority1 <- todo_lines |> dplyr::filter(dplyr::coalesce(aaa_bf, 0) >= 100)
priority2 <- todo_lines |> dplyr::filter(dplyr::coalesce(aaa_bf, 0) < 100)

# Rows added from English Wikipedia carry the pitcher's KBO page and the name the
# KBO registered, so the list can link straight to the page. The link
# is for you to open; no script reads that site.
kbo_page <- function(source) {
  url  <- stringr::str_match(source, "KBO page (https://www\\.koreabaseball\\.com/\\S+)")[, 2]
  name <- stringr::str_match(source, "registered as ([^;]+);")[, 2]
  ifelse(is.na(url), "", sprintf(" → [KBO page, %s](%s)", dplyr::coalesce(name, "the player's name"), url))
}

line_items <- function(df) {
  if (!nrow(df)) return("All done.")
  df <- dplyr::arrange(df, dplyr::desc(season), team_code, name_ko)
  out <- character()
  for (s in unique(df$season)) {
    rows <- df[df$season == s, ]
    out <- c(out, sprintf("\n**%d** (%d)\n", s, nrow(rows)))
    for (i in seq_len(nrow(rows))) {
      r <- rows[i, ]
      out <- c(out, sprintf("- [ ] %s · %s · %s — need: %s%s",
                            r$name_ko, r$team_code, dplyr::coalesce(r$name_en, "?"), missing_stats(r),
                            kbo_page(r$source)))
    }
  }
  out
}

# Pitchers someone checked and found no MLB or minor-league record for.
no_record_path <- here::here("data-raw", "foreign_players", "no_mlb_record.csv")
no_record <- if (file.exists(no_record_path)) {
  readr::read_csv(no_record_path, col_types = readr::cols(.default = "c"))
} else {
  tibble::tibble(name_ko = character())
}

no_id <- kbo_ids |>
  dplyr::filter(season >= study_start, is.na(mlbam_id), !name_ko %in% no_record$name_ko) |>
  dplyr::distinct(name_ko, name_en, .keep_all = TRUE) |>
  dplyr::arrange(dplyr::desc(season))
by_name <- kbo_ids |>
  dplyr::filter(season >= study_start, id_source %in% "name search") |>
  dplyr::distinct(name_en, mlbam_id, .keep_all = TRUE) |>
  dplyr::arrange(dplyr::desc(season))
no_en <- kbo |> dplyr::filter(season >= study_start, is.na(name_en))
rel_2025 <- kbo |> dplyr::filter(season == 2025, is.na(released))
# Team-seasons with fewer than two foreign pitchers: Wikipedia's team lists stop
# early for some clubs (SK's at 2017), so whole seasons can be missing. Stops at
# 2025: for 2026 the file lists only the debuts, not the returning pitchers.
first_season <- c(NC = 2013L, KT = 2015L)
roster_gaps <- tidyr::expand_grid(season = study_start:2025, team_code = kbo_teams$code) |>
  dplyr::filter(season >= dplyr::coalesce(unname(first_season[team_code]), study_start)) |>
  dplyr::left_join(dplyr::count(kbo, season, team_code), by = c("season", "team_code")) |>
  dplyr::mutate(n = dplyr::coalesce(n, 0L)) |>
  dplyr::filter(n < 2) |>
  dplyr::arrange(season, team_code)

league_missing <- setdiff(study_start:2026, league$season)
league_no_bf <- league$season[league$season >= study_start & is.na(league$bf)]

md <- c(
  "# Data to find",
  "",
  sprintf("Generated %s by `scripts/04_data_todo.R`. Rerun it after each session.", Sys.Date()),
  "",
  "## 1. Debut-season stat lines (the main job)",
  "",
  "One row per pitcher, the **first** KBO season only. Find the row in",
  "`data-raw/foreign_players/kbo_pitching.csv` (same season, team and name) and fill the",
  "listed columns from the pitcher's KBO record page. `kbo_pitching.csv` column ← KBO column:",
  "`ip` ← IP, `bf` ← TBF, `so` ← SO, `bb` ← BB, `hbp` ← HBP, `hr` ← HR, `er` ← ER.",
  "If `g` or `era_listed` is blank, fill those too (← G, ERA).",
  "",
  "On koreabaseball.com, search the surname. If nothing comes up, try the first name: the",
  "KBO registered some players that way (라일리 Thompson, 로건 Allen, 패트릭 Murphy, and",
  "헤이수스 for Enmanuel De Jesus). Failing that: 기록실 → 선수기록 → 투수, pick the season",
  "and team, and click the name. Screenshot the 통산기록 tab, with the birth date in view.",
  "",
  sprintf("### Priority 1: %d pitchers with Triple-A history (the model uses these)", nrow(priority1)),
  line_items(priority1),
  "",
  sprintf("### Priority 2: %d pitchers with little or no Triple-A history found", nrow(priority2)),
  "",
  "Mostly pitchers who came from Japan (NPB) or barely pitched in Triple-A. Pitchers",
  "with no MLB ID yet (section 3) also land here. After you add the ID and rerun",
  "`scripts/03_fetch_mlb_history.R`, they move up to priority 1 if they pitched in AAA.",
  line_items(priority2),
  "",
  "## 2. League totals, one row per season",
  "",
  "File: `data-raw/league_season/kbo_league_pitching.csv`. For each season:",
  "기록실 → 팀기록 → 투수, 합계 row: IP, H, HR, BB, HBP, SO, R, ER, ERA.",
  "Then 기록실 → 팀기록 → 타자, 합계 row: **PA** goes in `bf`.",
  "",
  if (length(league_missing)) paste0("- [ ] ", league_missing) else NULL,
  if (length(league_no_bf)) c(
    sprintf("- [ ] `bf` only, for %s: the **PA** in the 합계 row of 기록실 → 팀기록 → 타자.",
            paste(league_no_bf, collapse = ", ")),
    "  (If the pitching table's second page, ▶ next to 기록보기, shows TBF, that works too.)"
  ) else NULL,
  if (!length(league_missing) && !length(league_no_bf)) "All done." else NULL,
  "",
  "## 3. MLB IDs to add by hand",
  "",
  "Search the English name on mlb.com and open the player. The ID is the number at the",
  "end of the URL (mlb.com/player/merrill-kelly-**518876**). Two players share a name?",
  "Pick the one whose birth date and teams fit (birth year is on the player's KBO page).",
  "Put the number in `mlbam_id` on **every** row of that player.",
  "",
  "mlb.com's search box finds news, not every player. If you can't find someone, try",
  "the player's other surname (C.C. Mercedes is Cristopher Crisostomo), then ask Claude to search",
  "MLB's player database. If that finds nothing either (a pitcher from Japan or Taiwan, say),",
  "add a row to `data-raw/foreign_players/no_mlb_record.csv`, and the name drops off this list.",
  "The pitcher stays out of the model, which needs a US record.",
  "",
  if (nrow(no_id)) sprintf("- [ ] %s · %s (%d %s)", no_id$name_ko, dplyr::coalesce(no_id$name_en, "English name unknown"),
                           no_id$season, no_id$team_code) else "All done.",
  if (nrow(no_record)) c("", sprintf("Checked, no MLB record (%d): %s", nrow(no_record),
                                     paste(no_record$name_ko, collapse = ", "))) else NULL,
  "",
  "## 4. MLB IDs matched by name: check each one",
  "",
  "Open the link and confirm it's the same person: birth date, and minor-league or MLB",
  "teams in the year or two before the move to Korea. If right, copy the number into",
  "`mlbam_id` in the CSV. If wrong, put the correct one.",
  "",
  if (nrow(by_name)) sprintf("- [ ] %s (%s, %d %s) → https://www.mlb.com/player/%d",
                             by_name$name_en, by_name$name_ko, by_name$season, by_name$team_code,
                             as.integer(by_name$mlbam_id)) else "All done.",
  "",
  "## 5. Other blanks",
  "",
  if (nrow(no_en)) sprintf("- [ ] English name for %s (%d %s)", no_en$name_ko, no_en$season, no_en$team_code) else NULL,
  if (nrow(rel_2025)) c(
    "- [ ] 2025 `released`: TRUE for each pitcher let go mid-season, FALSE otherwise:",
    paste0("  ", paste(rel_2025$name_ko, collapse = ", "))
  ) else NULL,
  "",
  "## 6. Team-seasons that may be missing pitchers",
  "",
  "These have fewer than two foreign pitchers in `kbo_pitching.csv`. Wikipedia's team lists",
  "stop early for some clubs. On koreabaseball.com: 기록실 → 선수기록 → 투수, pick the season",
  "and team, and screenshot the 통산기록 page of any foreign pitcher not already listed.",
  "",
  if (nrow(roster_gaps)) sprintf("- [ ] %d %s (%d listed)", roster_gaps$season, roster_gaps$team_code, roster_gaps$n) else "None.",
  ""
)

out_path <- here::here("data-raw", "TODO.md")
writeLines(md, out_path, useBytes = TRUE)
cli::cli_alert_success(paste(
  "Wrote {.path {out_path}}: {nrow(priority1)} priority-1 stat lines, {nrow(priority2)} priority-2,",
  "{length(league_missing)} league season{?s} missing, {length(league_no_bf)} without bf,",
  "{nrow(no_id)} ID{?s} to add, {nrow(by_name)} ID{?s} to check."
))
