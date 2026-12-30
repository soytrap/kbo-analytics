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
                     dplyr::across(dplyr::any_of("traded"), as.logical))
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
#   teams: season, team_code, ip, pb, sb, cs
check_kbo_catchers <- function(d, teams) {
  got <- dplyr::filter(d, pos == "C") |>
    dplyr::summarise(dplyr::across(c(inn_outs, pb, sb, cs), ~ sum(.x)), .by = c("season", "team_code"))
  want <- dplyr::filter(teams, season %in% d$season) |>
    dplyr::transmute(season, team_code, inn_outs = parse_ip_outs(ip), pb, sb, cs)
  full <- tidyr::expand_grid(season = unique(d$season), team_code = kbo_teams$code)
  if (nrow(want) != nrow(full) || nrow(dplyr::anti_join(full, want, by = c("season", "team_code")))) {
    cli::cli_abort("The team totals must have each of the ten teams once.")
  }
  if (anyNA(want)) cli::cli_abort("The team totals aren't filled in.")
  both <- dplyr::left_join(want, got, by = c("season", "team_code"), suffix = c("_want", "_got"))
  if (anyNA(both)) cli::cli_abort("No catchers for {.val {both$team_code[is.na(both$inn_outs_got)]}}.")
  over <- both$cs_got > both$cs_want
  if (any(over)) cli::cli_abort("The catchers of {.val {both$team_code[over]}} have more caught stealing than the team.")
  cols <- c("inn_outs", "pb", "sb")
  gap <- as.matrix(both[paste0(cols, "_got")]) - as.matrix(both[paste0(cols, "_want")])
  colnames(gap) <- c("outs", "passed balls", "steals")
  off <- colSums(rowsum(gap, both$season) != 0) > 0
  if (any(off)) {
    where <- both$team_code[rowSums(gap[, off, drop = FALSE] != 0) > 0]
    cli::cli_abort("The catchers don't add up to the league's {.val {colnames(gap)[off]}}. Look at {.val {where}}: is a catcher missing?")
  }
  # Right for the league but not for a team. A catcher who changed teams takes
  # innings along; if the innings are right, two numbers were swapped.
  wrong <- rowSums(gap != 0) > 0
  swapped <- wrong & gap[, "outs"] == 0
  if (any(swapped)) cli::cli_abort("The league adds up, but {.val {both$team_code[swapped]}} don't, and their innings do. Were two rows' numbers swapped?")
  if (any(wrong)) {
    cli::cli_warn(c("The league adds up, but these teams don't. The KBO may list a traded catcher under one team.",
                    stats::setNames(sprintf("%s: %+d outs, %+d passed balls, %+d steals", both$team_code[wrong],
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

# One row per catcher with 100+ innings: throwing and blocking runs above an
# average catcher that season, with 80% ranges.
kbo_catcher_runs <- function(d) {
  # catcher_estimates() averages over everyone given to it, so the small
  # samples are dropped only afterwards.
  catcher_estimates(join_traded(d)) |>
    dplyr::filter(inn_outs >= min(catcher_rules$min_outs)) |>
    dplyr::mutate(role = dplyr::if_else(inn_outs >= catcher_rules$min_outs[1], "regular", "part-time")) |>
    dplyr::left_join(catcher_rules, by = "role") |>
    dplyr::mutate(
      throw_runs = est_throw_runs * throw_scale, half = z80 * throw_miss(sb + cs), throw_lo = throw_runs - half, throw_hi = throw_runs + half,
      block_runs = est_block_runs * block_scale, block_lo = block_runs - z80 * block_miss, block_hi = block_runs + z80 * block_miss,
      verdict = dplyr::case_when(throw_lo > 0 ~ "above average", throw_hi < 0 ~ "below average", .default = "can't tell")
    ) |>
    dplyr::mutate(rank = dplyr::if_else(role == "regular", dplyr::min_rank(dplyr::desc(throw_runs)), NA), .by = c("season", "role")) |>
    dplyr::arrange(season, dplyr::desc(role), dplyr::desc(throw_runs)) |>
    dplyr::select(season, rank, player, team, role, inn_outs, sb, cs, pb, throw_runs, throw_lo, throw_hi, verdict,
                  block_runs, block_lo, block_hi)
}
