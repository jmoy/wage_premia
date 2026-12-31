suppressMessages({library(DBI); library(duckdb); library(dplyr); library(arrow)})
source("R/params.R")
fixest::setFixest_nthreads(THREADS)

db <- function() {
  con <- dbConnect(duckdb())
  dbExecute(con, sprintf("SET memory_limit = '%s'; SET threads = %d; SET temp_directory = 'build/tmp'; SET preserve_insertion_order = false", DUCKDB_MEMORY, THREADS))
  con
}
sql_str <- function(x) paste0("'", gsub("'", "''", x), "'")
sql_in <- function(x) paste0("(", paste(sql_str(x), collapse = ", "), ")")
sql_map <- function(col, map) {
  paste("CASE", col, paste("WHEN", sql_str(names(map)), "THEN", sql_str(map), collapse = " "), "END")
}

# R removes the private copies when the session ends.
verified_inputs <- function() {
  stage <- file.path(tempdir(), "verified")
  if (system2("python3", c("python/inputs.py", shQuote(stage))) != 0L)
    stop("Input verification failed. See the error above.", call. = FALSE)
  file.path(stage, paste0(INPUTS$file, ".zst"))
}
raw_files <- function(series) {
  paths <- verified[INPUTS$series == series]
  sprintf("read_csv([%s], all_varchar=true, union_by_name=true)", paste(sql_str(paths), collapse = ", "))
}
write_result <- function(x, name) write.csv(x, paste0("results/tuple_", name, ".csv"), row.names = FALSE)
read_result <- function(name) read.csv(paste0("results/tuple_", name, ".csv"), check.names = FALSE)
sample_data <- function() read_parquet("build/sample.parquet")

wmean <- function(x, w) sum(w * x) / sum(w)
wcov <- function(x, y, w) wmean((x - wmean(x, w)) * (y - wmean(y, w)), w)
wvar <- function(x, w) wcov(x, x, w)
wcor <- function(x, y, w) wcov(x, y, w) / sqrt(wvar(x, w) * wvar(y, w))
wquantile <- function(x, w, p) {
  o <- order(x)
  approx(cumsum(w[o]) / sum(w), x[o], xout = p, rule = 2, ties = "ordered")$y
}
