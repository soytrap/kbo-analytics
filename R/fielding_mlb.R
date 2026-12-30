# The MLB side of the fielding test: Lahman box scores, team ground and air outs
# from the MLB Stats API, and the FRV file downloaded by hand from Baseball Savant.

# Fielding lines from Lahman, with left, center and right field kept apart.
lahman_fielders <- function(seasons) {
  if (!requireNamespace("Lahman", quietly = TRUE)) cli::cli_abort("Install the Lahman package first.")
  main <- dplyr::filter(Lahman::Fielding, yearID %in% seasons, POS != "OF", POS != "P")
  of   <- dplyr::filter(Lahman::FieldingOFsplit, yearID %in% seasons)
  dplyr::bind_rows(main, of) |>
    dplyr::transmute(
      season = as.integer(yearID), team = as.character(teamID), player = playerID, pos = as.character(POS),
      inn_outs = InnOuts, po = PO, a = A, e = E, dp = DP, pb = PB, sb = SB, cs = CS
    ) |>
    dplyr::group_by(season, team, player, pos) |>
    dplyr::summarise(dplyr::across(dplyr::everything(), ~ sum(.x)), .groups = "drop") |>
    tibble::as_tibble()
}

# Ground outs and air outs by team (one request per season, team totals only).
mlb_team_outs <- function(season) {
  j <- mlb_get("teams/stats", list(season = season, sportIds = 1, group = "pitching", stats = "season"))
  purrr::map(purrr::pluck(j, "stats", 1, "splits", .default = list()), function(s) tibble::tibble(
    season = as.integer(season), ip_outs = ip_to_outs(s$stat$inningsPitched), so = json_num(s$stat$strikeOuts),
    go = json_num(s$stat$groundOuts), ao = json_num(s$stat$airOuts)
  )) |> purrr::list_rbind()
}

# Team totals. Lahman and MLB name teams differently, so they're joined on outs
# recorded and strikeouts, which no two teams share in a season.
lahman_teams <- function(seasons) {
  pitching <- Lahman::Pitching |>
    dplyr::filter(yearID %in% seasons) |>
    dplyr::group_by(season = as.integer(yearID), team = as.character(teamID)) |>
    dplyr::summarise(ip_outs = sum(IPouts), bf = sum(BFP), h = sum(H), hr = sum(HR), bb = sum(BB), hbp = sum(HBP),
                     so = sum(SO), .groups = "drop") |>
    tibble::as_tibble()
  outs <- purrr::list_rbind(purrr::map(seasons, mlb_team_outs))
  out <- dplyr::inner_join(pitching, outs, by = c("season", "ip_outs", "so"), relationship = "one-to-one")
  if (nrow(out) != nrow(pitching)) cli::cli_abort("{nrow(pitching) - nrow(out)} team-season{?s} didn't match MLB's totals.")
  out
}

# Names in one plain form: no accents, suffixes or punctuation, and initials run
# together, because Lahman writes "J. T." where others write "J.T."
plain_name <- function(x) {
  x <- stringi::stri_trans_general(x, "Latin-ASCII") |> tolower()
  x <- stringr::str_remove_all(x, "\\b(jr|sr|ii|iii|iv)\\b\\.?")
  x <- stringr::str_remove_all(x, "[^a-z ]") |> stringr::str_squish()
  stringr::str_replace_all(x, "(?<=\\b[a-z]) (?=[a-z]\\b)", "")
}
# "michael a taylor" -> "michael taylor"
drop_middle_initial <- function(x) stringr::str_replace(x, "^(\\S{2,}) [a-z] (\\S.*)$", "\\1 \\2")

frv_columns <- c("id", "name", "year", "position", "outs_total", paste0("outs_", 2:9), "total_runs", "range_runs", "arm_runs", "dp_runs",
                 "fielding_runs_prevented_on_rec1b", "framing_runs", "throwing_runs", "blocking_runs")

