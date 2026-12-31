fig <- function(p, name, width, height) {
  ggsave(paste0("fig_tuple_", name, ".pdf"), p, path = file.path(draft_dir, "figures"),
         width = width, height = height, device = cairo_pdf)
}

# Figure 1 adds the maximum spanning tree to edges passing the disparity filter at either end
# (Serrano, Boguñá and Vespignani, 2009).
tr <- read_result("transitions")
tj <- transmute(cells, node, cat = factor(cat, CATS), obs = reports)
st <- tapply(c(tr$men, tr$men), c(tr$from, tr$to), sum); dg <- table(c(tr$from, tr$to))
disparity <- function(j) { k <- as.numeric(dg[j]); ifelse(k > 1, (1 - tr$men / st[j])^(k - 1), 1) }
gr <- igraph::graph_from_data_frame(tr, directed = FALSE, vertices = tj)
mst <- igraph::as_edgelist(igraph::mst(gr, weights = -tr$men))
on_mst <- paste(tr$from, tr$to) %in% paste(pmin(mst[, 1], mst[, 2]), pmax(mst[, 1], mst[, 2]))
be <- tr[pmin(disparity(tr$from), disparity(tr$to)) < NET_ALPHA | on_mst, ]
from <- match(be$from, tj$node)
to <- match(be$to, tj$node)
be$ecol <- ifelse(tj$cat[from] == tj$cat[to], as.character(tj$cat[from]), "between")
set.seed(SEED); lay <- igraph::layout_with_fr(igraph::graph_from_data_frame(be, directed = FALSE, vertices = tj), weights = log1p(be$men), niter = 5000)
lay <- sweep(lay, 2, colSums(lay * tj$obs) / sum(tj$obs)); r <- sqrt(rowSums(lay^2)); lay <- prcomp(lay * r^NET_POW / r)$x
tj$x <- lay[, 1]; tj$y <- lay[, 2]
be <- cbind(be, x0 = tj$x[from], y0 = tj$y[from], x1 = tj$x[to], y1 = tj$y[to])[order(be$men), ]
short <- setNames(labels$network, labels$label)
nl <- head(tj[order(-tj$obs), ], NET_LABELS)
jobs <- head(ranked, NET_LABELS)
nl$label <- paste0(short[jobs$occupation], ", ", short[jobs$industry], ifelse(jobs$status == "T", " (temp.)", ""))
nl$fs <- scales::rescale(sqrt(nl$obs), c(1.9, 3.3)); nl$face <- ifelse(seq_len(nrow(nl)) <= 8, "bold", "plain")
NET_PAL <- setNames(c("#0f4c63", "#5f9db4", "#a3b67f", "#64764c", "#e0a37f", "#c35a34"), CATS)
network <- ggplot() +
  geom_segment(data = be, aes(x0, y0, xend = x1, yend = y1, linewidth = men, colour = ecol, alpha = ecol == "between"), lineend = "round") +
  geom_point(data = tj, aes(x, y, size = obs, fill = cat), shape = 21, colour = "white", stroke = .35) +
  ggrepel::geom_label_repel(data = nl, aes(x, y, label = label, size = I(fs), fontface = face), colour = "grey10",
    fill = alpha("white", .75), linewidth = 0, label.padding = .08, label.r = 0, min.segment.length = .2, segment.size = .2, segment.colour = "grey30", box.padding = .25, point.padding = .1,
    max.overlaps = Inf, force = 2, seed = 3, show.legend = FALSE) +
  scale_colour_manual(values = c(NET_PAL, between = "grey45"), guide = "none") +
  scale_alpha_manual(values = c(`FALSE` = .5, `TRUE` = .3), guide = "none") +
  scale_linewidth(range = c(.08, 2.2), breaks = c(50, 250, 1000), labels = scales::comma, name = "Men moving between two job types") +
  scale_size_area(max_size = 12, breaks = c(1000, 10000, 40000), labels = scales::comma, name = "Observations") +
  scale_fill_manual(values = NET_PAL, labels = names_cat, name = NULL) +
  guides(fill = guide_legend(nrow = 2, override.aes = list(size = 3.2), order = 1),
         size = guide_legend(order = 2, override.aes = list(fill = "grey60")), linewidth = guide_legend(order = 3)) +
  coord_equal(expand = FALSE, clip = "off") + theme_void(base_size = 9) +
  theme(legend.position = "bottom", legend.box = "vertical", legend.key.size = unit(9, "pt"), legend.title = element_text(size = 8),
        legend.text = element_text(size = 8), legend.margin = margin(0, 0, 0, 0), legend.spacing.y = unit(1, "pt"), plot.margin = margin(8, 8, 4, 8))
fig(network, "network", 7.5, 7.5 * diff(range(tj$y)) / diff(range(tj$x)) + 1.0)

# Figure 2 uses six colours but seven category means.
CAT_PAL <- c("#0f4c63", "#5f9db4", "#b9c7a1", "#64764c", "#e0a37f", "#c35a34")
plain <- theme_minimal(base_size = 9) + theme(panel.grid.minor = element_blank(), legend.position = "bottom",
  legend.key.size = unit(9, "pt"), legend.margin = margin(0, 0, 0, 0), strip.text = element_text(size = 9), plot.title = element_text(size = 9))
