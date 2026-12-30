# Estimated fielding runs from box scores: how many runs a fielder saved,
# worked out only from numbers the KBO also publishes. The rules, and the test
# against Statcast's Fielding Run Value (FRV) in MLB, are in
# docs/kbo-fielding-runs.md.
#
# One row per player, team, season and position goes in:
#   season, team, player, pos, inn_outs (outs the player was on the field for),
#   po, a, e, dp, pb, sb, cs
# and one row per team and season:
#   season, team, ip_outs, bf, h, hr, bb, hbp, so, go, ao

infield  <- c("1B", "2B", "3B", "SS")
outfield <- c("LF", "CF", "RF")

# Statcast's run values.
run_values <- c(out_infield = 0.75, out_outfield = 0.9, dp = 0.4, steal = 0.65, block = 0.25)

# The plays that show range: ground balls turned into assists in the infield,
# caught balls in the outfield. A second baseman's double plays are taken out,
# because many are relays that say more about the runner on first.
range_plays <- function(pos, po, a, dp) {
  dplyr::case_when(pos == "2B" ~ a - dp, pos %in% infield ~ a, pos %in% outfield ~ po)
}

# Rough share of a team's hits in play that go through each position. It only
# sets the scale of the "hits" estimates (every player at a position is
# multiplied by the same number), and that scale is corrected afterwards.
hit_share <- c(`1B` = 0.06, `2B` = 0.08, `3B` = 0.08, SS = 0.09, LF = 0.23, CF = 0.24, RF = 0.21)

# Balls in play and hits in play behind each team, and its ground-ball lean:
# the share of its batted-ball outs that were ground outs.
team_chances <- function(teams) {
  dplyr::mutate(teams,
    bip = bf - so - bb - hbp - hr,
    hip = h - hr,
    go_share = go / (go + ao),
    # Runners likely to be on first, times how often a ground ball follows.
    dp_opp = (h - hr + bb + hbp) * go / bf
  )
}

# Range by four methods, in plays above (+) or below (-) an average fielder at
# the same position and season.
#   gb_slope: from fit_ground_ball_slopes(); needed by the regression method
range_estimates <- function(fielders, teams, gb_slope) {
  teams <- team_chances(teams)
  lg <- teams |>
    dplyr::group_by(season) |>
    dplyr::summarise(lg_bip = sum(bip), lg_hip = sum(hip), lg_go_share = sum(go) / sum(go + ao), .groups = "drop")
  d <- fielders |>
    dplyr::filter(pos %in% c(infield, outfield), inn_outs > 0) |>
    dplyr::mutate(plays = range_plays(pos, po, a, dp)) |>
    dplyr::inner_join(dplyr::select(teams, season, team, ip_outs, bip, hip, go_share), by = c("season", "team")) |>
    dplyr::inner_join(lg, by = "season") |>
    dplyr::group_by(season, pos) |>
    dplyr::mutate(lg_plays = sum(plays)) |>
    dplyr::ungroup()
  d |>
    dplyr::mutate(
      share_of_hits = unname(hit_share[pos]), slope = unname(gb_slope[pos]),
      share = inn_outs / ip_outs,                     # of the team's innings
      my_bip = bip * share, my_hip = hip * share,
      # How far the team leans toward this position's kind of ball (1 = average).
      lean = dplyr::if_else(pos %in% infield, go_share / lg_go_share, (1 - go_share) / (1 - lg_go_share)),
      # The fielder's plays minus r x (those plays + the share of the hits), where r is how
      # often an average fielder makes the play.
      r = lg_plays / (lg_plays + share_of_hits * lg_hip),
      est_bip   = plays - lg_plays / lg_bip * my_bip,
      est_hits  = plays - r * (plays + share_of_hits * my_hip),
      est_hits_gb = plays - r * (plays + share_of_hits * my_hip * (1 + 0.5 * (lean - 1))),
      est_reg   = plays - lg_plays / lg_bip * my_bip * (1 + slope * (lean - 1))
    ) |>
    dplyr::select(season, team, player, pos, inn_outs, plays, est_bip, est_hits, est_hits_gb, est_reg)
}

range_methods <- c(est_bip = "balls in play", est_hits = "hits shared",
                   est_hits_gb = "hits shared, adjusted", est_reg = "regression")

