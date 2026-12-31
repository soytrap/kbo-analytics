# KBO catchers: throwing and blocking runs from the KBO's own fielding page, by
# the rules set beforehand in docs/kbo-fielding-runs.md. The numbers are copied
# by hand (data-raw/fielding/); nothing here opens the KBO's site.

kbo_positions <- c("투수" = "P", "포수" = "C", "1루수" = "1B", "2루수" = "2B", "3루수" = "3B", "유격수" = "SS",
                   "좌익수" = "LF", "중견수" = "CF", "우익수" = "RF")

# From the MLB test. The scales put the box-score estimates on Statcast's scale
# (2018-2021); the misses are the typical errors left on 2022-2025, in runs.
# test-fielding-kbo.R recalculates them from the test's saved results.
catcher_rules <- tibble::tribble(
  ~role,       ~min_outs, ~throw_scale, ~block_scale, ~block_miss,
  "regular",        1500,       0.6716,       1.6935,      1.7287,
  "part-time",       300,       0.6435,           NA,          NA     # blocking: regulars only
)
# The throwing miss grows with the square root of the runners who tried.
throw_miss <- function(attempts) 0.1791 * sqrt(attempts)
z80 <- stats::qnorm(0.9)     # an 80% range is the estimate +/- z80 x miss

# Turns the fielding table, copied from the browser as text, into rows. Copied
# cells can arrive split by tabs, spaces or line breaks, so the text is read as
# one stream. Anything left over that looks like part of a row stops it, so none
# is lost silently.
parse_kbo_fielding <- function(text, season) {
  text <- stringi::stri_trans_nfkc(paste(text, collapse = " ")) |>
    stringr::str_remove_all("\\p{Cf}") |> stringr::str_squish()
  position <- paste0("(", paste(names(kbo_positions), collapse = "|"), ")")
  team <- paste0("(", paste(kbo_teams$team_ko, collapse = "|"), ")")
  n <- "(\\d+) "; pct <- "(\\d*\\.\\d+|\\d+|-)"
  row <- paste0("(?<![\\d./])\\d+ ([^\\s\\d]+(?: [^\\s\\d]+)*) ", team, " ", position, " ",
                n, n, "(\\d+ [12]/3|[12]/3|\\d+) ", strrep(n, 5), pct, " ", strrep(n, 3), pct, "(?= |$)")
  m <- stringr::str_match_all(text, row)[[1]]
  # A position before a number, or a team before two, is a piece of a row.
  piece <- paste0("[^|]{0,30}(", position, "\\S* [\\d.]+ |", team, "\\S* [\\d.]+ [\\d.]+ )[^|]{0,40}")
  left <- stringr::str_extract_all(stringr::str_replace_all(text, row, "|"), piece)[[1]]
  if (length(left)) cli::cli_abort("{length(left)} row{?s} can't be read, starting with {.val {left[1]}}.")
  if (!nrow(m)) cli::cli_abort("No fielding rows found in the text.")
  num <- function(i) suppressWarnings(as.numeric(m[, i]))
  tibble::tibble(
    season = as.integer(season), team_code = kbo_teams$code[match(m[, 3], kbo_teams$team_ko)], player = m[, 2],
    pos = unname(kbo_positions[m[, 4]]), g = num(5), gs = num(6), ip = m[, 7], e = num(8), pko = num(9), po = num(10),
    a = num(11), dp = num(12), fpct = num(13), pb = num(14), sb = num(15), cs = num(16), cs_pct = num(17)
  )
}

read_kbo_fielding <- function(path) {
  text <- c("team_code", "player", "pos", "ip")
  d <- readr::read_csv(path, col_types = readr::cols(.default = "c"), progress = FALSE)
  gone <- setdiff(c("season", text, "g", "gs", "e", "po", "a", "fpct", "pb", "sb", "cs", "cs_pct"), names(d))
  if (length(gone)) cli::cli_abort("{basename(path)}: missing column{?s} {.field {gone}}.")
  # A number that can't be read becomes a blank, which validate refuses.
  d <- dplyr::mutate(d, dplyr::across(-dplyr::any_of(c(text, "traded")), ~ suppressWarnings(as.numeric(.x))),
                     dplyr::across(dplyr::any_of("traded"), as.logical),
                     # The same name can be stored in two ways; keep one.
                     player = stringi::stri_trans_nfc(stringr::str_squish(player)))
  validate_kbo_fielding(d, basename(path))
}

