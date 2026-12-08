# =============================================================================
# 03_not_harmonized.R: Make the not-harmonized analysis dataset (between-silo)
#
# WHAT IT DOES
#   Same as 03_harmonize.R for female, but keeps education in its original 6
#   categories and uses the 5-category race/ethnicity variable instead of the
#   binary minority variable.
#     female    <- sex_reported       (1 = male -> 0, 2 = female -> 1)
#     educ      <- education_raw      (all 6 categories kept)
#     ethnicity <- race_5level        (1 white, 2 Black, 3 other race,
#                                      4 multiracial, 5 Hispanic; 9 already NA)
#
# OUTPUT
#   data/clean/brfss_not_harmonized.rds
#
# HOW TO RUN
#   Not run on its own. part1_run_all.R runs it after 03_harmonize.R.
# =============================================================================

brfss <- readRDS(file.path(clean_dir, "brfss_analysis_2016_2022.rds"))

brfss <- brfss %>%
  mutate(
    female    = case_when(sex_reported == 1 ~ 0,
                          sex_reported == 2 ~ 1),
    educ      = education_raw,
    ethnicity = race_5level
  )

out_path <- file.path(clean_dir, "brfss_not_harmonized.rds")
saveRDS(brfss, out_path)

cat("Saved:", out_path, "\n")
cat("Education categories:", paste(sort(unique(brfss$educ)), collapse = ", "), "\n")
cat("Ethnicity categories:", paste(sort(unique(brfss$ethnicity)), collapse = ", "), "\n")