# Savant's FRV table, one row per player, season and position. The page to
# download is linked in docs/kbo-fielding-runs.md.
read_frv <- function(path = here::here("data", "savant", "frv-2018-2025.csv")) {
  if (!file.exists(path)) cli::cli_abort("No FRV file at {.path {path}}. docs/kbo-fielding-runs.md says how to download it.")
  d <- readr::read_csv(path, show_col_types = FALSE, na = c("", "NA", "null", "--"))
  gone <- setdiff(frv_columns, names(d))
  if (length(gone)) cli::cli_abort("The FRV file has no column{?s} {.field {gone}}. Was it grouped by season and position?")
  codes <- c(`2` = "C", `3` = "1B", `4` = "2B", `5` = "3B", `6` = "SS", `7` = "LF", `8` = "CF", `9` = "RF")
  # The innings must be innings at that row's position, or players would be
  # matched and weighted wrongly.
  if (!all(d$position %in% 2:9)) cli::cli_abort("The FRV file has positions that aren't numbers 2 to 9.")
  at_pos <- as.matrix(d[paste0("outs_", 2:9)])[cbind(seq_len(nrow(d)), as.integer(d$position) - 1L)]
  # Only rows big enough to be used (100+ innings) can stop the test.
  off <- which((is.na(at_pos) | is.na(d$outs_total) | at_pos != d$outs_total) & pmax(at_pos, d$outs_total, na.rm = TRUE) >= 300)
  if (length(off)) {
    first <- d[utils::head(off, 3), ]
    cli::cli_abort(c(
      "In {length(off)} row{?s} of the FRV file, outs_total isn't the outs at that position. Was it grouped by position?",
      "i" = "First: {paste0(first$name, ' ', first$year, ', position ', first$position, collapse = '; ')}."
    ))
  }
  if (anyDuplicated(d[c("id", "year", "position")])) cli::cli_abort("The FRV file repeats a player, season and position. Is it split by team?")
  # A run value that isn't readable as a number must not turn into a blank.
  for (col in grep("_runs$|_rec1b$", frv_columns, value = TRUE)) {
    v <- suppressWarnings(as.numeric(d[[col]]))
    if (any(is.na(v) & !is.na(d[[col]]))) cli::cli_abort("The FRV file's {.field {col}} column has values that aren't numbers.")
    d[[col]] <- v
  }
  last_first <- stringr::str_split_fixed(d$name, ",\\s*", 2)
  d |>
    dplyr::transmute(
      season = as.integer(year), pos = unname(codes[as.character(position)]),
      savant_name = name, name_key = plain_name(paste(last_first[, 2], last_first[, 1])),
      frv_outs = as.numeric(outs_total),
      frv_total = as.numeric(total_runs), frv_range = as.numeric(range_runs), frv_arm = as.numeric(arm_runs),
      frv_dp = as.numeric(dp_runs), frv_rec1b = as.numeric(fielding_runs_prevented_on_rec1b),
      frv_framing = as.numeric(framing_runs), frv_throw = as.numeric(throwing_runs), frv_block = as.numeric(blocking_runs)
    )
}

