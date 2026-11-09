# Wikipedia (CC BY-SA 4.0) and Wikidata (CC0) through their official APIs,
# which allow automated access.

wiki_api <- function(lang = "ko") sprintf("https://%s.wikipedia.org/w/api.php", lang)

# Rendered HTML of one article.
wiki_page_html <- function(title, lang = "ko") {
  j <- cached_json("wikipedia", wiki_api(lang), list(
    action = "parse", page = title, prop = "text", redirects = 1,
    format = "json", formatversion = 2
  ))
  if (!is.null(j$error)) cli::cli_abort("Wikipedia {lang}: {j$error$info} ({.val {title}})")
  j$parse$text
}

# Article titles -> Wikidata item IDs (Q...). Follows redirects. 50 titles
# per request, which is the API's limit.
wiki_title_qids <- function(titles, lang = "ko") {
  titles <- unique(stats::na.omit(titles))
  if (!length(titles)) return(tibble::tibble(wiki_title = character(), qid = character()))

  chunks <- split(titles, ceiling(seq_along(titles) / 50))
  purrr::map(chunks, function(chunk) {
    q <- cached_json("wikipedia", wiki_api(lang), list(
      action = "query", titles = paste(chunk, collapse = "|"),
      prop = "pageprops", ppprop = "wikibase_item", redirects = 1,
      format = "json", formatversion = 2
    ))$query

    # Requested title -> final title, through normalization and redirects.
    hop <- function(pairs) stats::setNames(
      vapply(pairs, `[[`, "", "to"), vapply(pairs, `[[`, "", "from")
    )
    normalized <- hop(q$normalized %||% list())
    redirects  <- hop(q$redirects %||% list())
    resolve <- function(t) {
      if (!is.na(normalized[t])) t <- normalized[[t]]
      if (!is.na(redirects[t]))  t <- redirects[[t]]
      t
    }

    page_qid <- stats::setNames(
      vapply(q$pages, function(p) json_chr(p$pageprops$wikibase_item), ""),
      vapply(q$pages, `[[`, "", "title")
    )
    tibble::tibble(
      wiki_title = chunk,
      qid = unname(page_qid[vapply(chunk, resolve, "")])
    )
  }) |>
    purrr::list_rbind()
}

# Wikidata items -> English name, birth date, MLB player ID (property
# P3541, the same ID MLB's own Stats API uses).
wikidata_people <- function(qids) {
  qids <- unique(stats::na.omit(qids))
  if (!length(qids)) {
    return(tibble::tibble(qid = character(), name_en = character(),
                          birth_date = as.Date(character()), mlbam_id = integer()))
  }

  claim <- function(entity, prop) {
    v <- entity$claims[[prop]][[1]]$mainsnak$datavalue$value
    if (is.list(v)) v$time %||% NA_character_ else json_chr(v)
  }
  as_date <- function(time) {
    # Wikidata times look like "+1988-10-14T00:00:00Z"; year-only dates use
    # "-00-00", which isn't a real date, so keep those as NA.
    d <- substr(sub("^[+]", "", time), 1, 10)
    suppressWarnings(as.Date(d, format = "%Y-%m-%d"))
  }

  chunks <- split(qids, ceiling(seq_along(qids) / 50))
  purrr::map(chunks, function(chunk) {
    j <- cached_json("wikidata", "https://www.wikidata.org/w/api.php", list(
      action = "wbgetentities", ids = paste(chunk, collapse = "|"),
      props = "labels|claims", languages = "en", format = "json"
    ))
    purrr::map(j$entities, function(e) {
      tibble::tibble(
        qid        = e$id,
        name_en    = json_chr(e$labels$en$value),
        birth_date = as_date(claim(e, "P569")),
        mlbam_id   = suppressWarnings(as.integer(claim(e, "P3541")))
      )
    }) |>
      purrr::list_rbind()
  }) |>
    purrr::list_rbind()
}
