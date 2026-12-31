source("R/lib.R")
draft_dir <- Sys.getenv("DRAFT_DIR", "draft")
suppressMessages({library(knitr); library(ggplot2)})
cells <- read_result("cells")
cats <- read_result("categories")
fs <- unlist(read_result("fit_summary"))
variance <- read_result("variance")
s <- unlist(variance[variance$model == "sample", -1])
workers <- read_result("workers")
states <- read_result("states")
win <- read_result("windows")
chk <- filter(win, panel == "quartiles")
category <- filter(win, panel == "categories")
ranked <- arrange(cells, desc(reports))

num <- function(x, d = 3) sub("^-0(\\.0+)?$", "0\\1", formatC(x, format = "f", digits = d, big.mark = ","))
mnum <- function(x, d = 3) sub("^-", "$-$", num(x, d))
int <- function(x) formatC(round(x), format = "d", big.mark = ",")
pct <- function(x, d = 1) num(100 * x, d)
mpct <- function(x, d = 1) sub("^-", "$-$", pct(x, d))
names_cat <- c(Rw = "White-collar regular", Sb = "Business/professional self-employment", Rb = "Other regular",
               So = "Other self-employment", T = "Temporary salaried", C = "Casual wage")

# Table 1 uses counts. Table 5 uses survey weights.
STATUS <- c(R = "Regular", T = "Temporary", C = "Casual", S = "Self-employed")
top <- head(ranked, 10)
writeLines(c("\\begin{tabular}{l>{\\raggedright\\arraybackslash}p{4.6cm}>{\\raggedright\\arraybackslash}p{4.4cm}rr}", "\\toprule",
  "Status & Occupation & Industry & \\shortstack[r]{Observations\\\\(\\%)} & \\shortstack[r]{Men ever\\\\in job (\\%)}\\\\",
  "\\midrule", paste0(paste(STATUS[top$status], gsub("/ ", "/", top$occupation), gsub("&", "\\\\&", top$industry),
    pct(top$reports / fs[["observations"]]), pct(top$workers / fs[["men"]]), sep = " & "), "\\\\"),
  "\\bottomrule", "\\end{tabular}"), file.path(draft_dir, "tables", "tuple_top_jobs.tex"))

# Table 2 separates white-collar and other temporary jobs.
names_broad <- c(names_cat[c("Rw", "Sb", "Rb", "So")], Tw = "White-collar temporary", Tb = "Other temporary", C = names_cat[["C"]])
cats <- cats[match(BROAD, cats$broad), ]
t2 <- data.frame(
  Category = names_broad[cats$broad],
  Share = pct(cats$share),
  Mean = int(cats$mean_earnings),
  Ratio = num(cats$mean_earnings / cats$mean_earnings[cats$broad == "C"], 2),
  Median = int(cats$median),
  Grad = pct(cats$graduates),
  SCST = pct(cats$scst))
writeLines(c("\\begin{tabular}{lrrrrrr}", "\\toprule",
  "Category & \\shortstack[r]{Share\\\\(\\%)} & \\shortstack[r]{Mean\\\\earnings} & \\shortstack[r]{Ratio to\\\\casual} & \\shortstack[r]{Median\\\\earnings} & \\shortstack[r]{Graduates\\\\(\\%)} & \\shortstack[r]{SC/ST\\\\(\\%)}\\\\",
  "\\midrule", paste0(apply(t2, 1, paste, collapse = " & "), "\\\\"), "\\bottomrule", "\\end{tabular}"),
  file.path(draft_dir, "tables", "tuple_categories.tex"))

# Table 3 derives corrected standard deviations from the pooled variance shares.
fr2 <- 1 - s[["residual"]] - s[["estimation"]]
fsd <- sqrt(s[["variance"]] * c(y = 1, s[c("W", "D", "P", "age")], e = 1 - fr2))
fc <- c(y = "Log real monthly earnings, $y_{it}$", W = "Worker effect, $\\hat{\\alpha}_{i}$",
        D = "Job premium, $\\hat{\\psi}_{j(it)}$", P = "Wave effect, $\\hat{\\lambda}_{t}$",
        age = "Age profile", e = "Error")
fn <- c(observations = "Observations", men = "Men", movers = "Men holding two or more job types", jobs = "Job types",
        waves = "Waves", towns = "Towns", parameters = "Estimated coefficients")
r1 <- paste0(fc, " & ", mnum(fs[names(fc)]), " & ", num(fsd[names(fc)]), "\\\\")
r2 <- c(paste0(fn, " & \\multicolumn{2}{r}{", int(fs[names(fn)]), "}\\\\"),
        paste0(c("$R^2$", "Largest leverage"), " & \\multicolumn{2}{r}{", num(c(fr2, fs[["max_leverage"]])), "}\\\\"))
