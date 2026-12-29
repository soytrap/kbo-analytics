# Parses the "<team>의 외국인 선수 목록" pages on Korean Wikipedia into one
# row per foreign player per season.
#
# Each page's first wikitable has the layout:
#   연도 | 투수: 선수, 시즌 성적, 참고 | 타자: 선수, 포지션, 시즌 성적, 참고
# with the year cell spanning several rows. These pages are well kept up to
# about 2018 and patchy after that (checked 2026-11-09), so recent seasons
# have to be added by hand.

foreign_list_title <- function(team_ko_full) paste0(team_ko_full, "의 외국인 선수 목록")

# Expands an HTML table into a list of rows, where each row is a list of
# cell nodes. A cell spanning several rows or columns is repeated in every
# slot it covers, so column positions line up.
table_grid <- function(table) {
  rows <- xml2::xml_find_all(table, "./tbody/tr|./tr")
  pending <- list()  # column index (as character) -> list(node, rows left)
  grid <- vector("list", length(rows))

  for (i in seq_along(rows)) {
    cells <- xml2::xml_find_all(rows[[i]], "./th|./td")
    row <- list()
    col <- 1L
    ci <- 1L
    repeat {
      key <- as.character(col)
      if (!is.null(pending[[key]])) {
        row[[col]] <- pending[[key]]$node
        left <- pending[[key]]$left - 1L
        if (left > 0) pending[[key]]$left <- left else pending[[key]] <- NULL
        col <- col + 1L
        next
      }
      if (ci > length(cells)) break
      cell <- cells[[ci]]
      ci <- ci + 1L
      span <- function(attr) {
        n <- suppressWarnings(as.integer(xml2::xml_attr(cell, attr)))
        if (is.na(n) || n < 1) 1L else n
      }
      rs <- span("rowspan")
      for (k in seq_len(span("colspan"))) {
        row[[col]] <- cell
        if (rs > 1) pending[[as.character(col)]] <- list(node = cell, left = rs - 1L)
        col <- col + 1L
      }
    }
    grid[[i]] <- row
  }
  grid
}

cell_text <- function(node) stringr::str_squish(xml2::xml_text(node))

# The player link is the first link that isn't the flag icon. Links to
# missing articles (class "new") have no Wikidata item, so their title is NA.
cell_player <- function(node) {
  a <- xml2::xml_find_first(node, ".//a[not(ancestor::span[contains(@class, 'flagicon')])]")
  is_link  <- !inherits(a, "xml_missing")
  is_red   <- is_link && grepl("\\bnew\\b", xml2::xml_attr(a, "class") %||% "")
  name     <- if (is_link) cell_text(a) else cell_text(node)
  title    <- if (is_link && !is_red) xml2::xml_attr(a, "title") else NA_character_
  country  <- xml2::xml_attr(
    xml2::xml_find_first(node, ".//span[contains(@class, 'flagicon')]//a"), "title"
  )
  list(name_ko = name, wiki_title = title, nationality = country)
}

roster_entry <- function(season, role, name_cell, position_cell, summary_cell, note_cell) {
  p <- cell_player(name_cell)
  if (is.na(p$name_ko) || !nzchar(p$name_ko)) return(NULL)
  tibble::tibble(
    season      = season,
    role        = role,
    name_ko     = p$name_ko,
    wiki_title  = p$wiki_title,
    nationality = p$nationality,
    position    = if (is.null(position_cell)) "투수" else cell_text(position_cell),
    summary     = cell_text(summary_cell),
    note        = cell_text(note_cell)
  )
}

parse_foreign_roster <- function(html, team_code) {
  doc   <- xml2::read_html(html)
  table <- xml2::xml_find_first(doc, "//table[contains(@class, 'wikitable')]")
  grid  <- table_grid(table)

  rows <- purrr::map(grid, function(r) {
    if (length(r) < 8) return(NULL)
    season <- as.integer(stringr::str_extract(cell_text(r[[1]]), "(19|20)\\d{2}"))
    if (is.na(season)) return(NULL)  # header rows
    dplyr::bind_rows(
      roster_entry(season, "P", r[[2]], NULL,   r[[3]], r[[4]]),
      roster_entry(season, "H", r[[5]], r[[6]], r[[7]], r[[8]])
    )
  })

  dplyr::bind_rows(rows) |>
    dplyr::mutate(team_code = team_code, .before = 1) |>
    dplyr::distinct(team_code, season, role, name_ko, .keep_all = TRUE)
}

# "37경기 8승 10패 2세이브, 평균자책 6.14" -> g, w, l, sv, hld, era
# ERA appears as 평균자책, 평균자책점, 평균 자책, or the older 방어율/방어률.
parse_pitcher_summary <- function(x) {
  int <- function(pattern) as.integer(stringr::str_match(x, pattern)[, 2])
  era_pattern <- "(?:평균\\s*자책점?|방어[율률])\\s*([0-9]+(?:\\.[0-9]+)?)"
  tibble::tibble(
    g   = int("(\\d+)\\s*경기"),
    w   = int("(\\d+)\\s*승(?!률)"),
    l   = int("(\\d+)\\s*패"),
    sv  = int("(\\d+)\\s*세이브"),
    hld = int("(\\d+)\\s*홀드"),
    era = as.numeric(stringr::str_match(x, era_pattern)[, 2])
  )
}

# Some rows name a player without linking the article (e.g. a second stint
# with another club). Copy the Wikidata link from the player's other rows, but only
# when that Korean name maps to exactly one player.
fill_links_by_name <- function(roster) {
  known <- roster |>
    dplyr::filter(!is.na(mlbam_id)) |>
    dplyr::distinct(name_ko, qid, name_en, birth_date, mlbam_id) |>
    dplyr::group_by(name_ko) |>
    dplyr::filter(dplyr::n_distinct(mlbam_id) == 1) |>
    dplyr::slice(1) |>
    dplyr::ungroup()

  roster |>
    dplyr::left_join(known, by = "name_ko", suffix = c("", ".known")) |>
    dplyr::mutate(
      linked_by_name = is.na(mlbam_id) & !is.na(mlbam_id.known),
      qid        = dplyr::coalesce(qid, qid.known),
      name_en    = dplyr::coalesce(name_en, name_en.known),
      birth_date = dplyr::coalesce(birth_date, birth_date.known),
      mlbam_id   = dplyr::coalesce(mlbam_id, mlbam_id.known)
    ) |>
    dplyr::select(-dplyr::ends_with(".known"))
}

# "103경기 15홈런 70타점, 타율 0.338" -> g, hr, rbi, sb, avg
parse_hitter_summary <- function(x) {
  int <- function(pattern) as.integer(stringr::str_match(x, pattern)[, 2])
  tibble::tibble(
    g   = int("(\\d+)\\s*경기"),
    hr  = int("(\\d+)\\s*홈런"),
    rbi = int("(\\d+)\\s*타점"),
    sb  = int("(\\d+)\\s*도루"),
    avg = as.numeric(stringr::str_match(x, "타율\\s*([01]?\\.[0-9]+)")[, 2])
  )
}

# Notes like 방출 (released), 퇴출 (cut), 웨이버 (waived) or 교체/대체
# (replaced) mean the club let the player go before the season ended.
is_released_note <- function(note) {
  stringr::str_detect(dplyr::coalesce(note, ""), "방출|퇴출|웨이버|교체|대체|계약 ?해지")
}
