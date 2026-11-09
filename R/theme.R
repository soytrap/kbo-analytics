# One chart style for every video, plus a saver that always exports at
# 1920x1080.

# First installed font that can draw Hangul, so Korean names don't render
# as empty boxes.
kbo_font <- function() {
  installed <- unique(systemfonts::system_fonts()$family)
  preferred <- c("Apple SD Gothic Neo", "Nanum Gothic", "Noto Sans KR",
                 "Noto Sans CJK KR", "Malgun Gothic")
  hit <- intersect(preferred, installed)
  if (length(hit)) hit[[1]] else "sans"
}

kbo_colors <- c(
  lucky   = "#2166AC",  # blue: won more than runs predict
  unlucky = "#E66101",  # orange: won fewer (blue/orange is colorblind-safe)
  neutral = "#8C8C8C",
  grid    = "#E6E6E6"
)

theme_kbo <- function(base_size = 16, base_family = kbo_font()) {
  ggplot2::theme_minimal(base_size = base_size, base_family = base_family) +
    ggplot2::theme(
      plot.title            = ggplot2::element_text(face = "bold", size = ggplot2::rel(1.45),
                                                    margin = ggplot2::margin(b = 6)),
      plot.subtitle         = ggplot2::element_text(colour = "grey30",
                                                    margin = ggplot2::margin(b = 16)),
      plot.caption          = ggplot2::element_text(colour = "grey45", size = ggplot2::rel(0.7),
                                                    hjust = 0, margin = ggplot2::margin(t = 14)),
      plot.title.position   = "plot",
      plot.caption.position = "plot",
      panel.grid.minor      = ggplot2::element_blank(),
      panel.grid.major      = ggplot2::element_line(colour = kbo_colors[["grid"]]),
      axis.title            = ggplot2::element_text(colour = "grey30"),
      legend.position       = "top",
      legend.justification  = "left",
      plot.margin           = ggplot2::margin(24, 32, 18, 24),
      plot.background       = ggplot2::element_rect(fill = "white", colour = NA)
    )
}

# Saves a 1920x1080 PNG (16:9, ready for a video timeline) into figures/.
save_kbo_plot <- function(plot, filename, dir = here::here("figures"),
                          width = 1920, height = 1080, dpi = 144) {
  dir.create(dir, showWarnings = FALSE, recursive = TRUE)
  path <- file.path(dir, filename)
  ggplot2::ggsave(path, plot, device = ragg::agg_png,
                  width = width / dpi, height = height / dpi, units = "in",
                  dpi = dpi, bg = "white")
  invisible(path)
}

# Baseball-style rate: 0.5903 -> ".590"
fmt_rate <- function(x) sub("^0", "", sprintf("%.3f", x))
