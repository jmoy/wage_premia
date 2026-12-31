differentials <- function(d) {
  model <- fixest::feols(y ~ 1 | sw + node, d, weights = ~w, notes = FALSE)
  gaps <- fixest::fixef(model)$node
  gaps - gaps[[REFERENCE]]
}
quartiles <- function(d, gaps) {
  raw <- sort(gaps)
  mass <- cumsum(rowsum(d$w, d$node)[names(raw), 1])
  cuts <- vapply(c(.25, .50, .75), function(p) raw[which(mass >= p * sum(d$w))[1]], numeric(1))
  # The job reaching the cut stays in the lower quartile.
  paste0("Q", findInterval(raw[d$node], cuts, left.open = TRUE) + 1L)
}

# With one row per person and wave, a span of three waves rules out gaps.
four_waves <- function(d) {
  i <- seq_len(nrow(d) - 3L)
  first <- i[d$person[i] == d$person[i + 3L] & d$wave[i + 3L] == d$wave[i] + 3L]
  cbind(first, first + 1L, first + 2L, first + 3L)
}

# Match stayers by origin group and calendar window.
windows <- function(four, wave, group, levels, minimum) {
  g <- matrix(group[four], ncol = 4)
  stable <- g[, 1] == g[, 2] & g[, 3] == g[, 4]
  stay <- four[stable & g[, 1] == g[, 4], ]
  move <- four[stable & g[, 1] != g[, 4], ]
  from <- group[move[, 1]]
  to <- group[move[, 4]]
  up <- match(to, levels) < match(from, levels)
  pair <- ifelse(up, paste(to, from, sep = "-"), paste(from, to, sep = "-"))
  pairs <- combn(levels, 2, paste, collapse = "-")
  pairs <- pairs[pairs %in% names(which(table(pair) >= minimum))]
  keep <- pair %in% pairs
  move <- move[keep, ]
  origin <- function(rows) paste(group[rows[, 1]], wave[rows[, 1]])
  list(move = move, stay = stay, origin = origin(move), control = origin(stay),
       pair = factor(pair[keep], pairs), up = up[keep])
}

# Pre-move growth also nets out job effects.
mover_stats <- function(win, adjusted, premium, w) {
  m <- win$move
  s <- win$stay
  change <- function(x) (x[m[, 3]] + x[m[, 4]] - x[m[, 1]] - x[m[, 2]]) / 2
  net <- adjusted - premium
  pre <- function(x) net[x[, 2]] - net[x[, 1]]
  stay <- rowsum(w[s[, 1]] * pre(s), win$control)[, 1] / rowsum(w[s[, 1]], win$control)[, 1]
  moves <- data.frame(pair = win$pair, up = win$up, w = w[m[, 1]], change = change(adjusted),
                      pred = change(premium), pre = pre(m) - stay[win$origin])
  moves |> group_by(pair, up) |>
    summarise(windows = n(), weight = sum(w), across(c(change, pred, pre), ~ wmean(.x, w)), .groups = "drop")
}

# Finite-draw F calibration of the Wald statistic, using the covariance of the bootstrap draws.
wald <- function(label, x) {
  k <- ncol(x)
  b <- nrow(x) - 1
  v <- cov(x[-1, ])
  statistic <- drop(x[1, ] %*% solve(v, x[1, ])) * (b - k) / (k * (b - 1))
  data.frame(test = label, df = k, df2 = b - k, F = statistic, p = pf(statistic, k, b - k, lower.tail = FALSE))
}

window_tests <- function(draws) {
  matrix_of <- function(col, up) {
    t(vapply(draws, function(x) x[[col]][x$up == up], numeric(nrow(draws[[1]]) / 2)))
  }
  errors <- function(up) matrix_of("change", up) - matrix_of("pred", up)
  gain <- errors(TRUE)
  loss <- errors(FALSE)
  bind_rows(wald("gap equals prediction", (gain - loss) / 2),
            wald("net asymmetries zero", gain + loss),
            wald("pre-change equal to stayers", cbind(matrix_of("pre", TRUE), matrix_of("pre", FALSE))))
}
