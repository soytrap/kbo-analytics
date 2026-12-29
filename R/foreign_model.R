# Milestone 4: predict a foreign pitcher's KBO debut season from the record
# before Korea. Small data (about 160 pitchers), so the main model is a
# weighted ridge regression written out here in base R: easy to read, and
# the shrinkage is the point (it pulls every prediction toward the average
# foreign pitcher unless the Triple-A record clearly says otherwise).

# Predictors a club knows at signing time, in three candidate sets. Which
# set predicts best is an empirical question, settled with the training
# years only (choose_feature_set()).
#   raw:      Triple-A rates as recorded
#   adjusted: Triple-A rates minus the pitcher's own league that year
#   both:     raw rates plus the adjusted K% and BB%
# Each set adds age, handedness (lefty = 1) and log(1 + career MLB innings).
feature_sets <- list(
  raw      = c("aaa_k_pct", "aaa_bb_pct", "aaa_hr_pct", "aaa_gb_rate", "age", "lefty", "mlb_exp"),
  adjusted = c("aaa_k_rel", "aaa_bb_rel", "aaa_hr_rel", "aaa_gb_rel", "age", "lefty", "mlb_exp"),
  both     = c("aaa_k_pct", "aaa_bb_pct", "aaa_hr_pct", "aaa_gb_rate", "aaa_k_rel", "aaa_bb_rel",
               "age", "lefty", "mlb_exp")
)

model_frame <- function(study) {
  study |>
    dplyr::mutate(
      lefty   = as.numeric(throws %in% "L"),
      mlb_exp = log1p(dplyr::coalesce(mlb_career_ip, 0))
    )
}

# Weighted mean and SD of each column; NA filled with the column's mean.
standardize_info <- function(X, w) {
  mu <- vapply(X, function(x) stats::weighted.mean(x, w, na.rm = TRUE), numeric(1))
  sdv <- vapply(names(X), function(nm) {
    x <- dplyr::coalesce(X[[nm]], mu[[nm]])
    sqrt(stats::weighted.mean((x - mu[[nm]])^2, w))
  }, numeric(1))
  sdv[sdv == 0] <- 1
  list(mu = mu, sd = sdv)
}

standardize_apply <- function(X, info) {
  Z <- vapply(names(info$mu), function(nm) {
    (dplyr::coalesce(X[[nm]], info$mu[[nm]]) - info$mu[[nm]]) / info$sd[[nm]]
  }, numeric(nrow(X)))
  matrix(Z, nrow = nrow(X), dimnames = list(NULL, names(info$mu)))
}

# Weighted ridge regression on standardized predictors. lambda = 0 is
# weighted least squares; a huge lambda predicts the weighted mean for all.
fit_ridge <- function(X, y, w, lambda) {
  info <- standardize_info(X, w)
  Z <- standardize_apply(X, info)
  w <- w / mean(w)
  ybar <- stats::weighted.mean(y, w)
  # Solved through a pseudo-inverse, so the fit never breaks: a predictor
  # that doesn't vary in these rows (every pitcher the same age) gets weight
  # 0, and two that are exact copies of each other share the weight equally.
  # That's the limit of a vanishingly small penalty; with any real penalty,
  # or predictors that are neither, it equals the ordinary solution.
  A <- crossprod(Z, Z * w) + lambda * diag(ncol(Z))
  beta <- solve_psd(A, crossprod(Z, w * (y - ybar))[, 1])
  names(beta) <- colnames(Z)
  list(info = info, intercept = ybar, beta = beta, lambda = lambda)
}

# Minimum-norm solution of A x = b for a symmetric positive semi-definite A.
solve_psd <- function(A, b, tol = 1e-10) {
  e <- eigen(A, symmetric = TRUE)
  keep <- e$values > max(e$values, 0) * tol
  if (!any(keep)) return(numeric(length(b)))
  V <- e$vectors[, keep, drop = FALSE]
  drop(V %*% (crossprod(V, b) / e$values[keep]))
}

predict_ridge <- function(fit, X) {
  fit$intercept + (standardize_apply(X, fit$info) %*% fit$beta)[, 1]
}

wmse <- function(y, pred, w) sum(w * (y - pred)^2) / sum(w)

