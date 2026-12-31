source("R/lib.R")
con <- db()
query <- function(sql, ...) invisible(dbExecute(con, sprintf(sql, ...)))
query("CREATE VIEW poi AS SELECT * FROM 'build/poi.parquet'")
query("CREATE VIEW cpi AS SELECT state, strptime(month, '%%Y-%%m')::DATE AS month, cpi FROM read_csv('%s')", CPI_FILE)

# Equalise wave totals using recorded age before restricting earnings.
query("CREATE TEMP TABLE eligible AS
       SELECT * FROM poi JOIN
         (SELECT person FROM poi GROUP BY person HAVING count(*) FILTER (gender = '%s') > count(*) / 2)
         USING (person) WHERE age >= %d AND age < %d", MALE, MIN_AGE, AGE_LIMIT)
query("CREATE TEMP TABLE wave_weight AS
       SELECT wave, avg(count(*)) OVER () / sum(weight) AS scale FROM eligible GROUP BY wave")
query("CREATE TEMP TABLE entry AS
       SELECT person, wave AS entry, age AS entry_age FROM eligible
       QUALIFY row_number() OVER (PARTITION BY person ORDER BY wave) = 1")
query("CREATE TEMP TABLE frame AS
       SELECT p.* EXCLUDE (weight, age), p.weight * scale AS w, p.age AS recorded,
              entry_age + (wave - entry) / %d AS age, %s AS schooling, %s AS caste_group
       FROM poi p JOIN entry USING (person) JOIN wave_weight USING (wave)
       WHERE wave >= entry AND p.status IS NOT NULL", WAVES_PER_YEAR,
      sql_map("edu", EDUCATION), sql_map("caste_cat", CASTE))
query("DELETE FROM frame WHERE age >= %d", AGE_LIMIT)

# Count stated groups over all reports, including non-employment. The earliest report breaks ties.
mode_sql <- function(group) sprintf(
  "SELECT person, first(%1$s ORDER BY n DESC, first_wave) AS %1$s FROM
    (SELECT person, %1$s, count(*) AS n, min(wave) AS first_wave FROM frame
     WHERE %1$s IS NOT NULL GROUP BY ALL) GROUP BY person", group)
query("CREATE TEMP TABLE employed AS
       SELECT person, hh_id, state, town, wave, month, age, recorded, status, occupation, industry, w,
              s.schooling AS edu5, coalesce(c.caste_group, 'not stated') AS caste
       FROM frame f LEFT JOIN (%s) s USING (person) LEFT JOIN (%s) c USING (person)
       WHERE status <> 'N'", mode_sql("schooling"), mode_sql("caste_group"))

# Deflate each recalled month before averaging. Only the last wave admits incomplete windows.
income <- function(id, file, selection) sprintf(
  "SELECT u.%1$s, wave, avg(i.amount * 100 / c.cpi) AS amount
   FROM (SELECT DISTINCT %1$s, wave, month, state FROM employed %2$s) u
   JOIN 'build/%3$s_income.parquet' i ON i.%1$s = u.%1$s AND i.month_slot = u.month
   JOIN cpi c ON c.state = u.state AND c.month = i.month
   WHERE date_diff('month', i.month, i.month_slot) BETWEEN 1 AND %4$d
   GROUP BY u.%1$s, wave HAVING count(*) = %4$d OR wave = %5$d",
   id, selection, file, RECALL_MONTHS, max(WAVES))
query("CREATE TEMP TABLE wages AS %s", income("person", "member", ""))
query("CREATE TEMP TABLE profit AS %s", income("hh_id", "household", "WHERE status = 'S'"))

# Add the self-employed man back if his recorded age falls below 18 after entry.
query("CREATE TEMP TABLE adults AS
       SELECT hh_id, wave, count(*) FILTER (status = 'S' AND age >= %d) AS n
       FROM poi GROUP BY hh_id, wave", MIN_AGE)
query("COPY (
       WITH incomes AS (
         SELECT e.* EXCLUDE (month, recorded), a.n + (recorded < %d)::INT AS adults,
                w.amount AS wages, p.amount AS profit
         FROM employed e JOIN adults a USING (hh_id, wave)
         LEFT JOIN wages w USING (person, wave) LEFT JOIN profit p USING (hh_id, wave))
       SELECT *, coalesce(status = 'S' AND profit > 0 AND (adults > 1 OR wages > 0), false) AS excluded,
              CASE WHEN excluded THEN NULL WHEN status = 'S' THEN wages + profit ELSE wages END AS earnings
       FROM incomes ORDER BY person, wave) TO 'build/employed.parquet' (FORMAT parquet)", MIN_AGE)
dbDisconnect(con, shutdown = TRUE)
