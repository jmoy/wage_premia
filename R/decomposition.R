estimates <- function(name) read.csv(paste0("build/estimates/", name, ".csv"))
effects <- function(draw) read_parquet(paste0("build/estimates/effects", draw, ".parquet"))

# Each covariance appears once in the estimates, twice in the sum.
moment_matrix <- function(rows) {
  terms <- c("W", "P", "D", "age")
  m <- matrix(0, 4, 4, dimnames = list(terms, terms))
  m[cbind(rows$left, rows$right)] <- rows$corrected
  m[cbind(rows$right, rows$left)] <- rows$corrected
  m
}

# The residual and fitted values are orthogonal overall, but need not be within cells.
decompose <- function(m, variance, residual, residual_cov = 0) {
  sorting <- 2 * m["W", "D"]
  wave_job <- 2 * m["P", "D"]
  other <- sum(m) - sum(diag(m)) - sorting - wave_job + residual_cov
  noise <- variance - residual - residual_cov - sum(m)
  shares <- c(W = m["W", "W"], D = m["D", "D"], sorting = sorting, P = m["P", "P"],
              wave_job = wave_job, age = m["age", "age"], other_cov = other,
              residual = residual, estimation = noise) / variance
  c(shares, correlation = m["W", "D"] / sqrt(m["W", "W"] * m["D", "D"]), variance = variance)
}

within_cells <- function(d, z, m, between) {
  cell <- match(d$strata, unique(d$strata))
  e <- d$y - rowSums(z)
  means <- rowsum(cbind(d$y, e) * d$w, cell) / rowsum(d$w, cell)[, 1]
  y <- d$y - means[cell, 1]
  e <- e - means[cell, 2]
  decompose(m - moment_matrix(between), wvar(y, d$w), wvar(e, d$w), 2 * wcov(y - e, e, d$w))
}

worker_regression <- function(men, moments, shown) {
  model <- fixest::feols(W ~ edu + caste + poly(born, 3) | state, men, weights = ~w, notes = FALSE)
  b <- coef(model)
  b <- b[grepl("^(edu|caste)", names(b))]
  names(b) <- sub("^(edu|caste)", "\\1:", names(b))
  state <- fixest::fixef(model)$state
  state <- state - wmean(state[men$state], men$w)
  v <- setNames(moments$corrected, moments$left)
  c(b, state[shown], r2 = v[["fitted"]] / v[["W"]])
}
