# MLB Stats API (statsapi.mlb.com): MLB and minor-league stats.
#
# Terms: "Only individual, non-commercial, non-bulk use of the Materials is
# permitted" (gdx.mlb.com/components/copyright.txt). So this project only
# requests the players on its own roster, caches every response, and never
# commits or republishes the raw data. A monetized channel would need
# permission from MLBAM.

mlb_get <- function(path, query = list(), cache_tag = NULL) {
  cached_json("mlb", paste0("https://statsapi.mlb.com/api/v1/", path), query, cache_tag = cache_tag)
}

# MLB sport IDs for the levels the study uses.
mlb_levels <- c(`1` = "MLB", `11` = "AAA", `12` = "AA")

# Innings as the API writes them ("183.1" = 183 and 1/3) -> outs.
ip_to_outs <- function(ip) {
  ip <- as.character(ip)
  whole <- suppressWarnings(as.integer(sub("\\..*$", "", ip)))
  frac  <- suppressWarnings(as.integer(ifelse(grepl("\\.", ip), sub("^.*\\.", "", ip), "0")))
  ifelse(is.na(whole) | is.na(frac) | frac > 2, NA_integer_, whole * 3L + frac)
}

# One row per player, season, level and team. The API also returns total
# rows without a team (multi-team or all-levels sums); those are dropped so
# nothing is counted twice.
# MLB files the Mexican League (LMB) under sport 11, "AAA", through 2020.
# It's an independent league with a very different run environment, so
# its seasons get their own level and stay out of the Triple-A features.
mexican_league_id <- 125L

parse_mlb_pitching <- function(json, mlbam_id) {
  # Players with no MLB/MiLB pitching at all come back with an empty "stats".
  splits <- purrr::pluck(json, "stats", 1, "splits", .default = list())
  purrr::map(splits, function(s) {
    if (is.null(s$team)) return(NULL)
    st <- s$stat
    league_id <- as.integer(s$league$id %||% NA_integer_)
    tibble::tibble(
      mlbam_id = as.integer(mlbam_id),
      season   = as.integer(s$season),
      sport_id = as.integer(s$sport$id),
      level    = if (identical(league_id, mexican_league_id)) "LMB" else json_chr(s$sport$abbreviation),
      league   = json_chr(s$league$name),
      team     = json_chr(s$team$name),
      g        = json_num(st$gamesPlayed),
      gs       = json_num(st$gamesStarted),
      outs     = ip_to_outs(st$inningsPitched),
      bf       = json_num(st$battersFaced),
      h        = json_num(st$hits),
      hr       = json_num(st$homeRuns),
      bb       = json_num(st$baseOnBalls),
      ibb      = json_num(st$intentionalWalks),
      hbp      = json_num(st$hitByPitch),
      so       = json_num(st$strikeOuts),
      r        = json_num(st$runs),
      er       = json_num(st$earnedRuns),
      go       = json_num(st$groundOuts),
      ao       = json_num(st$airOuts)
    )
  }) |>
    purrr::list_rbind()
}

mlb_pitching_history <- function(mlbam_id) {
  json <- mlb_get(sprintf("people/%s/stats", mlbam_id), list(
    stats = "yearByYear", group = "pitching", leagueListId = "mlb_milb"
  ))
  parse_mlb_pitching(json, mlbam_id)
}

# Bio for many players at once: birth date and throwing hand.
mlb_people <- function(ids) {
  ids <- unique(stats::na.omit(as.integer(ids)))
  chunks <- split(ids, ceiling(seq_along(ids) / 100))
  purrr::map(chunks, function(chunk) {
    j <- mlb_get("people", list(personIds = paste(chunk, collapse = ",")))
    purrr::map(j$people, function(p) tibble::tibble(
      mlbam_id   = as.integer(p$id),
      full_name  = json_chr(p$fullName),
      birth_date = as.Date(json_chr(p$birthDate)),
      throws     = json_chr(p$pitchHand$code),
      position   = json_chr(p$primaryPosition$abbreviation)
    )) |>
      purrr::list_rbind()
  }) |>
    purrr::list_rbind()
}

# Current MLB free agents (major-league contracts only). Minor-league free
# agents, the usual KBO pool, are not on this list.
mlb_free_agents <- function(season) {
  j <- mlb_get("people/freeAgents", list(season = season))
  purrr::map(j$freeAgents %||% list(), function(f) tibble::tibble(
    mlbam_id      = as.integer(f$player$id),
    name          = json_chr(f$player$fullName),
    position      = json_chr(f$position$abbreviation),
    original_team = json_chr(f$originalTeam$name),
    new_team      = json_chr(f$newTeam$name),
    date_declared = as.Date(json_chr(f$dateDeclared))
  )) |>
    purrr::list_rbind()
}

# Levels people/search covers. Without sportIds it skips many players who
# never reached MLB (Lachlan Wells, Ronnie Williams, Coen Wynne).
# 1 MLB, 11 AAA, 12 AA, 13 High-A, 14 Single-A, 16 Rookie, 17 Winter Leagues.
mlb_search_sports <- "1,11,12,13,14,16,17"

# English name -> MLB ID, only when the search finds exactly one pitcher.
# Anything else comes back NA, for a person to resolve by hand.
mlb_find_pitcher <- function(name_en) {
  j <- mlb_get("people/search", list(names = name_en, sportIds = mlb_search_sports))
  hits <- purrr::keep(j$people %||% list(), function(p) identical(p$primaryPosition$abbreviation, "P"))
  if (length(hits) == 1) as.integer(hits[[1]]$id) else NA_integer_
}
