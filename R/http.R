# Polite, cached HTTP for the sources this project is allowed to read with
# a program (see data-raw/README.md): the Wikipedia and Wikidata APIs, and
# the MLB Stats API for individual, non-commercial use.
#
# Every response is saved under data/cache/<source>/, so each request is
# made once, ever. Delete a cached file to force a refetch.
#
# Some answers change from day to day (who is a free agent, who has signed).
# For those, pass cache_tag, usually a date: the tag becomes part of the
# cache key, so each tag gets its own saved copy and old ones stay on disk
# as a record of what the source said that day.

kbo_user_agent <- "kbo-analytics/0.1 (personal research project; R httr2)"

cache_dir <- function(source) {
  dir <- here::here("data", "cache", source)
  dir.create(dir, showWarnings = FALSE, recursive = TRUE)
  dir
}

# GET `url` with `query`, at most one request per `min_interval` seconds
# per source, and return the parsed JSON (cached on disk).
# The cache file name for a request. Untagged requests keep the key they
# have always had, so files cached before tags existed are still found.
cache_key <- function(url, query = list(), headers = list(), cache_tag = NULL) {
  if (is.null(cache_tag)) {
    rlang::hash(list(url, query, headers))
  } else {
    rlang::hash(list(url, query, headers, as.character(cache_tag)))
  }
}

cached_json <- function(source, url, query = list(), headers = list(),
                        min_interval = 1, cache_tag = NULL) {
  key  <- cache_key(url, query, headers, cache_tag)
  path <- file.path(cache_dir(source), paste0(key, ".json"))

  if (!file.exists(path)) {
    req <- httr2::request(url) |>
      httr2::req_url_query(!!!query) |>
      httr2::req_user_agent(kbo_user_agent) |>
      httr2::req_throttle(rate = 1 / min_interval, realm = source) |>
      # Retry server errors and dropped connections (a laptop waking from
      # sleep), waiting longer each time.
      httr2::req_retry(max_tries = 4, retry_on_failure = TRUE) |>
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
