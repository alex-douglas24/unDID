# =============================================================================
# 01_data_cleaning.R: Prepare the silo data to match Central's files
#
# WHAT IT DOES
#   In line with the manuscript this file goes through the following steps:
#     a. renames variables to match the empty_diff_df.csv received from Central exactly
#     b. converts the time column to text only
#     c. adds a silo name column that matches the silo name in the empty_diff_df.csv
#        received from Central, stored as text
#     d. removes missing values in any variable used in the analysis
#     e. stores the categorical covariates as factors; undidR creates the dummy
#        columns in stage two. For example, if a variable has 4 categories, undidR
#        creates three dummy columns, one for each non-reference category.
#     f. checks the data against the files received from Central and saves the
#        undidR input data.
#
# ANALYSIS CASE
#   analysis_case is set in part2_run_all.R ("harmonized" or "not_harmonized").
#   It picks the input file data/clean/brfss_<case>.rds and the covariates:
#     harmonized      female, minority, ageg6, educ (3 categories), hh_inc, health5
#     not_harmonized  female, ethnicity (race_5level, 5 categories), ageg6,
#                     educ (original 6 categories), hh_inc, health5
#   Central's files are read from data/undid/<case>/common_adoption and
#   data/undid/<case>/staggered_adoption.
#
# INPUT/OUTPUT
#   Input:  data/clean/brfss_<case>.rds   from Part 1
#           empty_diff_df.csv in data/undid/<case>/common_adoption and
#           data/undid/<case>/staggered_adoption
#   Output: data/clean/brfss_undid_input.rds
#
# HOW TO RUN
#   Not run on its own. part2_run_all.R runs it first.
#
# BEFORE RUNNING
#   Part 1 must have run, and part2_run_all.R must have set analysis_case,
#   silo_name, clean_dir, common_file and stag_file.
# =============================================================================


# --- Load the analysis dataset -------------------------------------------------
# Made in Part 1 
brfss <- readRDS(file.path(clean_dir, paste0("brfss_", analysis_case, ".rds")))
cat("Loaded analysis dataset:", nrow(brfss), "obs\n\n")

# --- (a) Rename to the variable names agreed with Central ----------------------
# Names must match what was agreed with Central. female, educ and minority
# (harmonized case) or ethnicity (not-harmonized case) were made in Part 1
# (03_harmonize.R or 03_not_harmonized.R) and already have their agreed names.
# The other three only need renaming:
#   ageg6    <- age_6grp       (_AGE_G, 6 imputed age groups)
#   hh_inc   <- income_8cat    (8 categories, made in 02_clean_append.R)
#   health5  <- general_health (GENHLTH, 1 to 5)
cat("Renaming to the agreed names...\n")

brfss <- brfss %>%
  mutate(
    ageg6   = age_6grp,
    hh_inc  = income_8cat,
    health5 = general_health
  )

cat("Names applied.\n\n")

 
 
# --- (b) Make the time column text ---------------------------------------------
# undid_stage_two() needs the time column to hold text so "2016", not numbers and not Date objects.
# In this project: the time column is year.
brfss <- brfss %>%
  mutate(year = as.character(year))

cat("year class after conversion:", class(brfss$year), "\n")
cat("year values present:", paste(sort(unique(brfss$year)), collapse = ", "), "\n\n")
 
 
# --- (c) Add the silo name column ----------------------------------------------
# the data needs a silo name column that matches the silo name in the filled_diff file exactly, stored as text.
# In this project: every respondent belongs to the pooled US silo, "USA".
brfss$silo_name <- as.character(silo_name)
 
 
# --- (d) Remove respondents with missing values --------------------------------
# No variable used in the analysis can have a missing value so removing the rows here also 
# means diff_estimate (without covariates) and diff_estimate_covariates (with covariates) are calculated on the same
# respondents in stage two, so the two columns can be compared.In this project: the outcome and the six agreed 
# covariates
if (analysis_case == "harmonized") {
  undid_covariates <- c("female", "minority", "ageg6", "educ", "hh_inc", "health5")
} else {
  undid_covariates <- c("female", "ethnicity", "ageg6", "educ", "hh_inc", "health5")
}


n_before <- nrow(brfss)
 
for (v in c("marijuana_days_clean", undid_covariates)) {
  n_missing <- sum(is.na(brfss[[v]]))
  cat(sprintf("  missing %-10s %7d\n", paste0(v, ":"), n_missing))
}
 
