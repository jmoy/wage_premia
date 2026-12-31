source("R/lib.R")
verified <- verified_inputs()
con <- db()
invisible(dbExecute(con, "CREATE MACRO nz(x) AS NULLIF(trim(x), '')"))
urban <- sprintf("RESPONSE_STATUS = '%s' AND REGION_TYPE = '%s'", ACCEPTED, URBAN)
resident <- paste(urban, "AND MEM_STATUS IN", sql_in(MEMBER))
month <- function(col) sprintf("strptime(%s, '%%b %%Y')::DATE", col)
export <- function(query, file) {
  invisible(dbExecute(con, sprintf("COPY (%s) TO 'build/%s.parquet' (FORMAT parquet)", query, file)))
}

export(sprintf("SELECT HH_ID || '_' || MEM_ID AS person, HH_ID AS hh_id, WAVE_NO::INT AS wave,
  STATE AS state, PSU_ID AS town, %s AS month, GENDER AS gender, AGE_YRS::INT AS age,
  nz(CASTE_CATEGORY) AS caste_cat, nz(EDU) AS edu, nz(NATURE_OF_OCCUPATION) AS occupation,
  nz(INDUSTRY_OF_OCCUPATION) AS industry,
  CASE WHEN nz(EMPLOYMENT_STATUS) = '%s' THEN %s
       WHEN nz(EMPLOYMENT_STATUS) IN %s THEN 'N' END AS status,
  R_GE15_MEM_WGT_FOR_COUNTRY_W::DOUBLE * GE15_MEM_NR_FOR_COUNTRY_W::DOUBLE AS weight
  FROM %s WHERE %s", month("MONTH_SLOT"), EMPLOYED, sql_map("nz(EMPLOYMENT_ARRANGEMENT)", ARRANGEMENT),
  sql_in(NONEMPLOYED), raw_files("poi"), resident), "poi")

income <- function(folder, key, amount, filter, file) {
  export(sprintf("SELECT %s, %s AS month, %s AS month_slot, %s::DOUBLE AS amount
                  FROM %s WHERE %s", key, month("MONTH"), month("MONTH_SLOT"), amount,
                 raw_files(folder), filter), file)
}
income("ip_mem", "HH_ID || '_' || MEM_ID AS person", "INC_OF_MEM_FRM_WAGES", resident, "member_income")
income("ip_hh", "HH_ID AS hh_id", "INC_OF_HH_FRM_BIZ_PROFIT", urban, "household_income")
dbDisconnect(con, shutdown = TRUE)
