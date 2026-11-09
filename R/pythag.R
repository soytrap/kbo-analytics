# Pythagorean expectation: how many games a team "should" have won from
# the runs it scored (RS) and allowed (RA).
#
#   expected win% = RS^x / (RS^x + RA^x)
#
# Bill James used x = 2. Pythagenpat (Smyth/Patriot) scales x with the run
# environment, x = ((RS + RA) / G)^0.287, which matters for the KBO: it
# usually scores more runs per game than MLB, so a fixed MLB exponent
# would be slightly off.

pythagenpat_exponent <- function(rs, ra, g, k = 0.287) {
  ((rs + ra) / g)^k
}

pythag_win_pct <- function(rs, ra, exponent) {
  rs^exponent / (rs^exponent + ra^exponent)
}

# Adds expected record and "luck" to a team-season table with columns
# g, w, l, d, r, ra.
#
# KBO leaves draws out of win% (W / (W + L)), so expected wins are spread
# over decisions, not games. luck_w = actual wins - expected wins.
add_pythag <- function(df, method = c("pythagenpat", "fixed"), exponent = 1.83) {
  method <- match.arg(method)
  df |>
    dplyr::mutate(
      decisions = w + l,
      win_pct   = w / decisions,
      run_diff  = r - ra,
      exponent  = if (method == "pythagenpat") pythagenpat_exponent(r, ra, g) else exponent,
      x_win_pct = pythag_win_pct(r, ra, exponent),
      x_w       = x_win_pct * decisions,
      x_l       = decisions - x_w,
      luck_w    = w - x_w
    )
}

# Best single exponent for a set of team-seasons (least squares on win%).
# Ten teams from one season is a noisy fit. Use several seasons before
# trusting it over Pythagenpat.
fit_pythag_exponent <- function(df, interval = c(1, 3)) {
  win_pct <- df$w / (df$w + df$l)
  sse <- function(x) sum((win_pct - pythag_win_pct(df$r, df$ra, x))^2)
  stats::optimize(sse, interval)$minimum
}