# How strongly a team's plays at each position follow its ground-ball lean:
# plays per ball in play against lean, both relative to the league that season.
fit_ground_ball_slopes <- function(fielders, teams, seasons) {
  teams <- dplyr::filter(team_chances(teams), season %in% seasons)
  tp <- fielders |>
    dplyr::filter(season %in% seasons, pos %in% c(infield, outfield)) |>
    dplyr::group_by(season, team, pos) |>
    dplyr::summarise(plays = sum(range_plays(pos, po, a, dp)), .groups = "drop") |>
    dplyr::inner_join(teams, by = c("season", "team")) |>
    dplyr::group_by(season, pos) |>
    dplyr::mutate(
      lg_go = sum(go) / sum(go + ao),
      y = (plays / bip) / (sum(plays) / sum(bip)) - 1,
      x = dplyr::if_else(pos %in% infield, go_share / lg_go, (1 - go_share) / (1 - lg_go)) - 1
    ) |>
    dplyr::group_by(pos) |>
    dplyr::summarise(slope = sum(bip * x * y) / sum(bip * x^2), .groups = "drop")
  stats::setNames(tp$slope, tp$pos)
}

# Double plays started or turned, against the chances an average fielder at the
# position would have converted behind the same team, in runs.
dp_estimates <- function(fielders, teams) {
  teams <- team_chances(teams)
  fielders |>
    dplyr::filter(pos %in% c("2B", "3B", "SS"), inn_outs > 0) |>
    dplyr::inner_join(dplyr::select(teams, season, team, ip_outs, dp_opp), by = c("season", "team")) |>
    dplyr::mutate(opp = dp_opp * inn_outs / ip_outs) |>
    dplyr::group_by(season, pos) |>
    dplyr::mutate(est_dp_runs = run_values[["dp"]] * (dp - sum(dp) / sum(opp) * opp)) |>
    dplyr::ungroup() |>
    dplyr::select(season, team, player, pos, inn_outs, est_dp_runs)
}

# Catchers: steals prevented and passed balls avoided, in runs.
catcher_estimates <- function(fielders) {
  fielders |>
    dplyr::filter(pos == "C", inn_outs > 0) |>
    dplyr::group_by(season) |>
    dplyr::mutate(
      est_throw_runs = run_values[["steal"]] * (cs - sum(cs) / sum(sb + cs) * (sb + cs)),
      est_block_runs = run_values[["block"]] * (sum(pb) / sum(inn_outs) * inn_outs - pb)
    ) |>
    dplyr::ungroup() |>
    dplyr::select(season, team, player, pos, inn_outs, sb, cs, pb, est_throw_runs, est_block_runs)
}

# The two simple rivals, each as it's printed and as plays above average over
# the same innings. The better of the two versions counts, which makes the test harder.
rival_estimates <- function(fielders) {
  fielders |>
    dplyr::filter(inn_outs > 0) |>
    dplyr::group_by(season, player, pos) |>
    dplyr::summarise(dplyr::across(c(inn_outs, po, a, e), ~ sum(.x)), .groups = "drop") |>
    dplyr::group_by(season, pos) |>
    dplyr::mutate(
      fielding_pct = dplyr::if_else(po + a + e > 0, (po + a) / (po + a + e), NA),
      range_factor = (po + a) * 27 / inn_outs,
      errors_avoided = sum(e) / sum(po + a + e) * (po + a + e) - e,
      rf_above       = po + a - sum(po + a) / sum(inn_outs) * inn_outs
    ) |>
    dplyr::ungroup() |>
    dplyr::select(season, player, pos, fielding_pct, errors_avoided, range_factor, rf_above)
}

# Adds up a player's teams, so there's one row per player, season and position.
sum_teams <- function(d) {
  d |>
    dplyr::group_by(season, player, pos) |>
    dplyr::summarise(dplyr::across(c(inn_outs, dplyr::starts_with("est_")), ~ sum(.x)), .groups = "drop")
}

# Range estimates in runs, at Statcast's value for an out.
range_runs <- function(d) {
  v <- dplyr::if_else(d$pos %in% outfield, run_values[["out_outfield"]], run_values[["out_infield"]])
  dplyr::mutate(d, dplyr::across(dplyr::all_of(names(range_methods)), ~ .x * v))
}
