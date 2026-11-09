# Polite, cached HTTP for the sources this project is allowed to read with
# a program (see data-raw/README.md): the Wikipedia and Wikidata APIs, and
# the MLB Stats API for individual, non-commercial use.
#
# Every response is saved under data/cache/<source>/, so each request is
# made once, ever. Delete a cached file to force a refetch.

kbo_user_agent <- "kbo-analytics/0.1 (personal research project; R httr2)"

cache_dir <- function(source) {
  dir <- here::here("data", "cache", source)
  dir.create(dir, showWarnings = FALSE, recursive = TRUE)
  dir
}

# GET `url` with `query`, at most one request per `min_interval` seconds
# per source, and return the parsed JSON (cached on disk).
cached_json <- function(source, url, query = list(), headers = list(),
                        min_interval = 1) {
  key  <- rlang::hash(list(url, query, headers))
  path <- file.path(cache_dir(source), paste0(key, ".json"))

  if (!file.exists(path)) {
    req <- httr2::request(url) |>
      httr2::req_url_query(!!!query) |>
      httr2::req_user_agent(kbo_user_agent) |>
      httr2::req_throttle(rate = 1 / min_interval, realm = source) |>
      httr2::req_retry(max_tries = 3) |>
      httr2::req_timeout(60)
    if (length(headers)) req <- httr2::req_headers(req, !!!headers)
    resp <- httr2::req_perform(req)
    # Write to a temp file first so an interrupted run never leaves a
    # half-written cache entry behind.
    tmp <- paste0(path, ".part")
    writeBin(httr2::resp_body_raw(resp), tmp)
    file.rename(tmp, path)
  }

  jsonlite::read_json(path, simplifyVector = FALSE)
}

# NULL-safe scalar helpers for parsed JSON.
json_num <- function(x) if (is.null(x)) NA_real_ else suppressWarnings(as.numeric(x))
json_chr <- function(x) if (is.null(x)) NA_character_ else as.character(x)