# Choose lambda by leaving out one debut season at a time (inside the
# training years only), so the test years never influence the choice.
cv_lambda <- function(X, y, w, groups, lambdas = c(0, 1, 3, 10, 30, 100, 300, 1000)) {
  errs <- vapply(lambdas, function(l) {
    pred <- numeric(length(y))
    for (g in unique(groups)) {
      out <- groups == g
      f <- fit_ridge(X[!out, , drop = FALSE], y[!out], w[!out], l)
      pred[out] <- predict_ridge(f, X[out, , drop = FALSE])
    }
    wmse(y, pred, w)
  }, numeric(1))
  list(lambda = lambdas[which.min(errs)], table = tibble::tibble(lambda = lambdas, cv_mse = errs))
}

# How uncertain is one prediction? Squared residuals = talent the model
# misses (tau2, same for everyone) + sampling noise that shrinks with
# batters faced (sigma2 / bf). Fitted on training residuals, weighted by
# batters faced so a handful of 20-batter cameos can't dominate.
noise_model <- function(resid, bf) {
  f <- stats::lm(I(resid^2) ~ I(1 / bf), weights = bf)
  co <- stats::coef(f)
  list(tau2 = max(unname(co[1]), 1e-8), sigma2 = max(unname(co[2]), 0))
}

prediction_interval <- function(pred, bf, noise, level = 0.80) {
  z <- stats::qnorm(1 - (1 - level) / 2)
  half <- z * sqrt(noise$tau2 + noise$sigma2 / bf)
  tibble::tibble(pred = pred, lo = pred - half, hi = pred + half)
}

# Pick a feature set with the training years only: leave-one-season-out
# error inside them, preferring the smaller set when two are within 1%.
choose_feature_set <- function(mf, outcome, train_seasons, sets = feature_sets) {
  tr <- dplyr::filter(mf, debut_season %in% train_seasons, !is.na(.data[[outcome]]))
  cv <- purrr::imap(sets, function(vars, nm) {
    tibble::tibble(set = nm, n_vars = length(vars),
                   cv_mse = min(cv_lambda(as.data.frame(tr[vars]), tr[[outcome]], tr$bf, tr$debut_season)$table$cv_mse))
  }) |> purrr::list_rbind()
  best <- min(cv$cv_mse)
  pick <- cv |> dplyr::filter(cv_mse <= best * 1.01) |> dplyr::arrange(n_vars, cv_mse) |> dplyr::slice(1)
  list(set = pick$set, table = dplyr::mutate(cv, chosen = set == pick$set))
}

# The whole time-split exercise for one outcome: baselines and ridge,
# trained on train_seasons, scored on test_seasons.
time_split <- function(mf, outcome, train_seasons, test_seasons, predictors,
                       baseline_var = "aaa_kbb_pct") {
  tr <- dplyr::filter(mf, debut_season %in% train_seasons, !is.na(.data[[outcome]]))
  te <- dplyr::filter(mf, debut_season %in% test_seasons,  !is.na(.data[[outcome]]))
  Xtr <- as.data.frame(tr[predictors]); Xte <- as.data.frame(te[predictors])

  cv <- cv_lambda(Xtr, tr[[outcome]], tr$bf, tr$debut_season)
  fit <- fit_ridge(Xtr, tr[[outcome]], tr$bf, cv$lambda)
  ols <- fit_ridge(Xtr, tr[[outcome]], tr$bf, 0)
  one <- stats::lm(stats::reformulate(baseline_var, outcome), data = tr, weights = bf)

  noise <- noise_model(tr[[outcome]] - predict_ridge(fit, Xtr), tr$bf)
  preds <- tibble::tibble(
    player_key = te$player_key, name_en = te$name_en, name_ko = te$name_ko,
    debut_season = te$debut_season, team_code = te$team_code, bf = te$bf, actual = te[[outcome]],
    mean_only = stats::weighted.mean(tr[[outcome]], tr$bf),
    one_var   = unname(stats::predict(one, newdata = te)),
    all_ols   = predict_ridge(ols, Xte),
    ridge     = predict_ridge(fit, Xte)
  ) |>
    dplyr::bind_cols(dplyr::select(prediction_interval(predict_ridge(fit, Xte), te$bf, noise), lo, hi))

  scores <- purrr::map(c("mean_only", "one_var", "all_ols", "ridge"), function(m) {
    tibble::tibble(model = m, rmse = sqrt(wmse(preds$actual, preds[[m]], preds$bf)))
  }) |>
    purrr::list_rbind() |>
    dplyr::mutate(skill = 1 - rmse^2 / rmse[model == "mean_only"]^2)

  list(outcome = outcome, predictors = predictors, n_train = nrow(tr), n_test = nrow(te), lambda = cv$lambda,
       cv_table = cv$table, fit = fit, noise = noise, preds = preds, scores = scores,
       coverage = mean(preds$actual >= preds$lo & preds$actual <= preds$hi),
       # Error a perfect talent estimate would still make: sampling noise alone.
       noise_floor_rmse = sqrt(stats::weighted.mean(noise$sigma2 / te$bf, te$bf)))
}

