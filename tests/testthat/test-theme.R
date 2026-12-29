# Axis labels in points: a gridline at 2.5 must never be printed as 2 or 3.
test_that("label_pts keeps whole points short", {
  expect_equal(label_pts(c(-0.05, 0, 0.05, 0.10)), c("-5 pts", "0 pts", "+5 pts", "+10 pts"))
})

test_that("label_pts shows a decimal when the gridlines need one", {
  expect_equal(label_pts(c(-0.025, 0, 0.025, 0.05)), c("-2.5 pts", "0 pts", "+2.5 pts", "+5.0 pts"))
  expect_equal(label_pts(c(-0.0025, 0.0025)), c("-0.25 pts", "+0.25 pts"))
})

test_that("label_pts handles missing breaks and a custom suffix", {
  expect_equal(label_pts(c(NA, 0.02), suffix = ""), c(NA, "+2"))
})

test_that("caption_title puts the caption's words on the saved chart only", {
  p <- ggplot2::ggplot(data.frame(x = 1), ggplot2::aes(x, x)) + ggplot2::geom_point() + ggplot2::labs(subtitle = "s")
  saved <- caption_title(p, "Relationship between A and B")
  expect_equal(saved$labels$title, "Relationship between A and B")
  expect_equal(saved$labels$subtitle, "s")
  expect_null(p$labels$title)
})

test_that("caption_title works out a caption written as code", {
  p <- ggplot2::ggplot()
  expect_equal(caption_title(p, quote(sprintf("Season %d", 2025L)))$labels$title, "Season 2025")
})
