source("R/lib.R")
source("R/decomposition.R")
source("R/movers.R")
d <- sample_data()
z <- effects(0)
w <- d$w
movers <- d |> distinct(person, node) |> count(person) |> filter(n > 1)

spread <- function(x) {
  q <- wquantile(x$earnings, x$w, c(.25, .75))
  q[2] / q[1]
}
year <- filter(d, wave %in% tail(WAVES, WAVES_PER_YEAR))
delhi <- filter(year, state == "Delhi", edu5 == GRADUATE, age >= 40, age < 45)
write_result(data.frame(all = spread(year), stratum = spread(delhi)), "spread")

raw <- differentials(d)
cells <- d |> group_by(node, status, occupation, industry, broad, cat) |>
  summarise(reports = n(), workers = n_distinct(person), weight = sum(w), .groups = "drop") |>
  mutate(raw = unname(raw[node])) |> left_join(estimates("sample"), by = "node")
write_result(cells, "cells")
write_result(bind_rows(setNames(lapply(TIERS, estimates), TIERS), .id = "group"), "edu_cells")
categories <- d |> group_by(broad) |>
  summarise(weight = sum(w), mean_earnings = wmean(earnings, w), median = wquantile(earnings, w, .5),
            graduates = wmean(edu5 == GRADUATE, w), scst = wmean(caste == "SC/ST", w)) |>
  mutate(share = weight / sum(weight)) |> select(-weight)
write_result(categories, "categories")

# Count each man once per undirected edge, including moves across gaps.
i <- which(d$person == lead(d$person) & d$node != lead(d$node))
edges <- data.frame(from = pmin(d$node[i], d$node[i + 1]), to = pmax(d$node[i], d$node[i + 1]),
                    person = d$person[i]) |> distinct() |> count(from, to, name = "men")
write_result(edges, "transitions")

# Table 3 reports means before centring the fitted effects.
fit <- estimates("fit")
fit$observations <- nrow(d)
fit$men <- n_distinct(d$person)
fit$movers <- nrow(movers)
fit$jobs <- nrow(cells)
fit$waves <- n_distinct(d$wave)
fit$towns <- n_distinct(d$town)
means <- sapply(data.frame(y = d$y, z, e = d$y - rowSums(z)), wmean, w = w)
write_result(cbind(fit, as.data.frame(t(means))), "fit_summary")

# Shapley shares average the two entry orders of occupation and industry.
anatomy <- cells |> group_by(status) |>
  summarise(within = sum(weight) * wvar(premium, weight)) |>
  mutate(within = within / (sum(cells$weight) * wvar(cells$premium, cells$weight)))
shapley <- function(x) {
  r2 <- function(formula) summary(lm(formula, x, weights = weight))$r.squared
  occupation <- r2(premium ~ occupation)
  industry <- r2(premium ~ industry)
  both <- r2(premium ~ occupation + industry)
  data.frame(occupation = (occupation + both - industry) / 2, industry = (industry + both - occupation) / 2)
}
shares <- cells |> filter(status %in% c("R", "S")) |> group_by(status) |> group_modify(~ shapley(.x))
write_result(left_join(anatomy, shares, by = "status"), "premia_anatomy")

checks <- left_join(cells, estimates("comparisons"), by = "node")
residual <- estimates("residual")
vy <- wvar(d$y, w)
gap <- function(premium) {
  mean_job <- function(k) wmean(premium[checks$cat == k], checks$weight[checks$cat == k])
  mean_job("Sb") - mean_job("So")
}
alternative <- c("state_wave", "business", "unweighted")
correlations <- sapply(checks[alternative], wcor, y = checks$premium, w = checks$weight)
mse <- c(wmean((d$y - rowSums(z))^2, w), unlist(residual[alternative]))
write_result(data.frame(
  model = c("sample", alternative, "household_halves"),
  r2_in_sample = c(1 - mse / vy, NA),
  correlation = c(NA, correlations, wcor(checks$half_a, checks$half_b, checks$weight)),
  business_gap = c(gap(checks$premium), NA, gap(checks$business), NA, NA)), "sensitivity")