# Lahman has no MLB ID, so rows are matched on season, position and name, and
# the innings must agree: two players of one name are told apart by innings.
# Returns the box-score rows with FRV's columns, and how many didn't match.
match_frv <- function(est, frv, max_gap = 0.03, min_outs = 1500) {
  who <- dplyr::transmute(tibble::as_tibble(Lahman::People), player = playerID, name_key = plain_name(paste(nameFirst, nameLast)))
  gap <- function(a, b) abs(a - b) / pmax(a, b)
  d <- dplyr::left_join(est, who, by = "player") |> dplyr::mutate(row = dplyr::row_number())
  frv <- dplyr::mutate(frv, frv_row = dplyr::row_number())
  pick <- function(x, limit) {
    x |>
      dplyr::filter(gap(inn_outs, frv_outs) <= limit) |>
      dplyr::group_by(row) |> dplyr::slice_min(gap(inn_outs, frv_outs), n = 1, with_ties = FALSE) |>
      dplyr::group_by(frv_row) |> dplyr::slice_min(gap(inn_outs, frv_outs), n = 1, with_ties = FALSE) |>
      dplyr::ungroup()
  }
  by_name <- pick(dplyr::inner_join(d, frv, by = c("season", "pos", "name_key"), relationship = "many-to-many"), max_gap)
  # Then without middle initials ("Michael A. Taylor").
  short <- pick(dplyr::inner_join(
    dplyr::mutate(dplyr::filter(d, !row %in% by_name$row), short = drop_middle_initial(name_key)),
    dplyr::mutate(dplyr::rename(dplyr::filter(frv, !frv_row %in% by_name$frv_row), savant_key = name_key), short = drop_middle_initial(savant_key)),
    by = c("season", "pos", "short"), relationship = "many-to-many"), max_gap)
  by_name <- dplyr::bind_rows(by_name, dplyr::select(short, -short, -savant_key))
  # A nickname or spelling difference: same season, position and last name, and
  # nearly identical innings.
  last <- function(x) stringr::str_extract(x, "\\S+$")
  left_d <- dplyr::filter(d, !row %in% by_name$row); left_f <- dplyr::filter(frv, !frv_row %in% by_name$frv_row)
  by_last <- pick(dplyr::inner_join(
    dplyr::mutate(left_d, last = last(name_key)), dplyr::mutate(dplyr::rename(left_f, savant_key = name_key), last = last(savant_key)),
    by = c("season", "pos", "last"), relationship = "many-to-many"), 0.005)
  out <- dplyr::bind_rows(by_name, by_last)
  lost <- dplyr::filter(d, !row %in% out$row, inn_outs >= min_outs)
  list(matched = dplyr::select(out, -row, -frv_row, -dplyr::any_of(c("last", "savant_key"))),
       lost = lost, lost_share = nrow(lost) / sum(d$inn_outs >= min_outs))
}

# The largest share of regulars without a run value, over every part the test judges.
frv_blank_share <- function(matched, min_outs = 1500) {
  d <- dplyr::filter(matched, inn_outs >= min_outs)
  share <- function(positions, col) mean(is.na(d[[col]][d$pos %in% positions]))
  c(range = share(c(infield, outfield), "frv_range"), double_plays = share(c("2B", "3B", "SS"), "frv_dp"),
    throwing = share("C", "frv_throw"), blocking = share("C", "frv_block"))
}

# Everything the box scores say, one row per player, season and position.
fielding_box_estimates <- function(fielders, teams, slope_seasons) {
  slope <- fit_ground_ball_slopes(fielders, teams, slope_seasons)
  range <- range_estimates(fielders, teams, slope) |> range_runs() |> dplyr::select(-plays) |> sum_teams()
  dp    <- dp_estimates(fielders, teams) |> sum_teams() |> dplyr::select(season, player, pos, est_dp_runs)
  catch <- catcher_estimates(fielders) |> sum_teams()
  dplyr::bind_rows(range, catch) |>
    dplyr::left_join(dp, by = c("season", "player", "pos")) |>
    dplyr::left_join(rival_estimates(fielders), by = c("season", "player", "pos"))
}

# Runs above the average fielder at the position that season. Savant measures
# range against all infielders or all outfielders together, so an average center
# fielder gets about +5 a season there, while the box-score estimates say 0.
above_position <- function(runs, outs, pos, season) {
  d <- tibble::tibble(runs, outs, pos, season) |>
    dplyr::mutate(per_out = sum(runs, na.rm = TRUE) / sum(outs[!is.na(runs)]), .by = c("pos", "season"))
  d$runs - d$outs * d$per_out
}