writeLines(c("\\begin{tabular}{lrr}", "\\toprule", " & Mean & SD\\\\", "\\midrule", r1, "\\midrule", r2, "\\bottomrule", "\\end{tabular}"),
           file.path(draft_dir, "tables", "tuple_fit.tex"))

# Table 4
rowlabels <- c("Worker effects, $\\mathrm{Var}(W)$", "Job premia, $\\mathrm{Var}(D)$", "Sorting, $2\\,\\mathrm{Cov}(W,D)$",
               "Wave effects, $\\mathrm{Var}(P)$", "$2\\,\\mathrm{Cov}(P,D)$", "Age profile", "Other covariances",
               "In-sample residual, $\\mathrm{Var}(e)$", "Estimation error removed (KSS)")
components <- c("W", "D", "sorting", "P", "wave_job", "age", "other_cov", "residual", "estimation")
variance_column <- function(model) {
  x <- unlist(variance[variance$model == model, -1])
  values <- c(mpct(x[components]), mnum(x[["correlation"]], 2))
  if (model != "broad") {
    errors <- c(pct(x[paste0("se.", components)]), num(x[["se.correlation"]], 2))
    values <- sprintf("%s (%s)", values, errors)
  }
  c(values, num(x[["variance"]]), int(x[["jobs"]]), int(x[["reports"]]))
}
labels <- c(rowlabels, "Correlation of $W$ and $D$", "Variance of log earnings", "Job types", "Observations")
tv <- data.frame(labels, sapply(c("sample", "broad", "within", TIERS), variance_column))
names(tv) <- c("", sprintf("\\shortstack[r]{%s}", c(
  "Pooled\\\\(all jobs)", "Broad\\\\(7 types)", "Within\\\\cells",
  "Below\\\\class 10", "Class\\\\10--12", "Above\\\\class 12")))
writeLines(as.character(kable(tv, format = "latex", booktabs = TRUE, escape = FALSE, row.names = FALSE, align = "lrrrrrr",
                              linesep = c(rep("", 8), "\\midrule", "", "", "", ""))),
           file.path(draft_dir, "tables", "tuple_variance.tex"))

# Table 5 ranks the largest jobs by pooled premium.
ec <- read_result("edu_cells")
mj <- arrange(head(ranked, MAJOR_JOBS), desc(premium))
labels <- read.csv("data/labels.csv")
table_label <- setNames(labels$table, labels$label)
premium_column <- function(x) {
  rows <- x[match(mj$node, x$node), ]
  labels <- sprintf("%s (%s)", mnum(rows$premium, 2), num(rows$se, 2))
  labels[is.na(rows$premium)] <- "---"
  labels[mj$node == REFERENCE] <- "0.00 (ref.)"
  labels
}
mj_rows <- data.frame(STATUS[mj$status], table_label[mj$occupation], table_label[mj$industry],
                      pct(mj$weight / sum(cells$weight)), mnum(mj$raw, 2), premium_column(mj),
                      sapply(TIERS, function(k) premium_column(ec[ec$group == k, ])), row.names = NULL)
mj_rows <- paste0(apply(mj_rows, 1, paste, collapse = " & "), "\\\\")
writeLines(c("\\begin{tabular}{lllrrrrrr}", "\\toprule",
  "Status & Occupation & Industry & \\shortstack[r]{Share\\\\(\\%)} & \\shortstack[r]{Raw\\\\gap} & \\shortstack[r]{Pooled\\\\(SE)} & \\shortstack[r]{Below 10\\\\(SE)} & \\shortstack[r]{10--12\\\\(SE)} & \\shortstack[r]{Above 12\\\\(SE)}\\\\",
  "\\midrule", mj_rows, "\\bottomrule", "\\end{tabular}"),
  file.path(draft_dir, "tables", "tuple_major_jobs.tex"))

# Table 6 centres on all states before applying the town threshold.
b <- setNames(workers$estimate, workers$term)
se <- setNames(workers$se, workers$term)
cf <- function(k) sprintf("%s (%s)", mnum(b[k], 2), num(se[k], 2))
st_keys <- intersect(names(b), states$state)
st_keys <- st_keys[order(-b[st_keys])]
EDU <- c("primary or less" = "Primary or less", "middle" = "Middle", "secondary" = "Secondary",
         "graduate or more" = "Graduate")
left <- c("\\emph{Education (relative to higher secondary)} & ",
  paste0("\\quad ", EDU, " & ", cf(paste0("edu:", names(EDU)))),
  "\\emph{Caste (relative to intermediate and upper)} & ",
  paste0("\\quad ", c("OBC", "SC/ST", "Not stated"), " & ", cf(paste0("caste:", c("OBC", "SC/ST", "not stated")))),
  sprintf("\\emph{$R^2$ (\\%%)} & %s (%s)", pct(b[["r2"]], 0), pct(se[["r2"]], 0)))