# Hold out each debut season in turn and predict it from all the others:
# one out-of-sample prediction per pitcher. `base` is the average-only guess
# made from the same training seasons.
loso_predictions <- function(mf, outcome, seasons, predictors) {
  d <- dplyr::filter(mf, debut_season %in% seasons, !is.na(.data[[outcome]]))
  pred <- base <- numeric(nrow(d))
  X <- as.data.frame(d[predictors])
  for (s in unique(d$debut_season)) {
    out <- d$debut_season == s
    cv <- cv_lambda(X[!out, , drop = FALSE], d[[outcome]][!out], d$bf[!out], d$debut_season[!out])
    f <- fit_ridge(X[!out, , drop = FALSE], d[[outcome]][!out], d$bf[!out], cv$lambda)
    pred[out] <- predict_ridge(f, X[out, , drop = FALSE])
    base[out] <- stats::weighted.mean(d[[outcome]][!out], d$bf[!out])
  }
  tibble::tibble(player_key = d$player_key, debut_season = d$debut_season, bf = d$bf,
                 actual = d[[outcome]], pred = pred, base = base)
}

# Second check: skill when every season is predicted from all the others.
leave_one_season_out <- function(mf, outcome, seasons, predictors) {
  p <- loso_predictions(mf, outcome, seasons, predictors)
  tibble::tibble(outcome = outcome, n = nrow(p),
                 skill = 1 - wmse(p$actual, p$pred, p$bf) / wmse(p$actual, p$base, p$bf))
}

# The model the scouting board uses: fit on every season given. The feature
# set and lambda are chosen by leave-one-season-out error, and the
# uncertainty comes from the out-of-sample errors of that same exercise, so
# the intervals reflect how wrong the model has actually been on seasons it
# hadn't seen, not how well it fits the data it was trained on.
fit_final <- function(mf, outcome, seasons, sets = feature_sets) {
  choice <- choose_feature_set(mf, outcome, seasons, sets)
  predictors <- sets[[choice$set]]
  d <- dplyr::filter(mf, debut_season %in% seasons, !is.na(.data[[outcome]]))
  X <- as.data.frame(d[predictors])
  cv <- cv_lambda(X, d[[outcome]], d$bf, d$debut_season)
  loso <- loso_predictions(mf, outcome, seasons, predictors)
  noise <- noise_model(loso$actual - loso$pred, loso$bf)
  band <- prediction_interval(loso$pred, loso$bf, noise)
  list(
    outcome = outcome, set = choice$set, set_table = choice$table, predictors = predictors,
    n = nrow(d), lambda = cv$lambda, fit = fit_ridge(X, d[[outcome]], d$bf, cv$lambda),
    noise = noise, loso = loso,
    loso_skill = 1 - wmse(loso$actual, loso$pred, loso$bf) / wmse(loso$actual, loso$base, loso$bf),
    loso_coverage = mean(loso$actual >= band$lo & loso$actual <= band$hi)
  )
}

# Predictions with intervals for new pitchers. `bf` is the workload the
# interval assumes (a full KBO season for a starter is about 600 batters).
predict_final <- function(final, newdata, bf = 600, level = 0.80) {
  prediction_interval(predict_ridge(final$fit, as.data.frame(newdata[final$predictors])), bf, final$noise, level)
}