# Each row against itself: typing errors show up as percentages that don't
# follow from the row's own numbers.
validate_kbo_fielding <- function(d, source = "fielding") {
  bad <- function(rows, why) if (nrow(rows)) cli::cli_abort("{source}: {why}: {.val {paste(rows$team_code, rows$player, rows$pos)}}.")
  d$inn_outs <- parse_ip_outs(d$ip)
  need <- c("season", "team_code", "player", "pos", "inn_outs", "e", "po", "a", "pb", "sb", "cs")
  bad(d[!stats::complete.cases(d[need]), ], "a number is missing or can't be read")
  bad(dplyr::filter(d, !team_code %in% kbo_teams$code), "unknown team code")
  bad(dplyr::filter(d, !pos %in% kbo_positions), "unknown position")
  bad(d[duplicated(d), ], "the same line is in twice")
  # Two players can share a name, so a repeated name is reported, not refused.
  twin <- d[duplicated(d[c("season", "team_code", "player", "pos")]), ]
  if (nrow(twin)) cli::cli_warn("{source}: listed twice with different numbers: {.val {paste(twin$team_code, twin$player, twin$pos)}}. Two players of one name?")
  bad(dplyr::filter(d, gs > g | g > 144 | gs > inn_outs), "the games don't add up (G, GS, IP)")
  # With no chances at all, the page can only show a blank, 0 or 1.
  off <- function(top, bottom, shown) {
    dplyr::if_else(bottom > 0, is.na(shown) | abs(top / bottom - shown) > 0.00051, !is.na(shown) & !shown %in% 0:1)
  }
  bad(dplyr::filter(d, off(po + a, po + a + e, fpct)), "the fielding percentage doesn't match PO, A and E")
  bad(dplyr::filter(d, pos == "C", off(cs, sb + cs, dplyr::if_else(cs_pct > 1, cs_pct / 100, cs_pct))),
      "the caught-stealing percentage doesn't match SB and CS")
  d
}

# The catchers against the ten teams' totals, which shows up missing players.
# Caught stealing can only be compared one way: the KBO's team count includes
# runners that no catcher is credited with (most likely the pitcher's throws).
#   teams: season, team_code, pb, sb, cs, and ip (team pitching) or po (team
#   fielding: every out is one putout, so a team's putouts are its outs)
team_outs <- function(teams) {
  ip <- if ("ip" %in% names(teams)) parse_ip_outs(teams$ip) else NA_real_
  po <- if ("po" %in% names(teams)) as.numeric(teams$po) else NA_real_
  if (any(ip != po, na.rm = TRUE)) cli::cli_abort("The teams' putouts don't match their innings.")
  dplyr::coalesce(as.numeric(ip), po) |> rep_len(nrow(teams))
}

# A team's caught stealing can't be checked against its catchers, only against
# the percentage on the same line. `cs_pct` is required where the innings came
# from the team fielding page too.
check_team_rows <- function(teams) {
  if (!"cs_pct" %in% names(teams)) teams$cs_pct <- NA_real_
  past <- if ("ip" %in% names(teams)) is.na(teams$ip) else rep(TRUE, nrow(teams))
  at <- function(rows) paste(teams$season[rows], teams$team_code[rows])
  blank <- past & is.na(teams$cs_pct)
  if (any(blank)) cli::cli_abort("The caught-stealing percentage ({.field cs_pct}) isn't filled in for {.val {at(blank)}}.")
  off <- !is.na(teams$cs_pct) & abs(100 * teams$cs / (teams$sb + teams$cs) - teams$cs_pct) > 0.051
  if (any(off, na.rm = TRUE)) cli::cli_abort("The team's caught-stealing percentage doesn't match its SB and CS: {.val {at(which(off))}}.")
  invisible(teams)
}

# The same table typed a second time from the source. Two catchers' numbers
# swapped within a team pass every sum, and only this shows it.
check_second_entry <- function(first, again, source = "The table") {
  key <- function(d) {
    d <- dplyr::mutate(d, dplyr::across(dplyr::everything(), ~ dplyr::coalesce(as.character(.x), "")))
    sort(do.call(paste, c(d[sort(names(d))], sep = " ")))
  }
  if (!setequal(names(first), names(again))) cli::cli_abort("{source}: the two entries have different columns.")
  a <- key(first); b <- key(again)
  if (!identical(a, b)) {
    cli::cli_abort(c("{source}: the two entries differ. Look at the source again.", stats::setNames(paste("first:", setdiff(a, b)), rep("*", length(setdiff(a, b)))),
                     stats::setNames(paste("second:", setdiff(b, a)), rep("*", length(setdiff(b, a))))))
  }
  invisible(first)
}