right <- c("\\emph{State (relative to weighted mean)} & ", paste0("\\quad ", st_keys, " & ", cf(st_keys)))
left <- c(left, rep(" & ", length(right) - length(left)))
writeLines(c("\\begin{tabular}{lrlr}", "\\toprule", paste0(left, " & ", right, "\\\\"), "\\bottomrule", "\\end{tabular}"),
  file.path(draft_dir, "tables", "tuple_groups.tex"))

source("R/figures.R")

# The interview dates come from the People of India filenames.
files <- INPUTS$file[INPUTS$series == "poi"]
dates <- range(unlist(regmatches(files, gregexpr("[0-9]{8}", files))))
period <- paste(format(as.Date(dates, "%Y%m%d"), "%B %Y"), collapse = " to ")
spread <- read_result("spread")
small <- filter(states, towns < MIN_STATE_TOWNS)
anat <- read_result("premia_anatomy")
within_status <- sum(anat$within)
checks <- read_result("sensitivity")
gap <- setNames(checks$business_gap, checks$model)
premium <- setNames(cells$premium, cells$node)
average <- chk |> group_by(up) |>
  summarise(ratio = wmean(change, weight) / wmean(pred, weight), pre = wmean(pre, weight))
v_within <- filter(variance, model == "within")
# Convert shares to levels before comparing within-cell and pooled components.
within_fraction <- function(term) v_within$variance * v_within[[term]] / (s[["variance"]] * s[[term]])
values <- c(
  waves = int(fs[["waves"]]), interview.period = period,
  stat.W.pct = pct(s[["W"]]), stat.D.pct = pct(s[["D"]]), stat.sorting.pct = pct(s[["sorting"]]),
  stat.cor_WD = num(s[["correlation"]], 2),
  motive.all.p75p25 = num(spread$all, 1), motive.stratum.p75p25 = num(spread$stratum, 1),
  stat.W.pct0 = pct(s[["W"]], 0), stat.D.pct0 = pct(s[["D"]], 0), stat.sorting.pct0 = pct(s[["sorting"]], 0),
  stat.worker.r2.pct0 = pct(b[["r2"]], 0),
  main.reports = int(fs[["observations"]]), main.workers = int(fs[["men"]]), towns = int(fs[["towns"]]),
  graph.vertexworkers = int(MIN_MOVERS), main.cells = int(nrow(cells)), net.labels = int(NET_LABELS),
  fitsum.r2 = num(fr2),
  within.W.pct = pct(v_within$W), within.D.pct = pct(v_within$D),
  within.cor_WD = num(v_within$correlation, 2),
  within.frac.D.pct0 = pct(within_fraction("D"), 0),
  between.frac.sort.pct0 = pct(1 - within_fraction("sorting"), 0),
  bootstrap = int(B_REFIT),
  stat.jobs.cor_raw.r2 = num(with(cells, wcor(premium, raw, weight)), 2),
  stat.jobs.slope_raw.r2 = num(coef(fit_h)[[2]], 2),
  major_jobs.n = int(nrow(mj)), cell.publicadmin.r2 = num(premium[[PUBLIC_ADMIN]], 2),
  cell.finance_clerical.r2 = num(premium[[FINANCE_CLERK]], 2),
  major_jobs.share = pct(sum(mj$weight) / sum(cells$weight), 0),
  anat.bet_status.pct = pct(1 - within_status), anat.within_status.pct = pct(within_status),
  states.shown = int(length(st_keys)), states.min_towns = int(MIN_STATE_TOWNS),
  states.small = gsub("&", "\\\\&", paste(sort(small$state), collapse = ", ")),
  states.small.weight = pct(sum(small$weight), 0),
  chk.windows = int(sum(chk$windows)), chk.pairs = int(nrow(qa)),
  win.pairs = int(nrow(qb)), win.min = int(MIN_WINDOWS),
  win.reg_pairs = int(sum(qb$upper)), win.inf_pairs = int(sum(!qb$upper)),
  chk.up.ratio = pct(average$ratio[average$up], 0), chk.down.ratio = pct(average$ratio[!average$up], 0),
  chk.up.pre = mnum(average$pre[average$up], 3), chk.down.pre = mnum(average$pre[!average$up], 3),
  exrob.hhbiz.Sb_So.pct0 = pct(gap[["business"]] / gap[["sample"]], 0))
keys <- paste0("tuple.", names(values))
writeLines(paste0("\\setval{", keys, "}{", values, "}"), file.path(draft_dir, "numbers.tex"))
write.csv(data.frame(key = keys, value = values), "results/numbers.csv", row.names = FALSE)
