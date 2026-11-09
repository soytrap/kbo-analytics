# Foreign-player moves from Korean Wikipedia's "<year>년 KBO 리그" pages.
# Under 선수 이동 they list, per club:
#   === 시즌 전 ===  신규 영입 / 재계약 성공 / 재계약 포기 외국인 선수
#   === 시즌 중 ===  방출 외국인 선수 (with 사유) / 신규 영입 외국인 선수
# Checked 2026-11-09: present on the 2020–2024 pages, missing from 2025.

season_page_title <- function(season) paste0(season, "년 KBO 리그")

wiki_page_wikitext <- function(title, lang = "ko") {
  j <- cached_json("wikipedia", wiki_api(lang), list(
    action = "parse", page = title, prop = "wikitext", redirects = 1,
    format = "json", formatversion = 2
  ))
  if (!is.null(j$error)) cli::cli_abort("Wikipedia {lang}: {j$error$info} ({.val {title}})")
  j$parse$wikitext
}

# Article title of a club (current or former name) -> franchise code.
team_code_from_name <- function(x) {
  patterns <- c(
    LG = "^LG 트윈스",          OB = "^두산 베어스",   NC = "^NC 다이노스",
    SK = "^(SSG 랜더스|SK 와이번스)", WO = "^(키움|넥센) 히어로즈",
    SS = "^삼성 라이온즈",      HT = "^KIA 타이거즈",  KT = "^(kt|KT) 위즈",
    HH = "^한화 이글스",        LT = "^롯데 자이언츠"
  )
  out <- rep(NA_character_, length(x))
  for (code in names(patterns)) out[is.na(out) & grepl(patterns[[code]], x)] <- code
  out
}

move_list_names <- c(
  "신규 영입 외국인 선수"   = "new",
  "재계약 성공 외국인 선수" = "re-signed",
  "재계약 포기 외국인 선수" = "not re-signed",
  "방출 외국인 선수"        = "released"
)

wiki_link_re <- "\\[\\[([^\\]|]+)(?:\\|([^\\]]*))?\\]\\]"

# "[[a|b]]" -> "b", "[[a]]" -> "a"
strip_wiki_links <- function(x) gsub("\\[\\[(?:[^\\]|]*\\|)?([^\\]]*)\\]\\]", "\\1", x, perl = TRUE)

# One "** ..." line -> one row per player. Lines come in two orders:
#   ** [[Club]] : [[Player A]], [[Player B]]
#   ** [[Player]] : [[Club]] (사유 : 성적 부진)
parse_move_line <- function(line, season, section, list_name) {
  reasons <- stringr::str_match_all(line, paste0(wiki_link_re, "\\s*\\(사유\\s*:?\\s*([^)]*)\\)"))[[1]]
  reason_by_title <- stats::setNames(strip_wiki_links(trimws(reasons[, 4])), trimws(reasons[, 2]))

  # Drop parenthesized text, so a player named inside a reason
  # ("사유 : [[X]]으로 대체") isn't read as part of this move.
  links <- stringr::str_match_all(gsub("\\([^)]*\\)", "", line), wiki_link_re)[[1]]
  if (!nrow(links)) return(NULL)

  title <- trimws(links[, 2])
  label <- ifelse(is.na(links[, 3]) | !nzchar(links[, 3]), title, trimws(links[, 3]))
  codes <- team_code_from_name(title)
  team  <- codes[!is.na(codes)][1]
  if (is.na(team)) return(NULL)

  is_player <- is.na(codes)
  if (!any(is_player)) return(NULL)

  reason <- unname(reason_by_title[title[is_player]])
  # Player-first lines put the reason right after the club link, so it was
  # keyed by the club. It belongs to the line's one player.
  club_reason <- stats::na.omit(unname(reason_by_title[title[!is_player]]))
  if (sum(is_player) == 1 && is.na(reason) && length(club_reason)) reason <- club_reason[[1]]

  tibble::tibble(
    season     = as.integer(season),
    section    = section,
    list       = list_name,
    team_code  = team,
    name_ko    = label[is_player],
    wiki_title = title[is_player],
    reason     = reason
  )
}

parse_foreign_moves <- function(wikitext, season) {
  text <- gsub("<ref[^>]*/>", "", wikitext, perl = TRUE)
  text <- gsub("(?s)<ref[^>]*>.*?</ref>", "", text, perl = TRUE)
  lines <- strsplit(text, "\n", fixed = TRUE)[[1]]

  section <- NA_character_
  list_name <- NA_character_
  rows <- list()
  for (line in lines) {
    if (grepl("^==", line)) {
      section <- if (grepl("^===\\s*시즌 전\\s*===", line)) "pre"
                 else if (grepl("^===\\s*시즌 중\\s*===", line)) "mid"
                 else NA_character_
      list_name <- NA_character_
    } else if (grepl("^\\*[^*]", line)) {
      list_name <- unname(move_list_names[trimws(sub("^\\*", "", line))])
    } else if (grepl("^\\*\\*", line) && !is.na(section) && !is.na(list_name)) {
      rows[[length(rows) + 1]] <- parse_move_line(line, season, section, list_name)
    }
  }
  dplyr::bind_rows(rows)
}

# Moves -> one row per player who was on a club that season (signed before
# or during it), with the mid-season release and its reason when listed.
season_rosters_from_moves <- function(moves) {
  if (!nrow(moves)) return(moves)
  released <- moves |>
    dplyr::filter(list == "released") |>
    dplyr::distinct(season, team_code, wiki_title, .keep_all = TRUE) |>
    dplyr::transmute(season, team_code, wiki_title, released = TRUE, release_reason = reason)

  moves |>
    dplyr::filter(list %in% c("new", "re-signed")) |>
    dplyr::mutate(how = paste(section, list)) |>
    dplyr::distinct(season, team_code, wiki_title, .keep_all = TRUE) |>
    dplyr::left_join(released, by = c("season", "team_code", "wiki_title")) |>
    dplyr::mutate(released = dplyr::coalesce(released, FALSE)) |>
    dplyr::select(season, team_code, name_ko, wiki_title, how, released, release_reason)
}
