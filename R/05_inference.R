source("R/lib.R")
source("R/decomposition.R")
source("R/movers.R")
d <- sample_data()
mult <- read_parquet("build/multipliers.parquet")
town <- match(d$town, mult$town)
original <- d$w
models <- c("sample", TIERS)
load_fits <- function(suffix) setNames(lapply(paste0(models, suffix), estimates), models)
totals <- load_fits("_totals")
moments <- load_fits("_moments")
broad <- estimates("broad")

# Each worker belongs to one town, so a single multiplier applies to his mean weight.
first <- !duplicated(d$person)
men <- d[first, c("state", "town", "edu5", "caste", "born")]
men$edu <- relevel(factor(men$edu5), EDU_REF)
men$caste <- relevel(factor(men$caste), CASTE_REF)
mean_w <- summarise(d, weight = mean(w), .by = person)$weight
states <- men |> mutate(w = mean_w) |> group_by(state) |>
  summarise(towns = n_distinct(town), weight = sum(w)) |> mutate(weight = weight / sum(weight))
write_result(states, "states")
shown <- states$state[states$towns >= MIN_STATE_TOWNS]

# Category windows stay fixed. Quartile membership is re-estimated in each draw.
four <- four_waves(d)
categories <- windows(four, d$wave, d$cat, CATS, MIN_WINDOWS)
variance <- workers <- by_category <- by_quartile <- list()
for (b in 0:B_REFIT) {
  if (b %% 25 == 0) message("Post-estimation draw ", b, "/", B_REFIT)
  i <- b + 1L
  multiplier <- mult[[i + 1L]][town]
  d$w <- original * multiplier
  z <- effects(b)
  m <- lapply(moments, function(x) filter(x, draw == b, scope == "report") |> moment_matrix())
  columns <- lapply(models, function(k) decompose(m[[k]], totals[[k]]$variance[i], totals[[k]]$residual[i]))
  names(columns) <- models
  between <- filter(moments$sample, draw == b, scope == "between")
  columns$within <- within_cells(d, z, m$sample, between)
  variance[[i]] <- do.call(rbind, columns)

  men$w <- mean_w * multiplier[first]
  men$W <- z$W[first]
  workers[[i]] <- worker_regression(men, filter(moments$sample, draw == b, scope == "worker"), shown)

  gaps <- if (b == 0) with(read_result("cells"), setNames(raw, node)) else differentials(d)
  ranks <- windows(four, d$wave, quartiles(d, gaps), QUARTILES, 0L)
  adjusted <- d$y - z$P - z$age
  by_category[[i]] <- mover_stats(categories, adjusted, z$D, d$w)
  by_quartile[[i]] <- mover_stats(ranks, adjusted, z$D, d$w)
}

# The seven-category benchmark has no bootstrap standard errors.
bench <- decompose(moment_matrix(broad), totals$sample$variance[1], estimates("residual")$broad)
v <- rbind(variance[[1]], broad = bench)
draws <- simplify2array(variance[-1])
se <- apply(draws[, colnames(v) != "variance", ], c(1, 2), sd)
sizes <- lapply(TIERS, function(group) {
  x <- read_parquet(paste0("build/", group, ".parquet"), col_select = node)
  c(jobs = n_distinct(x$node), reports = nrow(x))
})
pool <- c(jobs = n_distinct(d$node), reports = nrow(d))
sizes <- rbind(pool, do.call(rbind, sizes), pool, c(length(BROAD), nrow(d)))
se <- rbind(se, broad = NA)
colnames(se) <- paste0("se.", colnames(se))
write_result(data.frame(model = rownames(v), v, sizes, se, row.names = NULL), "variance")
coef <- do.call(rbind, workers)
write_result(data.frame(term = colnames(coef), estimate = coef[1, ], se = apply(coef[-1, ], 2, sd)), "workers")

summarise_windows <- function(draws) {
  se <- function(k) apply(vapply(draws[-1], function(x) x[[k]], numeric(nrow(draws[[1]]))), 1, sd)
  mutate(draws[[1]], se_change = se("change"), se_pred = se("pred"))
}
panels <- list(quartiles = by_quartile, categories = by_category)
write_result(bind_rows(lapply(panels, summarise_windows), .id = "panel"), "windows")
write_result(bind_rows(lapply(panels, window_tests), .id = "panel"), "window_tests")