check_kbo_catchers <- function(d, teams) {
  got <- dplyr::filter(d, pos == "C") |>
    dplyr::summarise(dplyr::across(c(inn_outs, pb, sb, cs), ~ sum(.x)), .by = c("season", "team_code"))
  want <- dplyr::mutate(teams, inn_outs = team_outs(teams)) |>
    dplyr::filter(season %in% d$season) |>
    dplyr::select(season, team_code, inn_outs, pb, sb, cs)
  full <- tidyr::expand_grid(season = unique(d$season), team_code = kbo_teams$code)
  if (nrow(want) != nrow(full) || nrow(dplyr::anti_join(full, want, by = c("season", "team_code")))) {
    cli::cli_abort("The team totals must have each of the ten teams once.")
  }
  if (anyNA(want)) cli::cli_abort("The team totals aren't filled in.")
  both <- dplyr::left_join(want, got, by = c("season", "team_code"), suffix = c("_want", "_got"))
  if (anyNA(both)) cli::cli_abort("No catchers for {.val {both$team_code[is.na(both$inn_outs_got)]}}.")
  both$label <- paste(both$season, both$team_code)
  over <- both$cs_got > both$cs_want
  if (any(over)) cli::cli_abort("The catchers of {.val {both$label[over]}} have more caught stealing than the team.")
  cols <- c("inn_outs", "pb", "sb")
  gap <- as.matrix(both[paste0(cols, "_got")]) - as.matrix(both[paste0(cols, "_want")])
  colnames(gap) <- c("outs", "passed balls", "steals")
  off <- colSums(rowsum(gap, both$season) != 0) > 0
  if (any(off)) {
    where <- both$label[rowSums(gap[, off, drop = FALSE] != 0) > 0]
    cli::cli_abort("The catchers don't add up to the league's {.val {colnames(gap)[off]}}. Look at {.val {where}}: is a catcher missing?")
  }
  # Right for the league but not for a team. A catcher who changed teams takes
  # innings along; if the innings are right, two numbers were swapped.
  wrong <- rowSums(gap != 0) > 0
  swapped <- wrong & gap[, "outs"] == 0
  if (any(swapped)) cli::cli_abort("The league adds up, but {.val {both$label[swapped]}} don't, and their innings do. Were two rows' numbers swapped?")
  if (any(wrong)) {
    cli::cli_warn(c("The league adds up, but these teams don't. The KBO may list a traded catcher under one team.",
                    stats::setNames(sprintf("%s: %+d outs, %+d passed balls, %+d steals", both$label[wrong],
                                            gap[wrong, 1], gap[wrong, 2], gap[wrong, 3]), rep("*", sum(wrong)))))
  }
  invisible(d)
}

# The second version in the rules: MLB's count, where a runner the pitcher
# catches also goes to the catcher. Each team's missing runners are shared among
# its catchers by innings.
share_pitcher_cs <- function(d, teams) {
  dplyr::filter(d, pos == "C") |>
    dplyr::left_join(dplyr::select(teams, season, team_code, team_cs = cs), by = c("season", "team_code")) |>
    dplyr::mutate(cs = cs + (team_cs - sum(cs)) * inn_outs / sum(inn_outs), .by = c("season", "team_code")) |>
    dplyr::select(-team_cs)
}

# One line per catcher: a catcher who changed teams is added together, as in the
# MLB test. The page has no player number, so when one name is on two teams the
# file must say whether it's one player: `traded` TRUE, or FALSE for two players.
join_traded <- function(d) {
  if (!"traded" %in% names(d)) d$traded <- NA
  d <- dplyr::filter(d, pos == "C") |>
    dplyr::mutate(two = dplyr::n_distinct(team_code) > 1, .by = c("season", "player"))
  ask <- unique(d$player[d$two & is.na(d$traded)])
  if (length(ask)) cli::cli_abort("{.val {ask}} is on two teams. Add a {.field traded} column: TRUE on both lines if it's one player, FALSE if not.")
  d |>
    dplyr::mutate(who = dplyr::if_else(two & traded, player, paste(player, team_code, dplyr::row_number()))) |>
    dplyr::summarise(player = player[1], team = paste(unique(team_code), collapse = "/"), pos = "C",
                     dplyr::across(c(inn_outs, pb, sb, cs), ~ sum(.x)), .by = c("season", "who")) |>
    dplyr::select(-who)
}