CL <- names_cat
CL["Sb"] <- "Business, professional"
AL <- names_broad
AL[c("Sb", "Tw")] <- c(CL["Sb"], "Temporary white-collar")
df_diff <- arrange(cells, weight) |> mutate(cat_lab = factor(CL[cat], levels = CL))
fit_h <- lm(premium ~ raw, df_diff, weights = weight)
ca <- df_diff |> group_by(broad) |> summarise(raw = wmean(raw, weight), premium = wmean(premium, weight))
hierarchy <- ggplot(df_diff, aes(raw, premium)) +
  geom_hline(yintercept = 0, colour = "grey78", linewidth = .3) +
  geom_abline(intercept = 0, slope = 1, colour = "grey60", linetype = 2, linewidth = .35) +
  geom_abline(intercept = coef(fit_h)[1], slope = coef(fit_h)[2], colour = "grey25", linewidth = .45) +
  geom_point(aes(size = weight, colour = cat_lab), alpha = .78) +
  geom_point(data = ca, shape = 23, size = 2.4, fill = "white", colour = "black", stroke = .6) +
  ggrepel::geom_label_repel(data = ca, aes(label = AL[broad]), size = 2.5, label.size = .15, label.padding = .15,
                            box.padding = .45, min.segment.length = 0, segment.size = .25, seed = SEED) +
  scale_size_area(max_size = 7.5, guide = "none") +
  scale_colour_manual(values = CAT_PAL, guide = guide_legend(nrow = 2, reverse = TRUE, override.aes = list(size = 2.6, alpha = 1))) +
  labs(x = "Cross-sectional differential within state and wave (log points)",
       y = "Within-worker job premium (log points)", colour = NULL) + plain
fig(hierarchy, "hierarchy", 6.6, 4.2)

# Figure 3 reverses the sign for downward moves.
pairs <- function(x) {
  x |> group_by(pair) |>
    summarise(gap = (pred[up] - pred[!up]) / 2, entrants = windows[up], exits = windows[!up]) |>
    arrange(gap)
}
qa <- pairs(chk)
qb <- pairs(category) |> mutate(upper = sub("-.*", "", pair) %in% CATS[1:3]) |> arrange(upper)
qa$label <- sprintf("Quartile %s – Quartile %s\n(%s up, %s down)",
                    substr(qa$pair, 2, 2), substr(qa$pair, 5, 5), int(qa$entrants), int(qa$exits))
pair_name <- function(pair) {
  k <- strsplit(pair, "-")[[1]]
  a <- names_cat[[k[1]]]
  b <- tolower(names_cat[[k[2]]])
  paste0(a, if (nchar(a) + nchar(b) > 34) " –\n" else " – ", b)
}
qb$label <- sprintf("%s\n(%s in, %s out)", vapply(qb$pair, pair_name, ""), int(qb$entrants), int(qb$exits))
panel_data <- function(x, pairs, offset) {
  y <- match(x$pair, pairs$pair)
  sign <- ifelse(x$up, 1, -1)
  direction <- c("Moving up (change)", "Moving down (minus change)")
  panel <- factor(ifelse(x$up, direction[1], direction[2]), direction)
  points <- rbind(data.frame(x = sign * x$change, se = x$se_change, y = y + offset, panel, kind = "Earnings change of movers"),
                  data.frame(x = sign * x$pred, se = x$se_pred, y = y - offset, panel, kind = "Change in job premia"))
  mutate(points, kind = factor(kind, unique(kind)), lo = x - 1.96 * se, hi = x + 1.96 * se)
}
a <- panel_data(chk, qa, .14)
b_panel <- panel_data(category, qb, .15)
limits <- range(a$lo, a$hi, b_panel$lo, b_panel$hi)
mtheme <- theme_minimal(base_size = 9) + theme(panel.grid.minor = element_blank(), panel.grid.major.y = element_blank(),
  strip.text = element_text(size = 8.8), panel.spacing = unit(1.1, "lines"),
  plot.title = element_text(size = 9.2, face = "bold", margin = margin(b = 3)),
  axis.text.y = element_text(size = 7.6, lineheight = .9))
mover_panel <- function(data, pairs, title, xlabel) {
  ggplot(data, aes(x, y, colour = kind, shape = kind)) +
    geom_vline(xintercept = 0, colour = "grey75", linewidth = .3) +
    geom_errorbar(aes(xmin = lo, xmax = hi), width = 0, orientation = "y") + geom_point(size = 1.8) +
    scale_x_continuous(limits = limits) + scale_y_continuous(breaks = seq_len(nrow(pairs)), labels = pairs$label) +
    scale_colour_manual(values = c("#c35a34", "#176584")) + scale_shape_manual(values = c(15, 16)) +
    facet_wrap(~panel, ncol = 2) + labs(title = title, x = xlabel, y = NULL, colour = NULL, shape = NULL) + mtheme
}
panel_a <- mover_panel(a, qa, "Panel A. Cross-sectional job-earnings quartiles", NULL)
panel_b <- mover_panel(b_panel, qb, "Panel B. Six broad employment categories", "Log points") +
  geom_hline(yintercept = sum(!qb$upper) + 0.5, colour = "grey60", linetype = 2, linewidth = .35)
movers <- patchwork::wrap_plots(panel_a, panel_b, ncol = 1, heights = c(6.2, 9.6), guides = "collect") &
  theme(legend.position = "top", legend.margin = margin(b = 2))
fig(movers, "movers", 7.2, 7.1)
