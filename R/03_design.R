source("R/lib.R")
employed <- read_parquet("build/employed.parquet")

jobs <- employed |>
  filter(!excluded, earnings > 0, !occupation %in% NONJOB, !industry %in% UNCLASSIFIED) |>
  mutate(node = paste(status, occupation, industry, sep = " | "),
         broad = case_when(status == "S" ~ if_else(occupation %in% BUSINESS, "Sb", "So"),
                           status == "C" ~ "C",
                           TRUE ~ paste0(status, if_else(occupation %in% WHITE_COLLAR, "w", "b"))),
         cat = if_else(status == "T", status, broad),
         tier = unname(EDU3[edu5]), y = log(earnings), business = status == "S" & profit > 0,
         sw = paste(state, wave, sep = ":"), born = wave / WAVES_PER_YEAR - age,
         strata = paste(state, edu5, findInterval(age, AGE_BANDS), caste),
         agequad = ((age - AGE_CENTRE) / 10)^2, agecube = ((age - AGE_CENTRE) / 10)^3) |>
  select(-wages, -profit, -excluded, -adults) |>
  arrange(person, wave)

# Dropping a job can turn movers into stayers, so both restrictions must be reapplied.
supported <- function(d) {
  repeat {
    n <- nrow(d)
    d <- d |> filter(n() >= MIN_REPORTS, .by = person)
    links <- d |> distinct(person, node) |> filter(n() > 1, .by = person) |> count(node)
    d <- d |> filter(node %in% links$node[links$n >= MIN_MOVERS])
    if (nrow(d) == n) return(d)
  }
}
d <- supported(jobs)
set.seed(SEED)
households <- sort(unique(d$hh_id))
d$half <- d$hh_id %in% households[runif(length(households)) < .5]
write_parquet(d, "build/sample.parquet")
for (group in TIERS) {
  x <- supported(filter(jobs, tier == group))
  write_parquet(select(x, person, node, wave, town, w, y, agequad, agecube),
                paste0("build/", group, ".parquet"))
}

# Unit multipliers give the point estimate. All four samples share the town draws.
towns <- sort(unique(d$town))
set.seed(SEED)
mult <- matrix(rexp(B_REFIT * length(towns)), B_REFIT, length(towns))
write_parquet(data.frame(town = towns, t(rbind(1, mult))), "build/multipliers.parquet")
major <- head(count(d, node, sort = TRUE), MAJOR_JOBS)
jsonlite::write_json(list(reference = REFERENCE, tiers = TIERS, major = major$node,
                          seed = SEED, traces = TRACE_DRAWS),
                     "build/design.json", auto_unbox = TRUE)