# Every catcher's season, however short: runs above that season's average catcher.
catcher_seasons <- function(d) {
  catcher_estimates(join_traded(d)) |>
    dplyr::mutate(role = dplyr::if_else(inn_outs >= catcher_rules$min_outs[1], "regular", "part-time")) |>
    dplyr::left_join(catcher_rules, by = "role") |>
    dplyr::mutate(throw_runs = est_throw_runs * throw_scale)
}

# One row per catcher with 100+ innings: throwing and blocking runs above an
# average catcher that season, with 80% ranges.
kbo_catcher_runs <- function(d) {
  # The averages are over everyone, so the small samples are dropped only here.
  catcher_seasons(d) |>
    dplyr::filter(inn_outs >= min(catcher_rules$min_outs)) |>
    dplyr::mutate(
      half = z80 * throw_miss(sb + cs), throw_lo = throw_runs - half, throw_hi = throw_runs + half,
      block_runs = est_block_runs * block_scale, block_lo = block_runs - z80 * block_miss, block_hi = block_runs + z80 * block_miss,
      verdict = dplyr::case_when(throw_lo > 0 ~ "above average", throw_hi < 0 ~ "below average", .default = "can't tell")
    ) |>
    dplyr::mutate(rank = dplyr::if_else(role == "regular", dplyr::min_rank(dplyr::desc(throw_runs)), NA), .by = c("season", "role")) |>
    dplyr::arrange(season, dplyr::desc(role), dplyr::desc(throw_runs)) |>
    dplyr::select(season, rank, player, team, role, inn_outs, sb, cs, pb, throw_runs, throw_lo, throw_hi, verdict,
                  block_runs, block_lo, block_hi)
}

# --- Several seasons together (rules in docs/kbo-fielding-runs.md) ---

# How much of one season's miss comes back in the same catcher's next ones. From
# MLB's three-season totals of 2022-2025; test-fielding-kbo.R recalculates it.
season_link <- 0.36
total_miss <- function(attempts) {
  shared <- sum(sqrt(attempts))^2 - sum(attempts)      # every pair of seasons, both ways round
  throw_miss(1) * sqrt(sum(attempts) + season_link * shared)
}
# 1,000 innings, two seasons of 100 or more, and for a verdict 500 innings
# outside the season whose results were already known.
total_rules <- list(min_outs = 3000, min_seasons = 2, min_before = 1500)

# Who is who across seasons. The page has no player number, so a name that shows
# up with another team in another season has to be settled by hand:
#   movers: player, same (TRUE one catcher, FALSE two of the same name)
name_catchers <- function(d, movers = NULL) {
  if (is.null(movers)) movers <- tibble::tibble(player = character(), same = logical())
  if (!is.logical(movers$same)) cli::cli_abort("The list of movers: {.field same} must be TRUE or FALSE.")
  known <- dplyr::filter(movers, !is.na(same)) |> dplyr::mutate(player = stringi::stri_trans_nfc(player))
  if (anyDuplicated(known$player)) cli::cli_abort("The list of movers has {.val {unique(known$player[duplicated(known$player)])}} twice.")
  clubs <- dplyr::summarise(d, n = dplyr::n_distinct(team), traded = any(grepl("/", team)), .by = "player")
  ask <- setdiff(clubs$player[clubs$n > 1], known$player)
  if (length(ask)) cli::cli_abort("{.val {ask}} changed teams between seasons. Add a line to the list of movers: TRUE if it's one catcher, FALSE if not.")
  two <- known$player[!known$same]
  # Two catchers of one name can be kept apart by team only while neither moves.
  tangled <- clubs$player[clubs$player %in% two & (clubs$n > 2 | clubs$traded)]
  if (length(tangled)) cli::cli_abort("{.val {tangled}}: two catchers of one name, and one of them changed teams. Give them different names in the files.")
  d <- dplyr::mutate(d, who = dplyr::if_else(player %in% two, paste(player, team), player))
  twice <- d$who[duplicated(d[c("season", "who")])]
  if (length(twice)) cli::cli_abort("{.val {unique(twice)}} has two lines in one season. Two players of one name?")
  d
}