brfss <- brfss[stats::complete.cases(brfss[, c("marijuana_days_clean", undid_covariates)]), ]
 
cat("\nDropped", n_before - nrow(brfss), "rows with missing outcome/covariates\n")
cat("Analysis sample:", nrow(brfss), "obs\n\n")
 
 
# --- (e) Store the categorical covariates as factors ---------------------------
# undidR builds the dummy columns itself in stage two, so the data only needs
# the original categorical columns, stored as factors. female and minority are
# already 0/1. In this project: ageg6, educ, hh_inc and health5, plus ethnicity
# in the not-harmonized case. This needs undidR 3.0.3 or newer.

brfss <- brfss %>%
  mutate(
    ageg6   = factor(ageg6),
    educ    = factor(educ),
    hh_inc  = factor(hh_inc),
    health5 = factor(health5)
  )

if (analysis_case == "not_harmonized") {
  brfss <- brfss %>% mutate(ethnicity = factor(ethnicity))
}

cat("Covariates used:\n")
cat(paste(undid_covariates, collapse = ";"), "\n\n")
 
 
# --- (f) The outcome -----------------------------------------------------------
# In this project: the outcome is marijuana_days_clean, made in 02_clean_append.R.
# It is the number of days of cannabis use in the past 30 days (0 to 30).

# --- Check the data against the received files ---------------------------------
# Before running stage two, check that the data matches what central sent.
# The checks below are run on both received files.

# CHECK 4: COVARIATE ERROR: every covariate must be present and must take at
# least two different values. A covariate that is the same for every respondent
# cannot be estimated in stage two (it would duplicate the intercept).
missing_covariates <- setdiff(undid_covariates, names(brfss))

if (length(missing_covariates) > 0) {
  stop("Missing covariate(s): ", paste(missing_covariates, collapse = ", "))
} else {
  cat("All", length(undid_covariates), "covariates present.\n")
}

no_variation <- undid_covariates[
  sapply(brfss[undid_covariates], function(x) length(unique(x)) < 2)
]

if (length(no_variation) > 0) {
  stop("Covariate(s) with no variation: ",
       paste(no_variation, collapse = ", "),
       ". These cannot be estimated in stage two.")
}

# Print the values each covariate takes. 
cat("\nObserved covariate codings:\n")
for (v in undid_covariates) {
  cat(sprintf("  %-10s %s\n", paste0(v, ":"),
              paste(sort(unique(brfss[[v]])), collapse = ", ")))
}
cat("\n")

# CHECK 5: DATA TYPE ERROR: the time column and the silo name column must be
# text, and no variable used in the analysis can have a missing value.
stopifnot(is.character(brfss$year), is.character(brfss$silo_name))

if (anyNA(brfss[, c("year", "silo_name", "marijuana_days_clean", undid_covariates)])) {
  stop("Missing values remain in a variable used in the analysis.")
}

# CHECK 6: RECEIVED FILE ERROR: for each received file, the silo name and every
# covariate it lists must match the data exactly.
check_received_file <- function(path) {
  received <- read.csv(path, stringsAsFactors = FALSE)
 
  if (!silo_name %in% received$silo_name) {
    stop("Silo name \"", silo_name, "\" is not in ", path, ". Silos in that ",
         "file: ", paste(unique(received$silo_name), collapse = ", "))
  }
 
  listed <- trimws(unlist(strsplit(received$covariates, ";")))
  listed <- unique(listed[!is.na(listed) & listed != ""])
 
  not_in_data <- setdiff(listed, names(brfss))
  if (length(not_in_data) > 0) {
    stop("Covariate(s) listed in ", path, " but not in the data: ",
         paste(not_in_data, collapse = ", "))
  }
 
  cat("Checked", path, "\n")
}

check_received_file(common_file)
check_received_file(stag_file)
cat("\n")


# --- Keep the columns undidR needs and save ------------------------------------
# state and finalwt (the BRFSS sampling weight) are kept, but undid_stage_two()
# doesn't use sampling weights, so they are not used in stage two. The weights = diff 
# setting in Central's file is not this survey weight. It only controls how undidR combines 
# estimates across comparisons
undid_input <- brfss %>%
  select(year, silo_name, marijuana_days_clean, state, finalwt, all_of(undid_covariates))
undid_path <- file.path(clean_dir, "brfss_undid_input.rds")
saveRDS(undid_input, undid_path)

cat("Undid input dataset:", undid_path, "\n")
cat("Dimensions:", nrow(undid_input), "obs x", ncol(undid_input), "variables\n\n")