# The pre-set test (docs/kbo-fielding-runs.md): `choose` seasons pick the range
# method for each position, `test` seasons judge it once. Every part has to reach
# pass_r and beat both rivals.
#   d: match_frv()$matched
fielding_test <- function(d, choose = 2018:2021, test = 2022:2025, min_outs = 1500, part_outs = 300, pass_r = 0.40,
                          reps = 2000) {
  r <- function(x, y) if (sum(!is.na(x) & !is.na(y)) < 10) NA_real_ else stats::cor(x, y, use = "complete.obs")
  # Interval for r, redrawing players rather than seasons: one player's seasons
  # aren't independent evidence.
  boot <- function(x, y, player) {
    rows <- split(seq_along(x), player)
    set.seed(2026)
    draws <- replicate(reps, { i <- unlist(rows[sample.int(length(rows), replace = TRUE)], use.names = FALSE); r(x[i], y[i]) })
    stats::quantile(draws, c(0.05, 0.95), na.rm = TRUE, names = FALSE)
  }
  # For the sizes below only (scale, miss, miss_zero). This was changed after the
  # first run on real FRV; r, both rivals and the pass use FRV as Savant gives it.
  centered <- function(x, real) x[[paste0(real, "_c")]]
  for (real in c("frv_range", "frv_dp", "frv_throw", "frv_block")) {
    d[[paste0(real, "_c")]] <- above_position(d[[real]], d$inn_outs, d$pos, d$season)
  }
  at <- function(p, seasons, real) dplyr::filter(d, pos == p, season %in% seasons, !is.na(.data[[real]]))
  judge <- function(p, part, est, real) {
    known <- function(x) dplyr::filter(x, !is.na(.data[[est]]))
    tr <- known(dplyr::filter(at(p, choose, real), inn_outs >= min_outs))
    all_te <- known(at(p, test, real))
    te <- dplyr::filter(all_te, inn_outs >= min_outs)
    few <- dplyr::filter(all_te, inn_outs < min_outs, inn_outs >= part_outs)
    x <- te[[est]]; y <- te[[real]]
    ci <- boot(x, y, te$player)
    # Runs of FRV per estimated run on the choosing seasons, through zero: the
    # factor that puts the estimate on FRV's scale (and shrinks a noisy one).
    # miss is its typical error on the test seasons; miss_zero is the error of
    # calling every fielder average for the position.
    scale <- sum(tr[[est]] * centered(tr, real)) / sum(tr[[est]]^2)
    y_c <- centered(te, real)
    best <- function(cols) max(vapply(cols, function(v) r(te[[v]], y), numeric(1)))
    fp <- best(c("fielding_pct", "errors_avoided")); rf <- best(c("range_factor", "rf_above"))
    here <- r(x, y)
    tibble::tibble(
      pos = p, part = part, method = est, n = nrow(te), players = dplyr::n_distinct(te$player),
      r_choose = r(tr[[est]], tr[[real]]), r = here, lo = ci[1], hi = ci[2], r_fielding_pct = fp, r_range_factor = rf,
      pass = isTRUE(here >= pass_r && here > max(fp, rf)),
      scale = scale, miss = sqrt(mean((y_c - scale * x)^2)), miss_zero = sqrt(mean(y_c^2)),
      n_part_time = nrow(few), r_part_time = r(few[[est]], few[[real]])      # shown, not judged
    )
  }
  range <- purrr::map(c(infield, outfield), function(p) {
    tr <- dplyr::filter(at(p, choose, "frv_range"), inn_outs >= min_outs)
    tried <- vapply(names(range_methods), function(m) r(tr[[m]], tr$frv_range), numeric(1))
    out <- judge(p, "range", names(which.max(tried)), "frv_range")
    out$tried <- list(tried)
    out
  }) |> purrr::list_rbind()
  other <- dplyr::bind_rows(
    judge("2B", "double plays", "est_dp_runs", "frv_dp"),
    judge("3B", "double plays", "est_dp_runs", "frv_dp"),
    judge("SS", "double plays", "est_dp_runs", "frv_dp"),
    judge("C", "throwing", "est_throw_runs", "frv_throw"),
    judge("C", "blocking", "est_block_runs", "frv_block")
  )
  list(range = range, other = other)
}
