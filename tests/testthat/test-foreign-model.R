toy <- function(n = 60, seed = 1) {
  set.seed(seed)
  X <- data.frame(a = rnorm(n), b = rnorm(n, 5, 2))
  w <- runif(n, 50, 700)
  y <- 0.02 + 0.03 * X$a - 0.01 * X$b + rnorm(n, 0, 0.01)
  list(X = X, y = y, w = w, g = rep(1:6, length.out = n))
}

test_that("ridge with lambda 0 matches weighted least squares", {
  d <- toy()
  f <- fit_ridge(d$X, d$y, d$w, 0)
  ols <- stats::lm(d$y ~ a + b, data = d$X, weights = d$w)
  expect_equal(predict_ridge(f, d$X), unname(stats::fitted(ols)), tolerance = 1e-8)
})

test_that("a huge lambda predicts the weighted mean for everyone", {
  d <- toy()
  f <- fit_ridge(d$X, d$y, d$w, 1e9)
  expect_equal(predict_ridge(f, d$X), rep(stats::weighted.mean(d$y, d$w), nrow(d$X)), tolerance = 1e-6)
})

test_that("a predictor that never varies gets weight 0 instead of breaking the fit", {
  d <- toy()
  X <- cbind(d$X, same = 30)
  f <- fit_ridge(X, d$y, d$w, 0)
  expect_equal(unname(f$beta[["same"]]), 0)
  ols <- stats::lm(d$y ~ a + b, data = d$X, weights = d$w)
  expect_equal(predict_ridge(f, X), unname(stats::fitted(ols)), tolerance = 1e-8)
})

test_that("two identical predictors share the weight instead of breaking the fit", {
  d <- toy()
  X <- cbind(d$X, a2 = d$X$a)
  f <- fit_ridge(X, d$y, d$w, 0)
  expect_equal(unname(f$beta[["a"]]), unname(f$beta[["a2"]]), tolerance = 1e-8)
  ols <- stats::lm(d$y ~ a + b, data = d$X, weights = d$w)
  expect_equal(predict_ridge(f, X), unname(stats::fitted(ols)), tolerance = 1e-8)
})

test_that("missing predictor values are filled with the training mean", {
  d <- toy()
  f <- fit_ridge(d$X, d$y, d$w, 1)
  newx <- data.frame(a = NA_real_, b = NA_real_)
  expect_equal(predict_ridge(f, newx), f$intercept)
})

test_that("lambda chosen from the grid; intervals widen with fewer batters faced", {
  d <- toy()
  cv <- cv_lambda(d$X, d$y, d$w, d$g, lambdas = c(0, 10, 100))
  expect_true(cv$lambda %in% c(0, 10, 100))
  pi <- prediction_interval(c(0.1, 0.1), bf = c(50, 700), noise = list(tau2 = 1e-4, sigma2 = 0.15))
  expect_gt(pi$hi[1] - pi$lo[1], pi$hi[2] - pi$lo[2])
})