# Names with 100 or more innings in one season and no line in another: real
# absences, or a name typed differently. To be read before any result.
names_missing <- function(d) {
  seasons <- sort(unique(d$season))
  dplyr::filter(d, pos == "C") |>
    dplyr::mutate(inn_outs = sum(inn_outs), .by = c("season", "player")) |>
    dplyr::summarise(team = paste(unique(team_code), collapse = "/"), most = max(inn_outs), there = list(unique(season)), .by = "player") |>
    dplyr::filter(most >= min(catcher_rules$min_outs), lengths(there) < length(seasons)) |>
    dplyr::mutate(missing = vapply(there, function(x) paste(setdiff(seasons, x), collapse = ", "), ""), innings = round(most / 3)) |>
    dplyr::arrange(player) |>
    dplyr::select(player, team, innings, missing)
}

# Throwing runs added up over the seasons in `d`, each against its own season's
# average, short seasons included. One row per catcher.
add_seasons <- function(d) {
  dplyr::arrange(d, season) |>
    dplyr::summarise(
      player = player[1], team = dplyr::last(team), seasons = sum(inn_outs >= catcher_rules$min_outs[2]), half = z80 * total_miss(sb + cs),
      dplyr::across(c(inn_outs, sb, cs, throw_runs), ~ sum(.x)), .by = "who"
    ) |>
    dplyr::mutate(throw_lo = throw_runs - half, throw_hi = throw_runs + half)
}

# The seasons other than `known`, as columns to put beside a result.
seasons_before <- function(all, known) {
  add_seasons(dplyr::filter(all, season != known)) |>
    dplyr::select(who, before_outs = inn_outs, before_runs = throw_runs, before_lo = throw_lo, before_hi = throw_hi)
}

# The totals. `known` is the season whose results were seen before the rules were
# written; a catcher with little else gets no verdict.
kbo_catcher_totals <- function(d, movers = NULL, known = max(d$season)) {
  all <- name_catchers(catcher_seasons(d), movers)
  add_seasons(all) |>
    dplyr::filter(inn_outs >= total_rules$min_outs, seasons >= total_rules$min_seasons) |>
    dplyr::left_join(seasons_before(all, known), by = "who") |>
    dplyr::mutate(verdict = dplyr::case_when(
      dplyr::coalesce(before_outs, 0) < total_rules$min_before ~ paste("mostly", known),
      throw_lo > 0 ~ "above average", throw_hi < 0 ~ "below average", .default = "can't tell"
    )) |>
    dplyr::arrange(dplyr::desc(throw_runs)) |>
    dplyr::select(player, team, seasons, inn_outs, sb, cs, throw_runs, throw_lo, throw_hi, verdict, dplyr::starts_with("before"))
}

# Regulars of two seasons in a row, in runs per runner who tried.
repeat_pairs <- function(d, movers = NULL) {
  r <- name_catchers(catcher_seasons(d), movers) |>
    dplyr::filter(role == "regular", sb + cs > 0) |>
    dplyr::transmute(who, player, season, per_try = throw_runs / (sb + cs))
  dplyr::inner_join(r, dplyr::transmute(r, who, season = season - 1, next_per_try = per_try), by = c("who", "season"))
}

# The clear verdicts of one season, beside the same catchers' other seasons.
# `clear` fixes whose verdicts they are, so a second count compares the same ones.
clear_verdicts <- function(d, year) {
  dplyr::filter(kbo_catcher_runs(dplyr::filter(d, season == year)), verdict != "can't tell") |>
    dplyr::select(player, team, role, verdict)
}
verdicts_before <- function(d, year, movers = NULL, clear = clear_verdicts(d, year)) {
  all <- name_catchers(catcher_seasons(d), movers)
  dplyr::filter(all, season == year) |>
    dplyr::select(who, player, team, throw_runs) |>
    dplyr::inner_join(clear, by = c("player", "team")) |>
    dplyr::left_join(seasons_before(all, year), by = "who") |>
    dplyr::mutate(compared = dplyr::case_when(
      dplyr::coalesce(before_outs, 0) < total_rules$min_before ~ "too little to compare",
      sign(before_runs) == sign(throw_runs) ~ "same side", .default = "other side"
    )) |>
    dplyr::arrange(dplyr::desc(role), dplyr::desc(throw_runs)) |>
    dplyr::select(player, team, role, throw_runs, verdict, compared, dplyr::starts_with("before_"))
}
